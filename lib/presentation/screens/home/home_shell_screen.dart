import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/app_release.dart';
import '../../../domain/entities/expense_and_reminder.dart';
import '../../../domain/entities/fleet_overview.dart';
import '../../../domain/entities/fuel_entry.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../data/services/auto_backup_store.dart';
import '../../../domain/services/analytics_and_export_service.dart';
import '../../../domain/services/backup_codec.dart';
import '../../../domain/services/vehicle_insights.dart';
import '../../providers/auth_provider.dart';
import '../../providers/auto_backup_provider.dart';
import '../../providers/fleet_provider.dart';
import '../../providers/release_provider.dart';
import '../../providers/review_provider.dart';
import '../../widgets/cards.dart';
import '../../widgets/fuel_entry_row.dart';
import '../../widgets/guarded_actions.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/secure_clipboard.dart';
import '../../widgets/wide_layout.dart';
import '../analytics/analytics_and_tools_screen.dart';
import '../analytics/report_charts.dart';
import '../expenses/expense_form_sheet.dart';
import '../expenses/expenses_and_reminders_screen.dart';
import '../fuel/add_fuel_entry_screen.dart';
import '../start/update_screen.dart';
import '../vehicles/fleet_management_screen.dart';
import '../vehicles/vehicle_form_sheet.dart';

class HomeShellScreen extends ConsumerStatefulWidget {
  const HomeShellScreen({super.key});

  @override
  ConsumerState<HomeShellScreen> createState() => _HomeShellScreenState();
}

class _HomeShellScreenState extends ConsumerState<HomeShellScreen> {
  int _tabIndex = 0;

  /// Bütçe uyarısı çıkan kayıttan sonra puan istenmez.
  bool _warned = false;

  Future<void> _openAddOrEditFuel(
    Vehicle? vehicle, {
    FuelEntry? existingEntry,
    bool preserveFleetMode = false,
  }) async {
    if (vehicle == null) {
      final Vehicle? created = await showAddVehicleSheet(context);
      if (created == null || !mounted) return;
      await openPage<bool>(context, AddFuelEntryScreen(vehicle: created));
      return;
    }

    final FleetController notifier = ref.read(fleetControllerProvider.notifier);
    final FleetState current = ref.read(fleetControllerProvider);
    final bool restoreFleet = preserveFleetMode && current.isFleetOverviewMode;

    if (current.selectedVehicle?.id != vehicle.id) {
      await notifier.selectVehicle(vehicle.id);
    }
    if (!mounted) return;

    _warned = false;
    final bool? saved = await openPage<bool>(
      context,
      AddFuelEntryScreen(vehicle: vehicle, existingEntry: existingEntry),
    );
    if (!mounted) return;
    if (saved == true && existingEntry == null && !_warned) {
      unawaited(maybeAskForReview(ref));
    }
    if (restoreFleet) notifier.setFleetOverviewMode(true);
  }

