import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/hybrid_fleet_repository.dart';
import '../../data/services/odometer_ocr_service.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/entities/fuel_entry.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/repositories/fleet_repository.dart';
import '../../domain/services/fuel_analysis_engine.dart';
import 'auth_provider.dart';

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
    this.drivers = const <Driver>[],
    this.filterDriverId,
    this.entries = const <FuelEntry>[],
    this.analyzedEntries = const <AnalyzedFuelEntry>[],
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
  final List<Driver> drivers;
  final String? filterDriverId;
  final List<FuelEntry> entries;
  final List<AnalyzedFuelEntry> analyzedEntries;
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

  /// Geçmiş listesinde en yeniden en eskiye doğru gösterim
  List<AnalyzedFuelEntry> get analyzedNewestFirst =>
      analyzedEntries.reversed.toList(growable: false);

  FleetState copyWith({
    List<Vehicle>? vehicles,
    String? selectedVehicleId,
    List<Driver>? drivers,
    String? filterDriverId,
    bool clearDriverFilter = false,
    List<FuelEntry>? entries,
    List<AnalyzedFuelEntry>? analyzedEntries,
    VehicleFuelSummary? summary,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return FleetState(
      vehicles: vehicles ?? this.vehicles,
      selectedVehicleId: selectedVehicleId ?? this.selectedVehicleId,
      drivers: drivers ?? this.drivers,
      filterDriverId:
          clearDriverFilter ? null : (filterDriverId ?? this.filterDriverId),
      entries: entries ?? this.entries,
      analyzedEntries: analyzedEntries ?? this.analyzedEntries,
      summary: summary ?? this.summary,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class FleetController extends Notifier<FleetState> {
  @override
  FleetState build() {
    final AuthState auth = ref.watch(authControllerProvider);
    final AppUser? user = auth.user;
    if (user == null) {
      return const FleetState();
    }
    Future<void>.microtask(() => refreshAll());
    return const FleetState(isLoading: true);
  }

  AppUser? get _currentUser => ref.read(authControllerProvider).user;

  Future<void> refreshAll({String? preferredVehicleId}) async {
    final AppUser? user = _currentUser;
    if (user == null) return;

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final FleetRepository repo = ref.read(fleetRepositoryProvider);
      final List<Vehicle> vehicles = await repo.listVehicles(user.id);
      final List<Driver> drivers = await repo.listDrivers(user.id);

      String? activeVehicleId = preferredVehicleId ?? state.selectedVehicleId;
      if (vehicles.isNotEmpty &&
          (activeVehicleId == null ||
              !vehicles.any((Vehicle v) => v.id == activeVehicleId))) {
        activeVehicleId = vehicles.first.id;
      }

      List<FuelEntry> entries = const <FuelEntry>[];
      if (activeVehicleId != null) {
        entries = await repo.listFuelEntries(
          ownerId: user.id,
          vehicleId: activeVehicleId,
          driverId: state.filterDriverId,
        );
      }

      state = FleetState(
        vehicles: vehicles,
        selectedVehicleId: activeVehicleId,
        drivers: drivers,
        filterDriverId: state.filterDriverId,
        entries: entries,
        analyzedEntries: FuelAnalysisEngine.analyzeEntries(entries),
        summary: FuelAnalysisEngine.summarize(entries),
        isLoading: false,
      );
    } on AppException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Veriler yüklenirken bir sorun oluştu.',
      );
    }
  }

  Future<void> selectVehicle(String vehicleId) async {
    if (vehicleId == state.selectedVehicleId) return;
    state = state.copyWith(selectedVehicleId: vehicleId);
    await refreshAll(preferredVehicleId: vehicleId);
  }

  Future<void> setDriverFilter(String? driverId) async {
    if (driverId == null || driverId.isEmpty) {
      state = state.copyWith(clearDriverFilter: true);
    } else {
      state = state.copyWith(filterDriverId: driverId);
    }
    await refreshAll();
  }

  Future<Vehicle> addVehicle({
    required String name,
    required String plate,
    required FuelType fuelType,
    required int initialKm,
    double? tankCapacityLiters,
  }) async {
    final AppUser? user = _currentUser;
    if (user == null) {
      throw const AppException('Oturum açık değil.');
    }
    final Vehicle created =
        await ref.read(fleetRepositoryProvider).createVehicle(
              ownerId: user.id,
              name: name,
              plate: plate,
              fuelType: fuelType,
              initialKm: initialKm,
              tankCapacityLiters: tankCapacityLiters,
            );
    await refreshAll(preferredVehicleId: created.id);
    return created;
  }

  Future<void> removeVehicle(String vehicleId) async {
    final AppUser? user = _currentUser;
    if (user == null) return;
    await ref.read(fleetRepositoryProvider).deleteVehicle(
          ownerId: user.id,
          vehicleId: vehicleId,
        );
    await refreshAll();
  }

  Future<Driver> addDriver({
    required String fullName,
    String? phone,
    String? note,
  }) async {
    final AppUser? user = _currentUser;
    if (user == null) {
      throw const AppException('Oturum açık değil.');
    }
    final Driver created = await ref.read(fleetRepositoryProvider).createDriver(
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
    await ref.read(fleetRepositoryProvider).deleteDriver(
          ownerId: user.id,
          driverId: driverId,
        );
    if (state.filterDriverId == driverId) {
      state = state.copyWith(clearDriverFilter: true);
    }
    await refreshAll();
  }

  Future<void> addFuelEntry({
    required String vehicleId,
    required int odometerKm,
    required double liters,
    required double pricePerLiter,
    required double totalCost,
    required bool isFullTank,
    required DateTime recordedAt,
    String? driverId,
    String? stationName,
    String? notes,
    String? odometerImagePath,
  }) async {
    final AppUser? user = _currentUser;
    if (user == null) {
      throw const AppException('Oturum açık değil.');
    }
    await ref.read(fleetRepositoryProvider).addFuelEntry(
          ownerId: user.id,
          vehicleId: vehicleId,
          odometerKm: odometerKm,
          liters: liters,
          pricePerLiter: pricePerLiter,
          totalCost: totalCost,
          isFullTank: isFullTank,
          recordedAt: recordedAt,
          driverId: driverId,
          stationName: stationName,
          notes: notes,
          odometerImagePath: odometerImagePath,
        );
    await refreshAll(preferredVehicleId: vehicleId);
  }

  Future<void> removeFuelEntry(String entryId) async {
    final AppUser? user = _currentUser;
    if (user == null) return;
    await ref.read(fleetRepositoryProvider).deleteFuelEntry(
          ownerId: user.id,
          entryId: entryId,
        );
    await refreshAll();
  }
}

final NotifierProvider<FleetController, FleetState> fleetControllerProvider =
    NotifierProvider<FleetController, FleetState>(FleetController.new);
