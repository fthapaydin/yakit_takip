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
import '../../providers/auth_provider.dart';
import '../../providers/fleet_provider.dart';
import '../../providers/release_provider.dart';
import '../../widgets/fuel_entry_row.dart';
import '../../widgets/guarded_actions.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/secure_clipboard.dart';
import '../analytics/analytics_and_tools_screen.dart';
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

  Future<void> _openAddOrEditFuel(
    Vehicle? vehicle, {
    FuelEntry? existingEntry,
    bool preserveFleetMode = false,
  }) async {
    if (vehicle == null) {
      final Vehicle? created = await showAddVehicleSheet(context);
      if (created == null || !mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<bool>(
          builder: (_) => AddFuelEntryScreen(vehicle: created),
        ),
      );
      return;
    }

    final FleetController notifier = ref.read(fleetControllerProvider.notifier);
    final FleetState current = ref.read(fleetControllerProvider);
    final bool restoreFleet = preserveFleetMode && current.isFleetOverviewMode;

    if (current.selectedVehicle?.id != vehicle.id) {
      await notifier.selectVehicle(vehicle.id);
    }
    if (!mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) =>
            AddFuelEntryScreen(vehicle: vehicle, existingEntry: existingEntry),
      ),
    );

    if (mounted && restoreFleet) {
      notifier.setFleetOverviewMode(true);
    }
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
    final KontakTokens t = KontakTokens.of(context);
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

    return Scaffold(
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
                  onSeeAllTap: () => setState(() => _tabIndex = 1),
                  onOpenRemindersTap: () => setState(() => _tabIndex = 2),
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
      bottomNavigationBar: _BottomBar(
        index: _tabIndex,
        onChanged: (int i) => setState(() => _tabIndex = i),
      ),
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

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  static List<(IconData, String)> get _items => <(IconData, String)>[
    (Icons.speed, tr('Özet')),
    (Icons.receipt_long, tr('Geçmiş')),
    (Icons.build_outlined, tr('Bakım')),
    (Icons.bar_chart, tr('Rapor')),
    (Icons.garage_outlined, tr('Garaj')),
  ];

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return Material(
      color: t.card,
      child: SafeArea(
        top: false,
        child: Row(
          children: <Widget>[
            for (int i = 0; i < _items.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == index,
                  child: InkWell(
                    onTap: () => onChanged(i),
                    child: Container(
                      height: 60,
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            width: 3,
                            color: i == index ? AppColors.signal : t.border,
                          ),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Icon(
                            _items[i].$1,
                            size: 22,
                            color: i == index ? t.ink : t.hintInk,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _items[i].$2,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: i == index
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: i == index ? t.ink : t.subInk,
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

class _DashboardTab extends ConsumerWidget {
  const _DashboardTab({
    required this.fleet,
    required this.onAddFuelTap,
    required this.onAddFuelForVehicleTap,
    required this.onEditFuelTap,
    required this.onSeeAllTap,
    required this.onOpenRemindersTap,
  });

  final FleetState fleet;
  final VoidCallback onAddFuelTap;
  final void Function(Vehicle vehicle) onAddFuelForVehicleTap;
  final void Function(FuelEntry entry) onEditFuelTap;
  final VoidCallback onSeeAllTap;
  final VoidCallback onOpenRemindersTap;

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
      return KontakEmptyState(
        title: tr('Aracınızı ekleyin'),
        subtitle: tr('Plaka ve güncel kilometre yeterli.'),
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
    final List<ServiceReminder> reminders = fleet.activeReminders;
    final List<AnalyzedFuelEntry> recent = fleet.analyzedNewestFirst
        .take(4)
        .toList(growable: false);

    return RefreshIndicator(
      onRefresh: () => ref.read(fleetControllerProvider.notifier).refreshAll(),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: <Widget>[
          HeroPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                OdometerDrums(km: fleet.currentVehicleKm),
                if (latest != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Text(
                    <String>[
                      TrFormatters.shortDate(latest.entry.recordedAt),
                      if (!latest.isBaseline && latest.distanceDeltaKm != null)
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
                FilledButton(
                  onPressed: onAddFuelTap,
                  child: Text(tr('Yakıt ekle')),
                ),
              ],
            ),
          ),
          if (s.anomalyCount > 0)
            NoticeBar(
              tr('{0} kayıtta uyarı var', <Object?>[s.anomalyCount]),
              fullBleed: true,
              onTap: onSeeAllTap,
            ),
          if (reminders.isNotEmpty)
            _NextReminderBar(
              reminder: reminders.first,
              currentKm: fleet.currentVehicleKm,
              onTap: onOpenRemindersTap,
            ),
          if (s.totalEntries > 0 || s.totalExpensesCost > 0)
            Section(
              title: tr('Toplamlar'),
              children: <Widget>[
                if (s.averageConsumptionPer100Km != null)
                  LedgerRow(
                    label: tr('Ortalama tüketim'),
                    value: TrFormatters.per100(
                      s.averageConsumptionPer100Km!,
                      unit: unit,
                    ),
                  ),
                if (s.totalOwnershipCostPerKm != null)
                  LedgerRow(
                    label: tr('Km maliyeti'),
                    value: TrFormatters.costPerKm(s.totalOwnershipCostPerKm!),
                  ),
                if (s.totalTrackedDistanceKm > 0)
                  LedgerRow(
                    label: tr('Yol'),
                    value: TrFormatters.km(s.totalTrackedDistanceKm),
                  ),
                if (s.totalEntries > 0)
                  LedgerRow(
                    label: tr('Yakıt'),
                    note: TrFormatters.liters(s.totalLiters, unit: unit),
                    value: TrFormatters.currency(s.totalCost),
                  ),
                if (s.totalExpensesCost > 0)
                  LedgerRow(
                    label: tr('Bakım ve gider'),
                    value: TrFormatters.currency(s.totalExpensesCost),
                  ),
              ],
            ),
          if (recent.isNotEmpty)
            Section(
              title: tr('Son dolumlar'),
              action: fleet.analyzedEntries.length > recent.length
                  ? (tr('Tümü'), onSeeAllTap)
                  : null,
              children: <Widget>[
                for (final AnalyzedFuelEntry a in recent)
                  FuelEntryRow(
                    key: ValueKey<String>(a.entry.id),
                    analyzed: a,
                    unit: unit,
                    onEdit: () => onEditFuelTap(a.entry),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _NextReminderBar extends StatelessWidget {
  const _NextReminderBar({
    required this.reminder,
    required this.currentKm,
    required this.onTap,
  });

  final ServiceReminder reminder;
  final int currentKm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final ReminderStatus st = reminder.evaluate(currentOdometerKm: currentKm);
    if (st.isOverdue || st.isDueSoon) {
      return NoticeBar(
        '${reminder.displayTitle}: ${st.summaryLabel}',
        level: st.isOverdue ? NoticeLevel.danger : NoticeLevel.warning,
        fullBleed: true,
        onTap: onTap,
      );
    }
    // Yakın bir iş yoksa renkli şerit yerine sıradan satır
    return Material(
      color: t.card,
      child: LedgerRow(
        label: reminder.displayTitle,
        note: st.summaryLabel.replaceAll(' • ', ', '),
        onTap: onTap,
      ),
    );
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
              ],
            ),
          ),
          if (o.vehiclesWithAlertsCount > 0)
            NoticeBar(
              tr('{0} araçta gecikmiş bakım var', <Object?>[
                o.vehiclesWithAlertsCount,
              ]),
              fullBleed: true,
            ),
          if (searchable)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: TextField(
                onChanged: (String v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: tr('Plaka, araç veya sürücü'),
                  prefixIcon: Icon(Icons.search, size: 20),
                ),
              ),
            ),
          Section(
            title: tr('Araçlar'),
            children: <Widget>[
              for (final VehicleFleetMetric m in rows)
                _FleetVehicleRow(
                  metric: m,
                  onInspect: () => ref
                      .read(fleetControllerProvider.notifier)
                      .selectVehicle(m.vehicle.id),
                  onAddFuel: () => widget.onAddFuelForVehicle(m.vehicle),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FleetVehicleRow extends StatelessWidget {
  const _FleetVehicleRow({
    required this.metric,
    required this.onInspect,
    required this.onAddFuel,
  });

  final VehicleFleetMetric metric;
  final VoidCallback onInspect;
  final VoidCallback onAddFuel;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final Vehicle v = metric.vehicle;
    final String sub = <String>[
      TrFormatters.km(metric.latestOdometerKm),
      if (metric.averageConsumptionPer100Km != null)
        TrFormatters.per100(
          metric.averageConsumptionPer100Km!,
          unit: v.fuelType.unitSymbol,
        ),
      if ((metric.lastDriverName ?? '').isNotEmpty) metric.lastDriverName!,
    ].join(', ');

    return InkWell(
      onTap: onInspect,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kPageInset, 14, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                PlateBadge(v.plate),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    v.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: t.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(
                    TrFormatters.currency(metric.grandTotalCost),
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
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: t.subInk,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                ),
                if (metric.hasOverdueAlert)
                  Text(
                    tr('Bakım gecikti'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: t.danger,
                    ),
                  ),
                TextButton(onPressed: onAddFuel, child: Text(tr('Yakıt ekle'))),
              ],
            ),
          ],
        ),
      ),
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
        title: tr('Kayıt yok'),
        actionLabel: tr('Yakıt ekle'),
        onAction: widget.onAddFuelTap,
      );
    }

    final String q = TrFormatters.searchKey(_searchQuery);
    bool hit(String? s) => s != null && TrFormatters.searchKey(s).contains(q);
    final List<AnalyzedFuelEntry> list = fleet.historyNewestFirst
        .where((AnalyzedFuelEntry a) {
          if (q.isEmpty) return true;
          final FuelEntry e = a.entry;
          // "48.516" ve "48516" aynı kaydı bulsun
          return hit(e.stationName) ||
              hit(e.notes) ||
              hit(e.driverName) ||
              e.odometerKm.toString().contains(q.replaceAll('.', ''));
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

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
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
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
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
              ? KontakEmptyState(title: tr('Eşleşen kayıt yok'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 28),
                  itemCount: months.length,
                  itemBuilder: (BuildContext context, int i) {
                    final List<AnalyzedFuelEntry> m = months[i];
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