  Future<void> _openVehiclePicker(FleetState fleet) => showKontakSheet<void>(
    context,
    (BuildContext ctx) => _VehiclePickerSheet(
      fleet: fleet,
      // Filo görünümü yalnızca Özet'te anlamlı
      showFleet: _tabIndex == 0,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final FleetState fleet = ref.watch(fleetControllerProvider);
    final String? recoveryKey = ref.watch(
      authControllerProvider.select((AuthState s) => s.pendingRecoveryKey),
    );
    ref.listen(budgetNoticeProvider, (_, String? text) {
      if (text == null) return;
      _warned = true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
      ref.read(budgetNoticeProvider.notifier).show(null);
    });
    final KontakTokens t = KontakTokens.of(context);
    final bool wide = isWideLayout(context);
    void go(int i) => setState(() => _tabIndex = i);
    final Vehicle? vehicle = fleet.selectedVehicle;
    final bool onHero = _tabIndex == 0 && vehicle != null;
    final bool fleetMode =
        _tabIndex == 0 &&
        fleet.isFleetOverviewMode &&
        fleet.vehicles.length > 1;

    final AppUpdate? update = ref.watch(appUpdateProvider).value;
    final AppVersion? postponed = ref.watch(
      releaseMemoryProvider.select((ReleaseMemory m) => m.postponed),
    );

    // Geciken veya yaklaşan iş varsa Bakım simgesinde işaret durur
    final bool due = fleet.activeReminders.any((ServiceReminder r) {
      final ReminderStatus st = r.evaluate(
        currentOdometerKm: fleet.currentVehicleKm,
      );
      return st.isOverdue || st.isDueSoon;
    });

    final Widget page = Scaffold(
      appBar: AppBar(
        backgroundColor: onHero ? t.hero : null,
        foregroundColor: onHero ? AppColors.onPetrol : null,
        systemOverlayStyle: (onHero || t.isDark)
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        titleSpacing: kPageInset,
        title: onHero
            ? _HeroTitle(
                vehicle: vehicle,
                fleetCount: fleetMode ? fleet.vehicles.length : null,
              )
            : Text(switch (_tabIndex) {
                0 => 'Kontak',
                1 => tr('Geçmiş'),
                2 => tr('Bakım ve gider'),
                3 => tr('Rapor'),
                _ => tr('Garaj'),
              }),
        actions: <Widget>[
          // Farede aşağı çekerek yenileme yoktur
          if (wide && vehicle != null)
            IconButton(
              tooltip: tr('Yenile'),
              color: onHero ? AppColors.onPetrolSub : t.subInk,
              onPressed: () =>
                  ref.read(fleetControllerProvider.notifier).refreshAll(),
              icon: const Icon(Icons.refresh, size: 22),
            ),
          if (vehicle != null && _tabIndex != 4)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppTheme.radius),
                onTap: () => _openVehiclePicker(fleet),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: <Widget>[
                      if (!onHero) PlateBadge(vehicle.plate),
                      Icon(
                        Icons.unfold_more,
                        size: 22,
                        color: onHero ? AppColors.onPetrolSub : t.subInk,
                        semanticLabel: tr('Araç seç'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (recoveryKey != null) _RecoveryKeyPanel(recoveryKey: recoveryKey),
          if (update != null && update.latest != postponed)
            NoticeBar(
              tr('{0} sürümü hazır', <Object?>[update.latest]),
              level: NoticeLevel.neutral,
              fullBleed: true,
              onTap: () => openUpdateScreen(context, update),
            ),
          // Kayıtlar ekrandayken yenileme başarısız olursa sessiz kalınmaz
          if (fleet.errorMessage != null && fleet.vehicles.isNotEmpty)
            NoticeBar(
              tr('{0} Tekrar denemek için dokunun.', <Object?>[
                fleet.errorMessage!,
              ]),
              fullBleed: true,
              onTap: () =>
                  ref.read(fleetControllerProvider.notifier).refreshAll(),
            ),
          Expanded(
            child: IndexedStack(
              index: _tabIndex,
              children: <Widget>[
                _DashboardTab(
                  fleet: fleet,
                  onAddFuelTap: () => _openAddOrEditFuel(vehicle),
                  onAddFuelForVehicleTap: (Vehicle v) =>
                      _openAddOrEditFuel(v, preserveFleetMode: true),
                  onEditFuelTap: (FuelEntry e) =>
                      _openAddOrEditFuel(vehicle, existingEntry: e),
                  onSeeAllTap: () => go(1),
                  onOpenRemindersTap: () => go(2),
                  onOpenReportTap: () => go(3),
                ),
                _HistoryTab(
                  fleet: fleet,
                  onAddFuelTap: () => _openAddOrEditFuel(vehicle),
                  onEditFuelTap: (FuelEntry e) =>
                      _openAddOrEditFuel(vehicle, existingEntry: e),
                ),
                const ExpensesAndRemindersView(),
                const AnalyticsAndToolsView(),
                const FleetManagementView(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : _BottomBar(index: _tabIndex, due: due, onChanged: go),
    );
    if (!wide) return page;
    return Row(
      children: <Widget>[
        _SideNav(index: _tabIndex, due: due, onChanged: go),
        Expanded(child: page),
      ],
    );
  }
}

class _HeroTitle extends StatelessWidget {
  const _HeroTitle({required this.vehicle, this.fleetCount});

  final Vehicle vehicle;
  final int? fleetCount;

  @override
  Widget build(BuildContext context) {
    if (fleetCount != null) {
      return Text(
        tr('Tüm filo, {0} araç', <Object?>[fleetCount]),
        style: const TextStyle(color: AppColors.onPetrol),
      );
    }
    return Row(
      children: <Widget>[
        PlateBadge(vehicle.plate, large: true),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            vehicle.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              letterSpacing: 0,
              color: AppColors.onPetrol,
            ),
          ),
        ),
      ],
    );
  }
}

List<(IconData, String)> get _tabs => <(IconData, String)>[
  (Icons.speed, tr('Özet')),
  (Icons.receipt_long, tr('Geçmiş')),
  (Icons.build_outlined, tr('Bakım')),
  (Icons.bar_chart, tr('Rapor')),
  (Icons.garage_outlined, tr('Garaj')),
];

/// Geniş ekranda alt menünün yerini alan petrol kenar menüsü.
class _SideNav extends StatelessWidget {
  const _SideNav({
    required this.index,
    required this.due,
    required this.onChanged,
  });

  final int index;
  final bool due;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.petrolDeep,
    child: SizedBox(
      width: kSideNavWidth,
      child: SafeArea(
        right: false,
        child: ListView(
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 26),
              child: Row(
                children: <Widget>[
                  KontakBrandMark(size: 36),
                  SizedBox(width: 10),
                  Text(
                    'Kontak',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.6,
                      color: AppColors.onPetrol,
                    ),
                  ),
                ],
              ),
            ),
            for (final (int i, (IconData icon, String label)) in _tabs.indexed)
              Semantics(
                button: true,
                selected: i == index,
                child: InkWell(
                  onTap: () => onChanged(i),
                  child: Container(
                    height: 50,
                    padding: const EdgeInsets.only(left: 17),
                    decoration: BoxDecoration(
                      color: i == index ? AppColors.petrol : null,
                      border: Border(
                        left: BorderSide(
                          width: 3,
                          color: i == index
                              ? AppColors.signal
                              : Colors.transparent,
                        ),
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        _TabIcon(icon, on: i == index, due: due && i == 2),
                        const SizedBox(width: 14),
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: i == index
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: i == index
                                ? AppColors.onPetrol
                                : AppColors.onPetrolSub,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _TabIcon extends StatelessWidget {
  const _TabIcon(this.icon, {required this.on, required this.due});

  final IconData icon;
  final bool on;
  final bool due;

  @override
  Widget build(BuildContext context) => Badge(
    isLabelVisible: due,
    smallSize: 8,
    backgroundColor: AppColors.signal,
    child: Icon(
      icon,
      size: 22,
      color: on ? AppColors.onPetrol : AppColors.onPetrolSub,
      semanticLabel: due ? tr('Yaklaşan işler') : null,
    ),
  );
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.index,
    required this.due,
    required this.onChanged,
  });

  final int index;
  final bool due;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.petrol,
      child: SafeArea(
        top: false,
        child: Row(
          children: <Widget>[
            for (int i = 0; i < _tabs.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == index,
                  child: InkWell(
                    onTap: () => onChanged(i),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 60),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            width: 3,
                            color: i == index
                                ? AppColors.signal
                                : Colors.transparent,
                          ),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          _TabIcon(
                            _tabs[i].$1,
                            on: i == index,
                            due: due && i == 2,
                          ),
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _tabs[i].$2,
                              maxLines: 1,
                              textScaler: MediaQuery.textScalerOf(context)
                                  .clamp(maxScaleFactor: 1.3),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: i == index
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: i == index
                                    ? AppColors.onPetrol
                                    : AppColors.onPetrolSub,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _VehiclePickerSheet extends ConsumerWidget {
  const _VehiclePickerSheet({required this.fleet, required this.showFleet});

  final FleetState fleet;
  final bool showFleet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final KontakTokens t = KontakTokens.of(context);
    final FleetController notifier = ref.read(fleetControllerProvider.notifier);
    final bool fleetMode = showFleet && fleet.isFleetOverviewMode;

    Widget option({
      required Widget child,
      required bool selected,
      required VoidCallback onTap,
    }) => Semantics(
      selected: selected,
      child: InkWell(
        onTap: () {
          Navigator.of(context).pop();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: kPageInset,
            vertical: 14,
          ),
          child: Row(
            children: <Widget>[
              Expanded(child: child),
              if (selected) Icon(Icons.check, size: 20, color: t.accent),
            ],
          ),
        ),
      ),
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(top: 10, bottom: 12),
        child: Section(
          title: tr('Araç seç'),
          action: (
            tr('Araç ekle'),
            () {
              // Alt pencere kapanınca bu context geçersizleşir
              final NavigatorState nav = Navigator.of(context);
              final BuildContext root = nav.context;
              nav.pop();
              showAddVehicleSheet(root);
            },
          ),
          children: <Widget>[
            if (showFleet && fleet.vehicles.length > 1)
              option(
                selected: fleetMode,
                onTap: () => notifier.setFleetOverviewMode(true),
                child: Text(
                  tr('Tüm filo ({0})', <Object?>[fleet.vehicles.length]),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: t.ink,
                  ),
                ),
              ),
            for (final Vehicle v in fleet.vehicles)
              option(
                selected: !fleetMode && fleet.selectedVehicle?.id == v.id,
                onTap: () => notifier.selectVehicle(v.id),
                child: Row(
                  children: <Widget>[
                    PlateBadge(v.plate),
                    const SizedBox(width: 12),
                    if (v.kind == VehicleKind.motorcycle) ...<Widget>[
                      Icon(
                        vehicleIcon(v.kind),
                        size: 18,
                        color: t.subInk,
                        semanticLabel: v.kind.label,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        v.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, color: t.ink),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RecoveryKeyPanel extends ConsumerWidget {
  const _RecoveryKeyPanel({required this.recoveryKey});

  final String recoveryKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final KontakTokens t = KontakTokens.of(context);
    return Container(
      width: double.infinity,
      color: t.warningBg,
      padding: const EdgeInsets.fromLTRB(kPageInset, 14, 10, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            tr('Kurtarma anahtarı'),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: t.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            tr('Şifrenizi unutursanız gerekir, bir yere yazın.'),
            style: TextStyle(fontSize: 13.5, color: t.ink),
          ),
          const SizedBox(height: 10),
          SelectableText(
            recoveryKey,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.2,
              color: t.ink,
              fontFeatures: AppTheme.tabularNums,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              TextButton(
                onPressed: () {
                  copySensitiveToClipboard(recoveryKey);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        tr('Kopyalandı. Pano 60 sn sonra temizlenir.'),
                      ),
                    ),
                  );
                },
                child: Text(tr('Kopyala')),
              ),
              TextButton(
                onPressed: () => ref
                    .read(authControllerProvider.notifier)
                    .dismissRecoveryKeyBanner(),
                child: Text(tr('Not ettim')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Uygulama yeniden kuruldu: telefon yedeğinden gelen kayıtlar önerilir.
class _FoundBackupView extends ConsumerStatefulWidget {
  const _FoundBackupView(this.found);

  final FoundBackup found;

  @override
  ConsumerState<_FoundBackupView> createState() => _FoundBackupViewState();
}

class _FoundBackupViewState extends ConsumerState<_FoundBackupView> {
  bool _busy = false;

  Future<void> _restore() async {
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await runGuarded(context, () async {
      final ImportReport report = await ref
          .read(autoBackupProvider.notifier)
          .restore();
      messenger.showSnackBar(SnackBar(content: Text(report.summary)));
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final FoundBackup f = widget.found;
    return KontakEmptyState(
      icon: Icons.settings_backup_restore,
      title: tr('Kayıtlarınız bulundu'),
      subtitle: <String>[
        tr('{0} araç, {1} kayıt', <Object?>[f.vehicles, f.records]),
        if (f.savedAt != null)
          TrFormatters.dateTime(f.savedAt!, includeTime: false),
        tr('Fotoğraflar yedekte yoktur.'),
      ].join('\n'),
      actionLabel: _busy ? tr('Yükleniyor') : tr('Geri yükle'),
      onAction: _busy ? () {} : _restore,
      secondLabel: tr('Yeni araç ekle'),
      onSecond: _busy ? null : () => showAddVehicleSheet(context),
    );
  }
}

class _DashboardTab extends ConsumerWidget {
  const _DashboardTab({
    required this.fleet,
    required this.onAddFuelTap,
    required this.onAddFuelForVehicleTap,
    required this.onEditFuelTap,
    required this.onSeeAllTap,
    required this.onOpenRemindersTap,
    required this.onOpenReportTap,
  });

  final FleetState fleet;
  final VoidCallback onAddFuelTap;
  final void Function(Vehicle vehicle) onAddFuelForVehicleTap;
  final void Function(FuelEntry entry) onEditFuelTap;
  final VoidCallback onSeeAllTap;
  final VoidCallback onOpenRemindersTap;
  final VoidCallback onOpenReportTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (fleet.isLoading && fleet.vehicles.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    // Yükleme hatası "araç yok" boş ekranıyla karıştırılmamalı
    if (fleet.errorMessage != null && fleet.vehicles.isEmpty) {
      return KontakEmptyState(
        title: tr('Veriler yüklenemedi'),
        subtitle: fleet.errorMessage,
        actionLabel: tr('Tekrar dene'),
        onAction: () => ref.read(fleetControllerProvider.notifier).refreshAll(),
      );
    }

    final Vehicle? vehicle = fleet.selectedVehicle;
    if (vehicle == null) {
      final AutoBackupState? backup = ref.watch(autoBackupProvider).value;
      final FoundBackup? found = backup?.found;
      if (found != null) return _FoundBackupView(found);
      return KontakEmptyState(
        icon: Icons.directions_car_outlined,
        title: tr('Aracınızı ekleyin'),
        subtitle: (backup?.otherAccount ?? false)
            ? tr(
                'Bu telefonda bir hesabın yedeği var. Geri almak için aynı '
                'e-postayla hesap oluşturun.',
              )
            : tr('Plaka ve güncel kilometre yeterli.'),
        actionLabel: tr('Araç ekle'),
        onAction: () => showAddVehicleSheet(context),
      );
    }

    if (fleet.vehicles.length > 1 && fleet.isFleetOverviewMode) {
      return _FleetOverviewView(
        fleet: fleet,
        onAddFuelForVehicle: onAddFuelForVehicleTap,
      );
    }

    final VehicleFuelSummary s = fleet.summary;
    final AnalyzedFuelEntry? latest = s.latestAnalyzed;
    final String unit = vehicle.fuelType.unitSymbol;
    final int km = fleet.currentVehicleKm;
    final bool wide = isWideLayout(context);
    final bool any = s.totalEntries > 0 || s.totalExpensesCost > 0;
    final List<AnalyzedFuelEntry> recent = fleet.analyzedNewestFirst
        .take(wide ? 6 : 4)
        .toList(growable: false);

    final Widget upcoming = _UpcomingSection(
      reminders: fleet.activeReminders,
      currentKm: km,
      onTap: onOpenRemindersTap,
    );
    final BudgetStatus? budget = VehicleInsights.budgetStatus(
      budget: vehicle.monthlyBudget,
      entries: fleet.entries,
      expenses: fleet.expenses,
    );
    final Widget monthly = Section(
      title: tr('Aylık gider'),
      action: (tr('Rapor'), onOpenReportTap),
      children: <Widget>[
        MonthlyCostChart(
          key: ValueKey<String>(vehicle.id),
          buckets: AnalyticsAndExportService.buildLast6MonthsBuckets(
            entries: fleet.entries,
            expenses: fleet.expenses,
          ),
        ),
      ],
    );
    final Widget fills = Section(
      title: tr('Son dolumlar'),
      action: fleet.analyzedEntries.length > recent.length
          ? (tr('Tümü'), onSeeAllTap)
          : null,
      children: <Widget>[
        if (recent.isEmpty)
          LedgerRow(
            icon: Icons.local_gas_station_outlined,
            label: tr('İlk dolumu ekleyin'),
            note: tr('Tüketim ikinci dolu depodan sonra hesaplanır.'),
            onTap: onAddFuelTap,
          ),
        for (final AnalyzedFuelEntry a in recent)
          FuelEntryRow(
            key: ValueKey<String>(a.entry.id),
            analyzed: a,
            unit: unit,
            onEdit: () => onEditFuelTap(a.entry),
          ),
      ],
    );
    final Widget totals = Section(
      title: tr('Toplamlar'),
      children: <Widget>[
        if (s.totalTrackedDistanceKm > 0)
          LedgerRow(
            icon: Icons.add_road,
            label: tr('Yol'),
            value: TrFormatters.km(s.totalTrackedDistanceKm),
          ),
        if (s.totalEntries > 0)
          LedgerRow(
            icon: Icons.local_gas_station_outlined,
            label: tr('Yakıt'),
            note: TrFormatters.liters(s.totalLiters, unit: unit),
            value: TrFormatters.currency(s.totalCost),
          ),
        if (s.totalExpensesCost > 0)
          LedgerRow(
            icon: Icons.build_outlined,
            label: tr('Bakım ve gider'),
            value: TrFormatters.currency(s.totalExpensesCost),
          ),
      ],
    );

    return RefreshIndicator(
      onRefresh: () => ref.read(fleetControllerProvider.notifier).refreshAll(),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: <Widget>[
          HeroPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                OdometerDrums(key: ValueKey<String>(vehicle.id), km: km),
                if (latest != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Text(
                    <String>[
                      TrFormatters.shortDate(latest.entry.recordedAt),
                      if (!latest.isBaseline &&
                          (latest.distanceDeltaKm ?? 0) > 0)
                        tr('önceki dolumdan beri {0}', <Object?>[
                          TrFormatters.km(latest.distanceDeltaKm!),
                        ]),
                    ].join(', '),
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.onPetrolSub,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                _HeroActions(
                  onFuel: onAddFuelTap,
                  onExpense: () => showExpenseFormSheet(
                    context,
                    vehicle: vehicle,
                    currentKm: km,
                  ),
                ),
                ..._figures(vehicle, s, unit),
              ],
            ),
          ),
          if (s.anomalyCount > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(kPageInset, 14, kPageInset, 0),
              child: NoticeBar(
                tr('{0} kayıtta uyarı var', <Object?>[s.anomalyCount]),
                onTap: onSeeAllTap,
              ),
            ),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  flex: 11,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (budget != null) _BudgetSection(budget),
                      if (any) monthly,
                      fills,
                    ],
                  ),
                ),
                Expanded(
                  flex: 9,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[upcoming, if (any) totals],
                  ),
                ),
              ],
            )
          else ...<Widget>[
            upcoming,
            if (budget != null) _BudgetSection(budget),
            if (any) monthly,
            fills,
            if (any) totals,
          ],
        ],
      ),
    );
  }

  List<Widget> _figures(Vehicle vehicle, VehicleFuelSummary s, String unit) {
    final MonthPace? pace = VehicleInsights.monthPace(
      entries: fleet.entries,
      expenses: fleet.expenses,
    );
    final int? range = VehicleInsights.fullTankRangeKm(
      tankLiters: vehicle.tankCapacityLiters,
      per100Km: s.averageConsumptionPer100Km,
    );
    final List<Figure> figures = <Figure>[
      if (s.averageConsumptionPer100Km != null)
        Figure(
          tr('Ortalama tüketim'),
          s.averageConsumptionPer100Km!,
          (double v) => TrFormatters.per100(v, unit: unit),
          note: s.isAverageEstimated
              ? tr('Yaklaşık, tam dolum yok')
              : range == null
              ? null
              : tr('Dolu depoyla {0}', <Object?>[TrFormatters.km(range)]),
        ),
      if (s.totalOwnershipCostPerKm != null)
        Figure(
          tr('Km maliyeti'),
          s.totalOwnershipCostPerKm!,
          TrFormatters.costPerKm,
          note: tr('Yakıt ve giderler'),
        ),
      if (pace != null)
        Figure(
          tr('Bu ay'),
          pace.current,
          TrFormatters.currency,
          note: tr('Geçen ay bugüne dek {0}', <Object?>[
            TrFormatters.currency(pace.previous),
          ]),
        ),
    ];
    return figures.isEmpty
        ? const <Widget>[]
        : <Widget>[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(color: Color(0x33B4D0D5)),
            ),
            HeroFigures(figures),
          ];
  }
}

/// Bu ay harcanan ve kalan.
class _BudgetSection extends StatelessWidget {
  const _BudgetSection(this.status);

  final BudgetStatus status;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final Color? tone = switch (status.level) {
      BudgetLevel.calm => null,
      BudgetLevel.near => t.warning,
      BudgetLevel.over => t.danger,
    };
    return Section(
      title: tr('Aylık bütçe'),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(kPageInset, 14, kPageInset, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 2,
                children: <Widget>[
                  Text(
                    status.headline,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.4,
                      color: status.level == BudgetLevel.over
                          ? t.danger
                          : t.ink,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                  Text(
                    tr('{0} üzerinden', <Object?>[
                      TrFormatters.currency(status.budget),
                    ]),
                    style: TextStyle(
                      fontSize: 13.5,
                      color: t.subInk,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Meter(status.ratio, color: tone),
            ],
          ),
        ),
      ],
    );
  }
}

/// Sarı "Yakıt ekle" ve çerçeveli "Gider ekle".
class _HeroActions extends StatelessWidget {
  const _HeroActions({required this.onFuel, required this.onExpense});

  final VoidCallback onFuel;
  final VoidCallback onExpense;

  @override
  Widget build(BuildContext context) {
    Widget label(String s) => FittedBox(child: Text(s, maxLines: 1));
    final Widget row = Row(
      children: <Widget>[
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: onFuel,
            icon: const Icon(Icons.local_gas_station_outlined, size: 20),
            label: label(tr('Yakıt ekle')),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.onPetrol,
              backgroundColor: Colors.transparent,
              minimumSize: const Size.fromHeight(50),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              side: const BorderSide(color: Color(0x80B4D0D5)),
            ),
            onPressed: onExpense,
            icon: const Icon(Icons.add, size: 20),
            label: label(tr('Gider ekle')),
          ),
        ),
      ],
    );
    return isWideLayout(context) ? SizedBox(width: 340, child: row) : row;
  }
}

/// En acil üç hatırlatıcı.
class _UpcomingSection extends StatelessWidget {
  const _UpcomingSection({
    required this.reminders,
    required this.currentKm,
    required this.onTap,
  });

  final List<ServiceReminder> reminders;
  final int currentKm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Section(
    title: tr('Yaklaşan işler'),
    action: reminders.isEmpty ? null : (tr('Tümü'), onTap),
    children: <Widget>[
      if (reminders.isEmpty)
        LedgerRow(
          icon: Icons.notifications_none,
          label: tr('Hatırlatıcı ekle'),
          note: tr('Bakım, muayene, sigorta'),
          onTap: onTap,
        ),
      for (final ServiceReminder r in reminders.take(3))
        InkWell(
          key: ValueKey<String>(r.id),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: kPageInset,
              vertical: 12,
            ),
            child: ReminderHead(reminder: r, currentKm: currentKm),
          ),
        ),
    ],
  );
}

/// Süzülen kayıtların toplamı.
class _HistorySummary extends StatelessWidget {
  const _HistorySummary(this.list, {required this.unit});

  final List<AnalyzedFuelEntry> list;
  final String unit;

  @override
  Widget build(BuildContext context) {
    double liters = 0;
    double cost = 0;
    for (final AnalyzedFuelEntry a in list) {
      liters += a.entry.liters;
      cost += a.entry.totalCost;
    }
    return FigureCard(<Figure>[
      Figure(
        tr('Dolum'),
        list.length.toDouble(),
        (double v) => TrFormatters.integer(v.round()),
      ),
      Figure(
        tr('Miktar'),
        liters,
        (double v) => TrFormatters.liters(v, unit: unit),
      ),
      Figure(
        tr('Ort. fiyat'),
        liters > 0 ? cost / liters : 0,
        (double v) => TrFormatters.unitPrice(v, unit: unit),
      ),
      Figure(tr('Tutar'), cost, TrFormatters.currency),
    ]);
  }
}

class _FleetOverviewView extends ConsumerStatefulWidget {
  const _FleetOverviewView({
    required this.fleet,
    required this.onAddFuelForVehicle,
  });

  final FleetState fleet;
  final void Function(Vehicle vehicle) onAddFuelForVehicle;

  @override
  ConsumerState<_FleetOverviewView> createState() => _FleetOverviewViewState();
}

class _FleetOverviewViewState extends ConsumerState<_FleetOverviewView> {
  /// Arama kutusu yalnızca liste ekrana sığmayacak kadar uzunsa çıkar.
  static const int _searchThreshold = 6;

  String _query = '';

  @override
  Widget build(BuildContext context) {
    final FleetOverviewSummary o = widget.fleet.fleetOverview;
    final bool searchable = o.vehicleMetrics.length >= _searchThreshold;
    final String q = searchable ? TrFormatters.searchKey(_query) : '';
    bool hit(String? s) => s != null && TrFormatters.searchKey(s).contains(q);

    final List<VehicleFleetMetric> rows = o.vehicleMetrics
        .where(
          (VehicleFleetMetric m) =>
              q.isEmpty ||
              hit(m.vehicle.plate) ||
              hit(m.vehicle.name) ||
              hit(m.lastDriverName),
        )
        .toList(growable: false);

    double most = 1;
    for (final VehicleFleetMetric m in o.vehicleMetrics) {
      if (m.grandTotalCost > most) most = m.grandTotalCost;
    }

    final double gutter = tabListPadding(context).right;
    return RefreshIndicator(
      onRefresh: () => ref.read(fleetControllerProvider.notifier).refreshAll(),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: <Widget>[
          HeroPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    TrFormatters.currency(o.grandTotalFleetCost),
                    style: const TextStyle(
                      color: AppColors.onPetrol,
                      fontSize: 34,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -1,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr('{0} yol, {1} dolum', <Object?>[
                    TrFormatters.km(o.totalFleetDistanceKm),
                    o.totalEntries,
                  ]),
                  style: const TextStyle(
                    color: AppColors.onPetrolSub,
                    fontSize: 14,
                    fontFeatures: AppTheme.tabularNums,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Divider(color: Color(0x33B4D0D5)),
                ),
                HeroFigures(<Figure>[
                  Figure(
                    tr('Yakıt'),
                    o.totalFleetFuelCost,
                    TrFormatters.currency,
                  ),
                  Figure(
                    tr('Bakım ve gider'),
                    o.totalFleetExpenseCost,
                    TrFormatters.currency,
                  ),
                ]),
              ],
            ),
          ),
          if (o.vehiclesWithAlertsCount > 0)
            Padding(
              padding: EdgeInsets.fromLTRB(
                kPageInset,
                14,
                kPageInset + gutter,
                0,
              ),
              child: NoticeBar(
                tr('{0} araçta gecikmiş bakım var', <Object?>[
                  o.vehiclesWithAlertsCount,
                ]),
              ),
            ),
          if (searchable)
            Padding(
              padding: EdgeInsets.fromLTRB(
                kPageInset,
                14,
                kPageInset + gutter,
                0,
              ),
              child: TextField(
                onChanged: (String v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: tr('Plaka, araç veya sürücü'),
                  prefixIcon: Icon(Icons.search, size: 20),
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.only(right: gutter),
            child: Section(
              title: tr('Araçlar'),
              children: <Widget>[
                for (final VehicleFleetMetric m in rows)
                  _FleetVehicleRow(
                    metric: m,
                    share: m.grandTotalCost / most,
                    onInspect: () => ref
                        .read(fleetControllerProvider.notifier)
                        .selectVehicle(m.vehicle.id),
                    onAddFuel: () => widget.onAddFuelForVehicle(m.vehicle),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FleetVehicleRow extends StatelessWidget {
  const _FleetVehicleRow({
    required this.metric,
    required this.share,
    required this.onInspect,
    required this.onAddFuel,
  });

  final VehicleFleetMetric metric;

  /// En çok harcayan araca göre pay (0-1).
  final double share;
  final VoidCallback onInspect;
  final VoidCallback onAddFuel;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final Vehicle v = metric.vehicle;
    final String sub = <String>[
      v.name,
      TrFormatters.km(metric.latestOdometerKm),
      if (metric.averageConsumptionPer100Km != null)
        TrFormatters.per100(
          metric.averageConsumptionPer100Km!,
          unit: v.fuelType.unitSymbol,
        ),
      if ((metric.lastDriverName ?? '').isNotEmpty) metric.lastDriverName!,
    ].join(', ');

    return Row(
      children: <Widget>[
        Expanded(
          child: InkWell(
            onTap: onInspect,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(kPageInset, 14, 4, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      PlateBadge(v.plate),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          TrFormatters.currency(metric.grandTotalCost),
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: t.ink,
                            fontFeatures: AppTheme.tabularNums,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 6),
                    child: Meter(share, color: t.chartFuel),
                  ),
                  Text(
                    sub,
                    style: TextStyle(
                      fontSize: 13,
                      color: t.subInk,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                  if (metric.hasOverdueAlert)
                    Text(
                      tr('Bakım gecikti'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: t.danger,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: IconButton(
            tooltip: '${tr('Yakıt ekle')}, ${TrFormatters.plate(v.plate)}',
            onPressed: onAddFuel,
            icon: Icon(
              Icons.local_gas_station_outlined,
              size: 22,
              color: t.accent,
            ),
          ),
        ),
      ],
    );
  }
}

class _HistoryTab extends ConsumerStatefulWidget {
  const _HistoryTab({
    required this.fleet,
    required this.onAddFuelTap,
    required this.onEditFuelTap,
  });

  final FleetState fleet;
  final VoidCallback onAddFuelTap;
  final void Function(FuelEntry entry) onEditFuelTap;

  @override
  ConsumerState<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends ConsumerState<_HistoryTab> {
  String _searchQuery = '';

  Future<void> _delete(FuelEntry e) async {
    final bool confirm = await confirmDestructive(
      context,
      title: tr('Kaydı sil'),
      message: tr('{0}, {1}. Geri alınamaz.', <Object?>[
        TrFormatters.shortDate(e.recordedAt),
        TrFormatters.currency(e.totalCost),
      ]),
    );
    if (!confirm || !mounted) return;
    await runGuarded(
      context,
      () => ref.read(fleetControllerProvider.notifier).removeFuelEntry(e.id),
      successMessage: tr('Kayıt silindi.'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final FleetState fleet = widget.fleet;
    final KontakTokens t = KontakTokens.of(context);

    if (fleet.isLoading && fleet.entries.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (fleet.entries.isEmpty) {
      return KontakEmptyState(
        icon: Icons.local_gas_station_outlined,
        title: tr('Kayıt yok'),
        actionLabel: tr('Yakıt ekle'),
        onAction: widget.onAddFuelTap,
      );
    }

    final String q = TrFormatters.searchKey(_searchQuery);
    // "48.516", "48,516" ve "48516" aynı kaydı bulsun
    final String km = q.replaceAll(RegExp('[.,]'), '');
    bool hit(String? s) => s != null && TrFormatters.searchKey(s).contains(q);
    final List<AnalyzedFuelEntry> list = fleet.historyNewestFirst
        .where((AnalyzedFuelEntry a) {
          if (q.isEmpty) return true;
          final FuelEntry e = a.entry;
          return hit(e.stationName) ||
              hit(e.notes) ||
              hit(e.driverName) ||
              (km.isNotEmpty && e.odometerKm.toString().contains(km));
        })
        .toList(growable: false);

    // Aya göre grupla (liste zaten yeniden eskiye sıralı)
    final List<List<AnalyzedFuelEntry>> months = <List<AnalyzedFuelEntry>>[];
    for (final AnalyzedFuelEntry a in list) {
      final DateTime d = a.entry.recordedAt;
      final DateTime? prev = months.isEmpty
          ? null
          : months.last.first.entry.recordedAt;
      if (prev == null || prev.year != d.year || prev.month != d.month) {
        months.add(<AnalyzedFuelEntry>[a]);
      } else {
        months.last.add(a);
      }
    }
    final String unit = fleet.selectedVehicle?.fuelType.unitSymbol ?? 'L';
    final double gutter = tabListPadding(context).right;

    return Column(
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(kPageInset, 6, kPageInset + gutter, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  onChanged: (String v) => setState(() => _searchQuery = v),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: tr('Ara'),
                    prefixIcon: Icon(Icons.search, size: 20),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                onPressed: widget.onAddFuelTap,
                child: Text(tr('Yakıt ekle')),
              ),
            ],
          ),
        ),
        if (fleet.drivers.isNotEmpty)
          SizedBox(
            width: double.infinity,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: kPageInset),
              child: KontakModeChips<String?>(
                selected: fleet.filterDriverId,
                onChanged: (String? id) => ref
                    .read(fleetControllerProvider.notifier)
                    .setDriverFilter(id),
                options: <KontakTabOption<String?>>[
                  KontakTabOption<String?>(
                    value: null,
                    label: tr('Tüm sürücüler'),
                  ),
                  for (final Driver d in fleet.drivers)
                    KontakTabOption<String?>(value: d.id, label: d.fullName),
                ],
              ),
            ),
          ),
        Expanded(
          child: list.isEmpty
              ? KontakEmptyState(
                  icon: Icons.search_off,
                  title: tr('Eşleşen kayıt yok'),
                )
              : ListView.builder(
                  padding: tabListPadding(context),
                  itemCount: months.length + 1,
                  itemBuilder: (BuildContext context, int i) {
                    if (i == 0) return _HistorySummary(list, unit: unit);
                    final List<AnalyzedFuelEntry> m = months[i - 1];
                    final double total = m.fold<double>(
                      0,
                      (double sum, AnalyzedFuelEntry a) =>
                          sum + a.entry.totalCost,
                    );
                    return Section(
                      title: TrFormatters.monthYear(m.first.entry.recordedAt),
                      trailing: Text(
                        TrFormatters.currency(total),
                        style: TextStyle(
                          fontSize: 14,
                          color: t.subInk,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                      children: <Widget>[
                        for (final AnalyzedFuelEntry a in m)
                          FuelEntryRow(
                            key: ValueKey<String>(a.entry.id),
                            analyzed: a,
                            unit: unit,
                            onEdit: () => widget.onEditFuelTap(a.entry),
                            onDelete: () => _delete(a.entry),
                          ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }
}
