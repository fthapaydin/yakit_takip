import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n.dart';
import '../../data/datasources/remote/remote_api_client.dart';
import '../../data/repositories/hybrid_fleet_repository.dart';
import '../../data/services/odometer_ocr_service.dart';
import '../../data/services/reminder_notification_service.dart';
import '../../core/validators/record_rules.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/entities/expense_and_reminder.dart';
import '../../domain/entities/fleet_overview.dart';
import '../../domain/entities/fuel_entry.dart';
import '../../domain/entities/glovebox_profile.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/repositories/fleet_repository.dart';
import '../../domain/services/analytics_and_export_service.dart';
import '../../domain/services/backup_codec.dart';
import '../../domain/services/filled_stops.dart';
import '../../domain/services/fleet_report_builder.dart';
import '../../domain/services/fuel_analysis_engine.dart';
import '../../domain/services/reminder_notification_planner.dart';
import '../../domain/services/vehicle_insights.dart';
import 'auth_provider.dart';

/// Yeni kayıt bütçeyi uyarı sınırına taşıdıysa gösterilecek metin.
class BudgetNotice extends Notifier<String?> {
  @override
  String? build() => null;

  void show(String? text) => state = text;
}

final NotifierProvider<BudgetNotice, String?> budgetNoticeProvider =
    NotifierProvider<BudgetNotice, String?>(BudgetNotice.new);

final Provider<FleetRepository> fleetRepositoryProvider =
    Provider<FleetRepository>((Ref ref) {
      return HybridFleetRepository(
        database: ref.watch(appDatabaseProvider),
        sessionVault: ref.watch(sessionVaultProvider),
        config: ref.watch(appConfigProvider),
        remoteClient: ref.watch(remoteApiClientProvider),
      );
    });

final Provider<OdometerOcrService> odometerOcrServiceProvider =
    Provider<OdometerOcrService>((Ref ref) {
      return OdometerOcrService();
    });

class FleetState {
  const FleetState({
    this.vehicles = const <Vehicle>[],
    this.selectedVehicleId,
    this.isFleetOverviewMode = false,
    this.fleetOverview = const FleetOverviewSummary(),
    this.drivers = const <Driver>[],
    this.filterDriverId,
    this.entries = const <FuelEntry>[],
    this.analyzedEntries = const <AnalyzedFuelEntry>[],
    this.expenses = const <VehicleExpense>[],
    this.reminders = const <ServiceReminder>[],
    this.gloveboxProfile,
    this.summary = const VehicleFuelSummary(
      totalEntries: 0,
      latestOdometerKm: null,
      totalTrackedDistanceKm: 0,
      totalLiters: 0,
      totalCost: 0,
    ),
    this.isLoading = false,
    this.errorMessage,
  });

  final List<Vehicle> vehicles;
  final String? selectedVehicleId;
  final bool isFleetOverviewMode;
  final FleetOverviewSummary fleetOverview;
  final List<Driver> drivers;
  final String? filterDriverId;
  final List<FuelEntry> entries;
  final List<AnalyzedFuelEntry> analyzedEntries;
  final List<VehicleExpense> expenses;
  final List<ServiceReminder> reminders;
  final VehicleGloveboxProfile? gloveboxProfile;
  final VehicleFuelSummary summary;
  final bool isLoading;
  final String? errorMessage;

  Vehicle? get selectedVehicle {
    if (vehicles.isEmpty) return null;
    for (final Vehicle v in vehicles) {
      if (v.id == selectedVehicleId) return v;
    }
    return vehicles.first;
  }

  int get currentVehicleKm =>
      summary.latestOdometerKm ?? selectedVehicle?.initialKm ?? 0;

  List<AnalyzedFuelEntry> get analyzedNewestFirst =>
      analyzedEntries.reversed.toList(growable: false);

  /// Geçmiş listesi için: şoför filtresi yalnızca görünüme uygulanır.
  /// Tüketim (L/100 km), güncel kadran, kronoloji doğrulaması ve dışa aktarım
  /// her zaman aracın TÜM kayıtları üzerinden hesaplanır (V7 §3.1).
  List<AnalyzedFuelEntry> get historyNewestFirst {
    final String? driver = filterDriverId;
    final Iterable<AnalyzedFuelEntry> source = analyzedEntries.reversed;
    if (driver == null) return source.toList(growable: false);
    return source
        .where((AnalyzedFuelEntry a) => a.entry.driverId == driver)
        .toList(growable: false);
  }

  /// En acil olan başta. Depo sırası eklenme tarihine göredir; ana ekran ve
  /// Bakım listesi bunun yerine kalan km/güne bakar.
  List<ServiceReminder> get activeReminders {
    final int km = currentVehicleKm;
    return reminders.where((ServiceReminder r) => !r.isCompleted).toList()
      ..sort(
        (ServiceReminder a, ServiceReminder b) => a
            .evaluate(currentOdometerKm: km)
            .urgencyDays
            .compareTo(b.evaluate(currentOdometerKm: km).urgencyDays),
      );
  }

  List<ServiceReminder> get completedReminders => reminders
      .where((ServiceReminder r) => r.isCompleted)
      .toList(growable: false);

  FleetState copyWith({
    List<Vehicle>? vehicles,
    String? selectedVehicleId,
    bool? isFleetOverviewMode,
    FleetOverviewSummary? fleetOverview,
    List<Driver>? drivers,
    String? filterDriverId,
    bool clearDriverFilter = false,
    List<FuelEntry>? entries,
    List<AnalyzedFuelEntry>? analyzedEntries,
    List<VehicleExpense>? expenses,
    List<ServiceReminder>? reminders,
    VehicleGloveboxProfile? gloveboxProfile,
    VehicleFuelSummary? summary,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return FleetState(
      vehicles: vehicles ?? this.vehicles,
      selectedVehicleId: selectedVehicleId ?? this.selectedVehicleId,
      isFleetOverviewMode: isFleetOverviewMode ?? this.isFleetOverviewMode,
      fleetOverview: fleetOverview ?? this.fleetOverview,
      drivers: drivers ?? this.drivers,
      filterDriverId: clearDriverFilter
          ? null
          : (filterDriverId ?? this.filterDriverId),
      entries: entries ?? this.entries,
      analyzedEntries: analyzedEntries ?? this.analyzedEntries,
      expenses: expenses ?? this.expenses,
      reminders: reminders ?? this.reminders,
      gloveboxProfile: gloveboxProfile ?? this.gloveboxProfile,
      summary: summary ?? this.summary,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class FleetController extends Notifier<FleetState> {
  /// Her yenileme ve oturum değişiminde artar; geç gelen eski yanıtlar atılır
  /// (hızlı araç değişimi veya çıkış sırasında yanlış/önceki kullanıcının verisi görünmez).
  int _generation = 0;

  @override
  FleetState build() {
    // Yalnızca kullanıcı kimliği değişince yeniden kur (isSubmitting/hata vb. değişimleri yok say)
    final String? userId = ref.watch(
      authControllerProvider.select((AuthState s) => s.user?.id),
    );
    // Uyarı metinleri ve kurulu bildirimler dile bağlıdır
    ref.listen<AppLanguage>(languageProvider, (_, _) async {
      if (_currentUser == null) return;
      await refreshAll();
      unawaited(_syncReminderNotifications());
    });
    _generation++;
    if (userId == null) {
      return const FleetState();
    }
    Future<void>.microtask(() async {
      await refreshAll();
      // Oturum açılınca bildirim planı bu kullanıcının verisiyle yeniden kurulur
      unawaited(_syncReminderNotifications());
    });
    return const FleetState(isLoading: true);
  }

  AppUser? get _currentUser => ref.read(authControllerProvider).user;

  /// V10 — Tüm araçların tarihli hatırlatıcılarından yerel bildirim planını
  /// yeniden kurar (idempotent). Hata uygulama akışını etkilemez.
  Future<void> _syncReminderNotifications() async {
    final AppUser? user = _currentUser;
    if (user == null) return;
    try {
      final FleetRepository repo = ref.read(fleetRepositoryProvider);
      final List<ServiceReminder> all = <ServiceReminder>[];
      for (final Vehicle v in state.vehicles) {
        all.addAll(await repo.listReminders(ownerId: user.id, vehicleId: v.id));
      }
      if (_currentUser?.id != user.id) return;
      await ref
          .read(reminderNotificationServiceProvider)
          .reschedule(
            ReminderNotificationPlanner.plan(all, now: DateTime.now()),
          );
    } catch (_) {
      // Bildirim planı kurulamazsa hatırlatıcılar ana ekranda görünmeye devam eder
    }
  }

  Future<void> refreshAll({String? preferredVehicleId}) async {
    final AppUser? user = _currentUser;
    if (user == null) return;

    final int gen = ++_generation;
    bool stale() => gen != _generation || _currentUser?.id != user.id;

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final FleetRepository repo = ref.read(fleetRepositoryProvider);
      final FleetOverviewSummary fleetOverview = await repo.getFleetOverview(
        user.id,
      );
      final List<Vehicle> vehicles = fleetOverview.vehicleMetrics
          .map((VehicleFleetMetric m) => m.vehicle)
          .toList(growable: false);
      final List<Driver> drivers = await repo.listDrivers(user.id);

      String? activeVehicleId = preferredVehicleId ?? state.selectedVehicleId;
      if (vehicles.isNotEmpty &&
          (activeVehicleId == null ||
              !vehicles.any((Vehicle v) => v.id == activeVehicleId))) {
        activeVehicleId = vehicles.first.id;
      }

      List<FuelEntry> entries = const <FuelEntry>[];
      List<VehicleExpense> expenses = const <VehicleExpense>[];
      List<ServiceReminder> reminders = const <ServiceReminder>[];
      VehicleGloveboxProfile? glovebox;

      if (activeVehicleId != null) {
        entries = await repo.listFuelEntries(
          ownerId: user.id,
          vehicleId: activeVehicleId,
        );
        expenses = await repo.listExpenses(
          ownerId: user.id,
          vehicleId: activeVehicleId,
        );
        reminders = await repo.listReminders(
          ownerId: user.id,
          vehicleId: activeVehicleId,
        );
        glovebox = await repo.getGloveboxProfile(
          ownerId: user.id,
          vehicleId: activeVehicleId,
        );
      }

      Vehicle? activeVehicle;
      for (final Vehicle v in vehicles) {
        if (v.id == activeVehicleId) {
          activeVehicle = v;
          break;
        }
      }

      if (stale()) return;

      final bool keepFleetMode =
          vehicles.length > 1 && state.isFleetOverviewMode;

      state = FleetState(
        vehicles: vehicles,
        selectedVehicleId: activeVehicleId,
        isFleetOverviewMode: keepFleetMode,
        fleetOverview: fleetOverview,
        drivers: drivers,
        filterDriverId: state.filterDriverId,
        entries: entries,
        analyzedEntries: FuelAnalysisEngine.analyzeEntries(
          entries,
          vehicleTankCapacityLiters: activeVehicle?.tankCapacityLiters,
        ),
        expenses: expenses,
        reminders: reminders,
        gloveboxProfile: glovebox,
        summary: FuelAnalysisEngine.summarize(
          entries,
          expenses: expenses,
          vehicleTankCapacityLiters: activeVehicle?.tankCapacityLiters,
        ),
        isLoading: false,
      );
    } on AppException catch (e) {
      if (stale()) return;
      state = state.copyWith(isLoading: false, errorMessage: e.message);
    } catch (_) {
      if (stale()) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: tr('Veriler yüklenirken bir sorun oluştu.'),
      );
    }
  }

  void setFleetOverviewMode(bool enabled) {
    state = state.copyWith(
      isFleetOverviewMode: enabled && state.vehicles.length > 1,
    );
  }

  Future<void> selectVehicle(String vehicleId) async {
    if (vehicleId == state.selectedVehicleId && !state.isFleetOverviewMode) {
      return;
    }
    // Yeni aracın plakası eski aracın verileriyle birlikte görünmesin
    state = FleetState(
      vehicles: state.vehicles,
      selectedVehicleId: vehicleId,
      fleetOverview: state.fleetOverview,
      drivers: state.drivers,
      filterDriverId: state.filterDriverId,
      isLoading: true,
    );
    await refreshAll(preferredVehicleId: vehicleId);
  }

  /// Filtre yalnızca geçmiş görünümünü etkiler; veri yeniden çekilmez.
  Future<void> setDriverFilter(String? driverId) async {
    if (driverId == null || driverId.isEmpty) {
      state = state.copyWith(clearDriverFilter: true);
    } else {
      state = state.copyWith(filterDriverId: driverId);
    }
  }

  Future<Vehicle> addVehicle({
    required String name,
    required String plate,
    required FuelType fuelType,
    required int initialKm,
    required VehicleKind kind,
    double? tankCapacityLiters,
    double? monthlyBudget,
  }) async {
    final AppUser? user = _currentUser;
    if (user == null) throw AppException(tr('Oturum açık değil.'));
    final Vehicle created = await ref
        .read(fleetRepositoryProvider)
        .createVehicle(
          ownerId: user.id,
          name: name,
          plate: plate,
          fuelType: fuelType,
          initialKm: initialKm,
          kind: kind,
          tankCapacityLiters: tankCapacityLiters,
          monthlyBudget: monthlyBudget,
        );
    await refreshAll(preferredVehicleId: created.id);
    return created;
  }

  Future<void> updateVehicle({
    required String vehicleId,
    required String name,
    required String plate,
    required FuelType fuelType,
    required int initialKm,
    required VehicleKind kind,
    double? tankCapacityLiters,
    double? monthlyBudget,
  }) async {
    final AppUser? user = _currentUser;
    if (user == null) throw AppException(tr('Oturum açık değil.'));
    await ref
        .read(fleetRepositoryProvider)
        .updateVehicle(
          ownerId: user.id,
          vehicleId: vehicleId,
          name: name,
          plate: plate,
          fuelType: fuelType,
          initialKm: initialKm,
          kind: kind,
          tankCapacityLiters: tankCapacityLiters,
          monthlyBudget: monthlyBudget,
        );
    await refreshAll(preferredVehicleId: vehicleId);
  }

  Future<void> removeVehicle(String vehicleId) async {
    final AppUser? user = _currentUser;
    if (user == null) return;
    await ref
        .read(fleetRepositoryProvider)
        .deleteVehicle(ownerId: user.id, vehicleId: vehicleId);
    await refreshAll();
    unawaited(_syncReminderNotifications());
  }

  Future<Driver> addDriver({
    required String fullName,
    String? phone,
    String? note,
  }) async {
    final AppUser? user = _currentUser;
    if (user == null) throw AppException(tr('Oturum açık değil.'));
    final Driver created = await ref
        .read(fleetRepositoryProvider)
        .createDriver(
          ownerId: user.id,
          fullName: fullName,
          phone: phone,
          note: note,
        );
    await refreshAll();
    return created;
  }

  Future<void> removeDriver(String driverId) async {
    final AppUser? user = _currentUser;
    if (user == null) return;
    await ref
        .read(fleetRepositoryProvider)
        .deleteDriver(ownerId: user.id, driverId: driverId);
    if (state.filterDriverId == driverId) {
      state = state.copyWith(clearDriverFilter: true);
    }
    await refreshAll();
  }

  /// [save] bütçeyi bir üst basamağa taşırsa uyarı bırakır.
  Future<void> _watchBudget(
    String vehicleId,
    Future<void> Function() save,
  ) async {
    BudgetStatus? now() {
      final Vehicle? v = state.selectedVehicle;
      return v == null || v.id != vehicleId || state.isLoading
          ? null
          : VehicleInsights.budgetStatus(
              budget: v.monthlyBudget,
              entries: state.entries,
              expenses: state.expenses,
            );
    }

    final BudgetStatus? before = now();
    await save();
    await refreshAll(preferredVehicleId: vehicleId);
    if (before == null) return;
    final String? warning = now()?.warningAfter(before.level);
    if (warning != null) {
      ref.read(budgetNoticeProvider.notifier).show(warning);
    }
  }

  Future<void> addFuelEntry({
    required String vehicleId,
    required int odometerKm,
    required double liters,
    required double pricePerLiter,
    required double totalCost,
    required bool isFullTank,
    required DateTime recordedAt,
    bool isReserveLightOn = false,
    bool isUttsVerified = false,
    DrivingCondition drivingCondition = DrivingCondition.mixed,
    DateTime? imageCapturedAt,
    String? fuelSubType,
    String? driverId,
    String? stationName,
    String? notes,
    String? odometerImagePath,
  }) async {
    final AppUser? user = _currentUser;
    if (user == null) throw AppException(tr('Oturum açık değil.'));
    final bool sameVehicle = state.selectedVehicle?.id == vehicleId;
    final int previousKm = state.currentVehicleKm;
    await _watchBudget(
      vehicleId,
      () => ref
          .read(fleetRepositoryProvider)
          .addFuelEntry(
            ownerId: user.id,
            vehicleId: vehicleId,
            odometerKm: odometerKm,
            liters: liters,
            pricePerLiter: pricePerLiter,
            totalCost: totalCost,
            isFullTank: isFullTank,
            recordedAt: recordedAt,
            isReserveLightOn: isReserveLightOn,
            isUttsVerified: isUttsVerified,
            drivingCondition: drivingCondition,
            imageCapturedAt: imageCapturedAt,
            fuelSubType: fuelSubType,
            driverId: driverId,
            stationName: stationName,
            notes: notes,
            odometerImagePath: odometerImagePath,
          ),
    );
    if (sameVehicle && state.selectedVehicle?.id == vehicleId) {
      unawaited(_notifyKmThresholds(previousKm, state.currentVehicleKm));
    }
  }

  /// KM hatırlatıcısı eşiği (≤ 500 km kaldı / gecikti) bu kayıtla ilk kez
  /// geçildiyse bir kez anlık yerel bildirim gösterir.
  Future<void> _notifyKmThresholds(int previousKm, int currentKm) async {
    if (currentKm <= previousKm) return;
    final ReminderNotificationService notifier = ref.read(
      reminderNotificationServiceProvider,
    );
    for (final ServiceReminder r
        in ReminderNotificationPlanner.crossedKmThreshold(
          state.reminders,
          previousKm: previousKm,
          currentKm: currentKm,
        )) {
      await notifier.showNow(
        id: ReminderNotificationPlanner.stableId(r.id, 'km'),
        title: r.displayTitle,
        body: ReminderNotificationPlanner.kmBody(r, currentKm),
      );
    }
  }

  Future<void> updateFuelEntry({
    required String entryId,
    required String vehicleId,
    required int odometerKm,
    required double liters,
    required double pricePerLiter,
    required double totalCost,
    required bool isFullTank,
    required DateTime recordedAt,
    bool isReserveLightOn = false,
    bool isUttsVerified = false,
    DrivingCondition drivingCondition = DrivingCondition.mixed,
    DateTime? imageCapturedAt,
    String? fuelSubType,
    String? driverId,
    String? stationName,
    String? notes,
    String? odometerImagePath,
  }) async {
    final AppUser? user = _currentUser;
    if (user == null) throw AppException(tr('Oturum açık değil.'));
    await _watchBudget(
      vehicleId,
      () => ref
          .read(fleetRepositoryProvider)
          .updateFuelEntry(
            ownerId: user.id,
            entryId: entryId,
            vehicleId: vehicleId,
            odometerKm: odometerKm,
            liters: liters,
            pricePerLiter: pricePerLiter,
            totalCost: totalCost,
            isFullTank: isFullTank,
            recordedAt: recordedAt,
            isReserveLightOn: isReserveLightOn,
            isUttsVerified: isUttsVerified,
            drivingCondition: drivingCondition,
            imageCapturedAt: imageCapturedAt,
            fuelSubType: fuelSubType,
            driverId: driverId,
            stationName: stationName,
            notes: notes,
            odometerImagePath: odometerImagePath,
          ),
    );
  }

  Future<void> removeFuelEntry(String entryId) async {
    final AppUser? user = _currentUser;
    if (user == null) return;
    await ref
        .read(fleetRepositoryProvider)
        .deleteFuelEntry(ownerId: user.id, entryId: entryId);
    await refreshAll();
  }

  Future<void> addExpense({
    required String vehicleId,
    required ExpenseCategory category,
    required String title,
    required double amount,
    required DateTime recordedAt,
    int? odometerKm,
    String? notes,
    String? receiptImagePath,
  }) async {
    final AppUser? user = _currentUser;
    if (user == null) throw AppException(tr('Oturum açık değil.'));
    await _watchBudget(
      vehicleId,
      () => ref
          .read(fleetRepositoryProvider)
          .addExpense(
            ownerId: user.id,
            vehicleId: vehicleId,
            category: category,
            title: title,
            amount: amount,
            recordedAt: recordedAt,
            odometerKm: odometerKm,
            notes: notes,
            receiptImagePath: receiptImagePath,
          ),
    );
  }

  Future<void> updateExpense({
    required String expenseId,
    required String vehicleId,
    required ExpenseCategory category,
    required String title,
    required double amount,
    required DateTime recordedAt,
    int? odometerKm,
    String? notes,
  }) async {
    final AppUser? user = _currentUser;
    if (user == null) throw AppException(tr('Oturum açık değil.'));
    await _watchBudget(
      vehicleId,
      () => ref
          .read(fleetRepositoryProvider)
          .updateExpense(
            ownerId: user.id,
            expenseId: expenseId,
            category: category,
            title: title,
            amount: amount,
            recordedAt: recordedAt,
            odometerKm: odometerKm,
            notes: notes,
          ),
    );
  }

  Future<void> removeExpense(String expenseId) async {
    final AppUser? user = _currentUser;
    if (user == null) return;
    await ref
        .read(fleetRepositoryProvider)
        .deleteExpense(ownerId: user.id, expenseId: expenseId);
    await refreshAll();
  }

  Future<void> addReminder({
    required String vehicleId,
    required ReminderType type,
    required String title,
    int? targetKm,
    DateTime? targetDate,
    int? intervalKm,
    int? intervalMonths,
    String? notes,
  }) async {
    final AppUser? user = _currentUser;
    if (user == null) throw AppException(tr('Oturum açık değil.'));
    await ref
        .read(fleetRepositoryProvider)
        .addReminder(
          ownerId: user.id,
          vehicleId: vehicleId,
          type: type,
          title: title,
          targetKm: targetKm,
          targetDate: targetDate,
          intervalKm: intervalKm,
          intervalMonths: intervalMonths,
          notes: notes,
        );
    await refreshAll(preferredVehicleId: vehicleId);
    // İzin ilk hatırlatıcı eklenirken istenir (uygulama açılışında değil)
    unawaited(
      ref
          .read(reminderNotificationServiceProvider)
          .requestPermission()
          .then((_) => _syncReminderNotifications()),
    );
  }

  Future<void> completeReminder(ServiceReminder reminder) async {
    final AppUser? user = _currentUser;
    if (user == null) return;
    await ref
        .read(fleetRepositoryProvider)
        .completeOrAdvanceReminder(
          ownerId: user.id,
          reminder: reminder,
          currentOdometerKm: state.currentVehicleKm,
        );
    await refreshAll();
    unawaited(_syncReminderNotifications());
  }

  Future<void> removeReminder(String reminderId) async {
    final AppUser? user = _currentUser;
    if (user == null) return;
    await ref
        .read(fleetRepositoryProvider)
        .deleteReminder(ownerId: user.id, reminderId: reminderId);
    await refreshAll();
    unawaited(_syncReminderNotifications());
  }

  Future<void> saveGloveboxProfile({
    required String vehicleId,
    String? engineOilSpec,
    String? oilCapacityLiters,
    String? tireSizeAndPressure,
    TireSeasonType activeTireSeason = TireSeasonType.summer,
    int? tireMountedAtKm,
    String? batteryInstallDate,
    String? insuranceCompanyAndPolicyNo,
    String? kaskoCompanyAndPolicyNo,
    String? roadsideAssistancePhone,
    String? partCodesAndNotes,
  }) async {
    final AppUser? user = _currentUser;
    if (user == null) throw AppException(tr('Oturum açık değil.'));

    final VehicleGloveboxProfile profile = VehicleGloveboxProfile(
      vehicleId: vehicleId,
      ownerId: user.id,
      engineOilSpec: engineOilSpec,
      oilCapacityLiters: oilCapacityLiters,
      tireSizeAndPressure: tireSizeAndPressure,
      activeTireSeason: activeTireSeason,
      tireMountedAtKm: tireMountedAtKm,
      batteryInstallDate: batteryInstallDate,
      insuranceCompanyAndPolicyNo: insuranceCompanyAndPolicyNo,
      kaskoCompanyAndPolicyNo: kaskoCompanyAndPolicyNo,
      roadsideAssistancePhone: roadsideAssistancePhone,
      partCodesAndNotes: partCodesAndNotes,
      updatedAt: DateTime.now(),
    );
    await ref.read(fleetRepositoryProvider).saveGloveboxProfile(profile);
    await refreshAll(preferredVehicleId: vehicleId);
  }

  /// V8 — PDF rapor verisi: seçili araç veya tüm filo için, her aracın TÜM
  /// kayıtları (dönem başı mesafesi doğru olsun diye) okunup döneme göre süzülür.
  Future<FleetReportData> buildReport({
    required ReportPeriod period,
    required bool allVehicles,
  }) async {
    final AppUser? user = _currentUser;
    if (user == null) throw AppException(tr('Oturum açık değil.'));
    final List<Vehicle> targets = allVehicles
        ? state.vehicles
        : <Vehicle>[if (state.selectedVehicle != null) state.selectedVehicle!];
    if (targets.isEmpty) {
      throw AppException(tr('Rapor için önce bir araç ekleyiniz.'));
    }
    final FleetRepository repo = ref.read(fleetRepositoryProvider);
    final List<VehicleReportInput> inputs = <VehicleReportInput>[];
    for (final Vehicle v in targets) {
      inputs.add(
        VehicleReportInput(
          vehicle: v,
          entries: await repo.listFuelEntries(
            ownerId: user.id,
            vehicleId: v.id,
          ),
          expenses: await repo.listExpenses(ownerId: user.id, vehicleId: v.id),
        ),
      );
    }
    return FleetReportBuilder.build(
      vehicles: inputs,
      period: period,
      ownerName: user.fullName,
    );
  }

  /// V10 — Dış CSV (Fuelio/Drivvo/genel tablo) yakıt kayıtlarını seçili araca
  /// aktarır. Aynı KM'deki kayıt atlanır; reddedilen satırlar sayılır.
  Future<ImportReport> importFuelCsv(String rawCsv) async {
    final AppUser? user = _currentUser;
    final Vehicle? vehicle = state.selectedVehicle;
    if (user == null || vehicle == null) {
      throw AppException(tr('Önce bir araç seçmelisiniz.'));
    }

    final CsvImportParseResult parsed =
        AnalyticsAndExportService.parseExternalCsvDetailed(rawCsv);
    if (parsed.rows.isEmpty) {
      throw AppException(
        tr(
          'Geçerli yakıt satırı bulunamadı. Fuelio/Drivvo CSV dosyası veya '
          'Tarih;KM;Litre;Birim Fiyat;Tutar;İstasyon biçimi desteklenir.',
        ),
      );
    }

    final FleetRepository repo = ref.read(fleetRepositoryProvider);
    final FilledStops stops = FilledStops(
      await repo.listFuelEntries(ownerId: user.id, vehicleId: vehicle.id),
    );

    int imported = 0;
    int duplicates = 0;
    int rejected = parsed.skippedLines;
    for (final ImportedFuelRow row in parsed.rows) {
      final String? fuel = vehicle.fuelType.isDualFuel ? row.fuelSubType : null;
      if (stops.has(row.odometerKm, fuel)) {
        duplicates++;
        continue;
      }
      try {
        await repo.addFuelEntry(
          ownerId: user.id,
          vehicleId: vehicle.id,
          odometerKm: row.odometerKm,
          liters: row.liters,
          pricePerLiter: row.pricePerLiter,
          totalCost: row.totalCost,
          isFullTank: row.isFullTank,
          recordedAt: row.recordedAt,
          fuelSubType: fuel,
          stationName: row.stationName,
        );
        stops.add(row.odometerKm, fuel);
        imported++;
      } on RecordLimitException {
        await refreshAll(preferredVehicleId: vehicle.id);
        rethrow;
      } on SessionExpiredException {
        rethrow;
      } on AppException {
        // Kronolojiye uymayan / sunucunun reddettiği satır
        rejected++;
      }
    }

    await refreshAll(preferredVehicleId: vehicle.id);
    return ImportReport(
      imported: imported,
      duplicates: duplicates,
      rejected: rejected,
      format: parsed.detectedFormat,
    );
  }

  /// Hesaptaki bütün araçların yedek dosyası.
  Future<String> buildBackup({String? owner}) async {
    final AppUser? user = _currentUser;
    if (user == null) throw AppException(tr('Oturum açık değil.'));
    final FleetRepository repo = ref.read(fleetRepositoryProvider);
    return BackupFile(
      drivers: await repo.listDrivers(user.id),
      vehicles: <BackupVehicle>[
        for (final Vehicle v in await repo.listVehicles(user.id))
          BackupVehicle(
            vehicle: v,
            fuelEntries: await repo.listFuelEntries(
              ownerId: user.id,
              vehicleId: v.id,
            ),
            expenses: await repo.listExpenses(
              ownerId: user.id,
              vehicleId: v.id,
            ),
            reminders: await repo.listReminders(
              ownerId: user.id,
              vehicleId: v.id,
            ),
            glovebox: await repo.getGloveboxProfile(
              ownerId: user.id,
              vehicleId: v.id,
            ),
          ),
      ],
    ).encode(owner: owner);
  }

  /// Kontak yedeğini geri yükler. Aynı plakalı araç varsa kayıtlar ona eklenir
  /// (zaten olan atlanır), yoksa araç oluşturulur. Kimlikler yeniden üretilir;
  /// dosyadaki sahip ve fotoğraf alanları yok sayılır.
  Future<ImportReport> restoreBackupJson(String rawJson) async {
    final AppUser? user = _currentUser;
    if (user == null) throw AppException(tr('Oturum açık değil.'));

    final BackupFile backup = BackupFile.parse(rawJson);
    final FleetRepository repo = ref.read(fleetRepositoryProvider);
    int imported = 0;
    int duplicates = 0;
    int rejected = backup.invalidItems;
    Future<void> add(Future<void> Function() save) async {
      try {
        await save();
        imported++;
      } on RecordLimitException {
        rethrow;
      } on SessionExpiredException {
        rethrow;
      } on AppException {
        rejected++;
      }
    }

    String nameKey(String s) => s.trim().toLowerCase();
    String plateKey(String s) => s.replaceAll(' ', '').toUpperCase();
    String? firstId;
    try {
      final Map<String, String> driverByName = <String, String>{
        for (final Driver d in await repo.listDrivers(user.id))
          nameKey(d.fullName): d.id,
      };
      final Map<String, String> driverIds = <String, String>{};
      for (final Driver d in backup.drivers) {
        if (!driverByName.containsKey(nameKey(d.fullName))) {
          await add(() async {
            final Driver created = await repo.createDriver(
              ownerId: user.id,
              fullName: d.fullName,
              phone: d.phone,
              note: d.note,
            );
            driverByName[nameKey(d.fullName)] = created.id;
          });
        }
        final String? id = driverByName[nameKey(d.fullName)];
        if (id != null) driverIds[d.id] = id;
      }

      final Map<String, Vehicle> vehicleByPlate = <String, Vehicle>{
        for (final Vehicle v in await repo.listVehicles(user.id))
          plateKey(v.plate): v,
      };
      for (final BackupVehicle source in backup.vehicles) {
        final Vehicle v = source.vehicle;
        final Vehicle target;
        try {
          target = vehicleByPlate[plateKey(v.plate)] ??= await repo
              .createVehicle(
                ownerId: user.id,
                name: v.name,
                plate: v.plate,
                fuelType: v.fuelType,
                initialKm: v.initialKm,
                kind: v.kind,
                tankCapacityLiters: v.tankCapacityLiters,
                monthlyBudget: v.monthlyBudget,
              );
        } on RecordLimitException {
          rethrow;
        } on AppException {
          // Tek araçlık dosyada nedeni söylenir, filoda diğer araçlar sürer
          if (backup.vehicles.length == 1) rethrow;
          rejected += 1 + source.fuelEntries.length + source.expenses.length;
          continue;
        }
        firstId ??= target.id;

        final FilledStops stops = FilledStops(
          await repo.listFuelEntries(ownerId: user.id, vehicleId: target.id),
        );
        for (final FuelEntry e in source.fuelEntries) {
          if (stops.has(e.odometerKm, e.fuelSubType)) {
            duplicates++;
            continue;
          }
          stops.add(e.odometerKm, e.fuelSubType);
          await add(
            () => repo.addFuelEntry(
              ownerId: user.id,
              vehicleId: target.id,
              odometerKm: e.odometerKm,
              liters: e.liters,
              pricePerLiter: e.pricePerLiter,
              totalCost: e.totalCost,
              isFullTank: e.isFullTank,
              recordedAt: e.recordedAt,
              isReserveLightOn: e.isReserveLightOn,
              isUttsVerified: e.isUttsVerified,
              drivingCondition: e.drivingCondition,
              fuelSubType: e.fuelSubType,
              driverId: driverIds[e.driverId],
              stationName: e.stationName,
              notes: e.notes,
            ),
          );
        }

        final ExistingKeys expenses = ExistingKeys(
          (await repo.listExpenses(
            ownerId: user.id,
            vehicleId: target.id,
          )).map(BackupFile.expenseKey),
        );
        for (final VehicleExpense x in source.expenses) {
          if (expenses.take(BackupFile.expenseKey(x))) {
            duplicates++;
            continue;
          }
          await add(
            () => repo.addExpense(
              ownerId: user.id,
              vehicleId: target.id,
              category: x.category,
              title: x.title,
              amount: x.amount,
              recordedAt: x.recordedAt,
              odometerKm: x.odometerKm,
              notes: x.notes,
            ),
          );
        }

        final ExistingKeys reminders = ExistingKeys(
          (await repo.listReminders(
            ownerId: user.id,
            vehicleId: target.id,
          )).map(BackupFile.reminderKey),
        );
        for (final ServiceReminder r in source.reminders) {
          // Bitmiş iş yeniden kurulmaz
          if (r.isCompleted) continue;
          if (reminders.take(BackupFile.reminderKey(r))) {
            duplicates++;
            continue;
          }
          await add(
            () => repo.addReminder(
              ownerId: user.id,
              vehicleId: target.id,
              type: r.type,
              title: r.title,
              targetKm: r.targetKm,
              targetDate: r.targetDate,
              intervalKm: r.intervalKm,
              intervalMonths: r.intervalMonths,
              notes: r.notes,
            ),
          );
        }

        final VehicleGloveboxProfile? g = source.glovebox;
        if (g != null &&
            await repo.getGloveboxProfile(
                  ownerId: user.id,
                  vehicleId: target.id,
                ) ==
                null) {
          await add(
            () => repo.saveGloveboxProfile(
              g.copyFor(vehicleId: target.id, ownerId: user.id),
            ),
          );
        }
      }
    } finally {
      // Yarıda kalsa da eklenenler görünsün
      await refreshAll(preferredVehicleId: firstId);
      unawaited(_syncReminderNotifications());
    }
    return ImportReport(
      imported: imported,
      duplicates: duplicates,
      rejected: rejected,
      format: 'backup',
    );
  }
}

final NotifierProvider<FleetController, FleetState> fleetControllerProvider =
    NotifierProvider<FleetController, FleetState>(FleetController.new);
