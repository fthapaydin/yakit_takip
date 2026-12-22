import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/expense_and_reminder.dart';
import '../../../domain/entities/fleet_overview.dart';
import '../../../domain/entities/fuel_entry.dart';
import '../../../domain/entities/vehicle.dart';
import '../../providers/auth_provider.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/fuel_entry_card.dart';
import '../../widgets/guarded_actions.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/secure_clipboard.dart';
import '../analytics/analytics_and_tools_screen.dart';
import '../expenses/expenses_and_reminders_screen.dart';
import '../fuel/add_fuel_entry_screen.dart';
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

  @override
  Widget build(BuildContext context) {
    final FleetState fleet = ref.watch(fleetControllerProvider);
    final AuthState auth = ref.watch(authControllerProvider);
    final ThemeMode themeMode = ref.watch(themeModeProvider);
    final Vehicle? activeVehicle = fleet.selectedVehicle;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: <Widget>[
            const KontakBrandMark(size: 28),
            const SizedBox(width: 10),
            Text(switch (_tabIndex) {
              0 => 'Kontak',
              1 => 'Geçmiş',
              2 => 'Bakım & Gider',
              3 => 'Rapor & Araçlar',
              _ => 'Garajım',
            }),
          ],
        ),
        actions: <Widget>[
          if (_tabIndex != 4 && fleet.vehicles.length > 1)
            PopupMenuButton<String>(
              tooltip: 'Araç / Filo Seç',
              onSelected: (String id) {
                if (id == '__ALL_FLEET__') {
                  setState(() => _tabIndex = 0);
                  ref
                      .read(fleetControllerProvider.notifier)
                      .setFleetOverviewMode(true);
                } else {
                  ref.read(fleetControllerProvider.notifier).selectVehicle(id);
                }
              },
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: '__ALL_FLEET__',
                  child: Row(
                    children: <Widget>[
                      const Icon(Icons.hub_outlined, size: 17),
                      const SizedBox(width: 8),
                      Text('Tüm Filo (${fleet.vehicles.length} Araç)'),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                ...fleet.vehicles.map(
                  (Vehicle v) => PopupMenuItem<String>(
                    value: v.id,
                    child: Text('${v.name} (${v.plate})'),
                  ),
                ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: <Widget>[
                    Text(
                      fleet.isFleetOverviewMode && _tabIndex == 0
                          ? 'Tüm Filo (${fleet.vehicles.length})'
                          : (activeVehicle?.plate ?? ''),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
            ),
          IconButton(
            tooltip: 'Tema Değiştir',
            onPressed: () =>
                ref.read(themeModeProvider.notifier).toggleLightDark(),
            icon: Icon(
              themeMode == ThemeMode.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              size: 20,
            ),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (auth.pendingRecoveryKey != null)
            _RecoveryKeyNoticeBanner(recoveryKey: auth.pendingRecoveryKey!),
          Expanded(
            child: IndexedStack(
              index: _tabIndex,
              children: <Widget>[
                _DashboardTab(
                  fleet: fleet,
                  onAddFuelTap: () => _openAddOrEditFuel(activeVehicle),
                  onAddFuelForVehicleTap: (Vehicle v) =>
                      _openAddOrEditFuel(v, preserveFleetMode: true),
                  onEditFuelTap: (FuelEntry e) =>
                      _openAddOrEditFuel(activeVehicle, existingEntry: e),
                  onSeeAllTap: () => setState(() => _tabIndex = 1),
                  onOpenRemindersTap: () => setState(() => _tabIndex = 2),
                ),
                _HistoryTab(
                  fleet: fleet,
                  onAddFuelTap: () => _openAddOrEditFuel(activeVehicle),
                  onEditFuelTap: (FuelEntry e) =>
                      _openAddOrEditFuel(activeVehicle, existingEntry: e),
                ),
                const ExpensesAndRemindersView(),
                const AnalyticsAndToolsView(),
                const FleetManagementView(),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton:
          ((_tabIndex == 0 && !fleet.isFleetOverviewMode) || _tabIndex == 1)
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.fuelAmber,
              foregroundColor: Colors.white,
              elevation: 1,
              onPressed: () => _openAddOrEditFuel(activeVehicle),
              icon: const Icon(Icons.local_gas_station_rounded, size: 19),
              label: const Text(
                'Yakıt Ekle',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (int idx) => setState(() => _tabIndex = idx),
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.speed_outlined),
            selectedIcon: Icon(Icons.speed_rounded),
            label: 'Özet',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'Geçmiş',
          ),
          NavigationDestination(
            icon: Icon(Icons.handyman_outlined),
            selectedIcon: Icon(Icons.handyman_rounded),
            label: 'Bakım',
          ),
          NavigationDestination(
            icon: Icon(Icons.equalizer_rounded),
            selectedIcon: Icon(Icons.equalizer_rounded),
            label: 'Rapor',
          ),
          NavigationDestination(
            icon: Icon(Icons.directions_car_outlined),
            selectedIcon: Icon(Icons.directions_car_rounded),
            label: 'Garaj',
          ),
        ],
      ),
    );
  }
}

class _RecoveryKeyNoticeBanner extends ConsumerWidget {
  const _RecoveryKeyNoticeBanner({required this.recoveryKey});

  final String recoveryKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final KontakTokens t = KontakTokens.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(18, 6, 18, 4),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: t.accentBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.key_outlined, size: 17, color: t.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Şifre Kurtarma Anahtarınız',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: t.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: t.card,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: t.border),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: <Widget>[
                Text(
                  recoveryKey,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                    color: t.ink,
                    fontFeatures: AppTheme.tabularNums,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    TextButton(
                      onPressed: () {
                        copySensitiveToClipboard(recoveryKey);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Kurtarma anahtarı kopyalandı. Pano 60 sn sonra temizlenecek.',
                            ),
                          ),
                        );
                      },
                      child: const Text('Kopyala'),
                    ),
                    TextButton(
                      onPressed: () => ref
                          .read(authControllerProvider.notifier)
                          .dismissRecoveryKeyBanner(),
                      child: const Text('Tamam'),
                    ),
                  ],
                ),
              ],
            ),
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
        icon: Icons.cloud_off_outlined,
        title: 'Veriler Yüklenemedi',
        subtitle: fleet.errorMessage!,
        actionLabel: 'Tekrar Dene',
        onAction: () => ref.read(fleetControllerProvider.notifier).refreshAll(),
      );
    }

    final Vehicle? vehicle = fleet.selectedVehicle;
    if (vehicle == null) {
      return KontakEmptyState(
        icon: Icons.directions_car_outlined,
        title: 'İlk Aracınızı Ekleyin',
        subtitle: 'Plaka ve mevcut kilometreyi girerek başlayın.',
        actionLabel: 'Araç Ekle',
        onAction: () => showAddVehicleSheet(context),
      );
    }

    if (fleet.vehicles.length > 1 && fleet.isFleetOverviewMode) {
      return Column(
        children: <Widget>[
          _FleetQuickSwitcherBar(fleet: fleet),
          Expanded(
            child: _FleetOverviewView(
              fleet: fleet,
              onAddFuelForVehicle: onAddFuelForVehicleTap,
            ),
          ),
        ],
      );
    }

    final KontakTokens t = KontakTokens.of(context);
    final VehicleFuelSummary summary = fleet.summary;
    final AnalyzedFuelEntry? latest = summary.latestAnalyzed;
    final int displayedKm = fleet.currentVehicleKm;

    return Column(
      children: <Widget>[
        if (fleet.vehicles.length > 1) _FleetQuickSwitcherBar(fleet: fleet),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () =>
                ref.read(fleetControllerProvider.notifier).refreshAll(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 92),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4.5,
                      ),
                      decoration: BoxDecoration(
                        color: t.card,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: t.border),
                      ),
                      child: Text(
                        vehicle.plate,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: t.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${vehicle.name} • ${vehicle.fuelType.label}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: t.ink,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (fleet.vehicles.length == 1)
                      InkWell(
                        borderRadius: BorderRadius.circular(7),
                        onTap: () => showAddVehicleSheet(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4.5,
                          ),
                          decoration: BoxDecoration(
                            color: t.accentBg,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(Icons.add, size: 14, color: t.accent),
                              const SizedBox(width: 3),
                              Text(
                                'Araç / Filo',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: t.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),

                // KADRAN GÖSTERGESİ
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.slateDark,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          const Text(
                            'GÜNCEL KADRAN',
                            style: TextStyle(
                              color: Colors.white60,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0,
                            ),
                          ),
                          if (latest != null)
                            Text(
                              TrFormatters.shortDate(latest.entry.recordedAt),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          TrFormatters.km(displayedKm),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            fontFeatures: AppTheme.tabularNums,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (latest == null)
                        const Text(
                          'İlk yakıt veya kadran kaydını ekleyin.',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        )
                      else if (latest.isBaseline)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Başlangıç: ${TrFormatters.liters(latest.entry.liters)} • ${TrFormatters.currency(latest.entry.totalCost)}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              fontFeatures: AppTheme.tabularNums,
                            ),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.slateMid,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: _DarkStatItem(
                                  label: 'SON MESAFE',
                                  value: TrFormatters.km(
                                    latest.distanceDeltaKm ?? 0,
                                    showPlusSign: true,
                                  ),
                                  accent: const Color(0xFFF59E56),
                                ),
                              ),
                              Expanded(
                                child: _DarkStatItem(
                                  label: 'TÜKETİM',
                                  value: latest.consumptionPer100Km != null
                                      ? '${TrFormatters.decimal(latest.consumptionPer100Km!)} ${vehicle.fuelType.unitSymbol}/100'
                                      : '—',
                                ),
                              ),
                              Expanded(
                                child: _DarkStatItem(
                                  label: 'MALİYET',
                                  value: latest.costPerKm != null
                                      ? TrFormatters.costPerKm(
                                          latest.costPerKm!,
                                        )
                                      : '—',
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),

                if (summary.anomalyCount > 0) ...<Widget>[
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: onSeeAllTap,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: t.dangerBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            Icons.gpp_maybe_outlined,
                            size: 18,
                            color: t.danger,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              '${summary.anomalyCount} kayıtta tüketim/görsel uyarısı var',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: t.danger,
                              ),
                            ),
                          ),
                          Icon(Icons.chevron_right, size: 18, color: t.danger),
                        ],
                      ),
                    ),
                  ),
                ],

                if (fleet.activeReminders.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  _DashboardRemindersStrip(
                    reminders: fleet.activeReminders,
                    currentKm: displayedKm,
                    onTap: onOpenRemindersTap,
                  ),
                ],

                const SizedBox(height: 12),

                Row(
                  children: <Widget>[
                    Expanded(
                      child: _SummaryStatCard(
                        label: 'Toplam Mesafe',
                        value: TrFormatters.km(summary.totalTrackedDistanceKm),
                        sub: '${summary.totalEntries} kayıt',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SummaryStatCard(
                        label: 'Ort. Tüketim',
                        value: summary.averageConsumptionPer100Km != null
                            ? '${TrFormatters.decimal(summary.averageConsumptionPer100Km!)} ${vehicle.fuelType.unitSymbol}/100'
                            : '—',
                        sub: summary.totalOwnershipCostPerKm != null
                            ? 'Toplam: ${TrFormatters.costPerKm(summary.totalOwnershipCostPerKm!)}'
                            : '2. kayıtta hesaplanır',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _SummaryStatCard(
                        label: 'Yakıt Toplamı',
                        value: TrFormatters.currency(summary.totalCost),
                        sub:
                            '${TrFormatters.decimal(summary.totalLiters)} ${vehicle.fuelType.unitSymbol}',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SummaryStatCard(
                        label: 'Genel Gider',
                        value: TrFormatters.currency(summary.grandTotalCost),
                        sub: summary.totalExpensesCost > 0
                            ? 'Bakım: ${TrFormatters.currency(summary.totalExpensesCost)}'
                            : 'Ek gider yok',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      'Son Kayıtlar',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: t.ink,
                      ),
                    ),
                    if (fleet.analyzedNewestFirst.length > 3)
                      TextButton(
                        onPressed: onSeeAllTap,
                        child: const Text('Tümü'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (fleet.analyzedNewestFirst.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: OutlinedButton.icon(
                        onPressed: onAddFuelTap,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('İlk Yakıt Kaydını Ekle'),
                      ),
                    ),
                  )
                else
                  ...fleet.analyzedNewestFirst
                      .take(4)
                      .map(
                        (AnalyzedFuelEntry item) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: FuelEntryCard(
                            analyzed: item,
                            onEdit: () => onEditFuelTap(item.entry),
                          ),
                        ),
                      ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FleetQuickSwitcherBar extends ConsumerWidget {
  const _FleetQuickSwitcherBar({required this.fleet});

  final FleetState fleet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final KontakTokens t = KontakTokens.of(context);
    final FleetController notifier = ref.read(fleetControllerProvider.notifier);

    return Container(
      height: 44,
      margin: const EdgeInsets.only(top: 4, bottom: 2),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        children: <Widget>[
          _SwitcherPill(
            selected: fleet.isFleetOverviewMode,
            icon: Icons.hub_outlined,
            label: 'Tüm Filo (${fleet.vehicles.length})',
            onTap: () => notifier.setFleetOverviewMode(true),
          ),
          const SizedBox(width: 8),
          ...fleet.vehicles.map(
            (Vehicle v) => Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _SwitcherPill(
                selected:
                    !fleet.isFleetOverviewMode &&
                    fleet.selectedVehicle?.id == v.id,
                icon: Icons.directions_car_outlined,
                label: v.plate,
                onTap: () => notifier.selectVehicle(v.id),
              ),
            ),
          ),
          ActionChip(
            backgroundColor: t.card,
            side: BorderSide(color: t.border),
            avatar: Icon(Icons.add, size: 15, color: t.accent),
            label: Text(
              'Araç Ekle',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: t.ink,
              ),
            ),
            onPressed: () => showAddVehicleSheet(context),
          ),
        ],
      ),
    );
  }
}

class _SwitcherPill extends StatelessWidget {
  const _SwitcherPill({
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.fuelAmber : t.card,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: selected ? AppColors.fuelAmber : t.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 15, color: selected ? Colors.white : t.subInk),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : t.ink,
              ),
            ),
          ],
        ),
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
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final FleetOverviewSummary overview = widget.fleet.fleetOverview;
    final String q = _query.trim().toLowerCase();

    final List<VehicleFleetMetric> filtered = overview.vehicleMetrics
        .where((VehicleFleetMetric m) {
          if (q.isEmpty) return true;
          return m.vehicle.plate.toLowerCase().contains(q) ||
              m.vehicle.name.toLowerCase().contains(q) ||
              (m.lastDriverName ?? '').toLowerCase().contains(q);
        })
        .toList(growable: false);

    return RefreshIndicator(
      onRefresh: () => ref.read(fleetControllerProvider.notifier).refreshAll(),
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
        itemCount: filtered.length + 2,
        itemBuilder: (BuildContext context, int index) {
          if (index == 0) {
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.slateDark,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        'FİLO TOPLAMI • ${overview.vehicleCount} ARAÇ',
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                        ),
                      ),
                      if (overview.vehiclesWithAlertsCount > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: t.danger,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${overview.vehiclesWithAlertsCount} Uyarı',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      TrFormatters.currency(overview.grandTotalFleetCost),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        fontFeatures: AppTheme.tabularNums,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.slateMid,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: _DarkStatItem(
                            label: 'FİLO MESAFE',
                            value: TrFormatters.km(
                              overview.totalFleetDistanceKm,
                            ),
                            accent: const Color(0xFFF59E56),
                          ),
                        ),
                        Expanded(
                          child: _DarkStatItem(
                            label: 'TOPLAM YAKIT',
                            value:
                                '${TrFormatters.decimal(overview.totalFleetLiters)} L',
                          ),
                        ),
                        Expanded(
                          child: _DarkStatItem(
                            label: 'DOLUM',
                            value: '${overview.totalEntries} kayıt',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          if (index == 1) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                onChanged: (String v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: 'Plaka, araç veya sürücü filtrele',
                  prefixIcon: Icon(Icons.search, size: 19),
                  isDense: true,
                ),
              ),
            );
          }

          final VehicleFleetMetric metric = filtered[index - 2];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _FleetVehicleCard(
              metric: metric,
              onInspect: () => ref
                  .read(fleetControllerProvider.notifier)
                  .selectVehicle(metric.vehicle.id),
              onAddFuel: () => widget.onAddFuelForVehicle(metric.vehicle),
            ),
          );
        },
      ),
    );
  }
}

class _FleetVehicleCard extends StatelessWidget {
  const _FleetVehicleCard({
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
    final String unit = v.fuelType.unitSymbol;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onInspect,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.slateDark,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      v.plate,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          v.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: t.ink,
                          ),
                        ),
                        Text(
                          <String>[
                            v.fuelType.label,
                            if (metric.lastDriverName != null &&
                                metric.lastDriverName!.isNotEmpty)
                              metric.lastDriverName!,
                          ].join(' • '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: t.subInk),
                        ),
                      ],
                    ),
                  ),
                  if (metric.hasOverdueAlert)
                    Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: t.dangerBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Bakım',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: t.danger,
                        ),
                      ),
                    ),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor: t.accentBg,
                      foregroundColor: t.accent,
                      minimumSize: const Size(84, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onAddFuel,
                    icon: const Icon(Icons.local_gas_station_rounded, size: 15),
                    label: const Text(
                      'Yakıt',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: t.muted,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: _FleetMetricCell(
                        label: 'Son Kadran',
                        value: TrFormatters.km(metric.latestOdometerKm),
                        sub: metric.lastDistanceDeltaKm != null
                            ? 'Son: ${TrFormatters.km(metric.lastDistanceDeltaKm!, showPlusSign: true)}'
                            : '${metric.entryCount} kayıt',
                      ),
                    ),
                    Expanded(
                      child: _FleetMetricCell(
                        label: 'Tüketim',
                        value: metric.averageConsumptionPer100Km != null
                            ? '${TrFormatters.decimal(metric.averageConsumptionPer100Km!)} $unit/100'
                            : '—',
                        sub: metric.totalDistanceKm > 0
                            ? 'Top: ${TrFormatters.km(metric.totalDistanceKm)}'
                            : 'Referans',
                      ),
                    ),
                    Expanded(
                      child: _FleetMetricCell(
                        label: 'Toplam Tutar',
                        value: TrFormatters.currency(metric.grandTotalCost),
                        sub:
                            '${TrFormatters.decimal(metric.totalLiters)} $unit',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FleetMetricCell extends StatelessWidget {
  const _FleetMetricCell({
    required this.label,
    required this.value,
    required this.sub,
  });

  final String label;
  final String value;
  final String sub;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: t.subInk,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: t.ink,
                fontFeatures: AppTheme.tabularNums,
              ),
            ),
          ),
          const SizedBox(height: 1),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              sub,
              style: TextStyle(
                fontSize: 10.5,
                color: t.hintInk,
                fontFeatures: AppTheme.tabularNums,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardRemindersStrip extends StatelessWidget {
  const _DashboardRemindersStrip({
    required this.reminders,
    required this.currentKm,
    required this.onTap,
  });

  final List<ServiceReminder> reminders;
  final int currentKm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final ServiceReminder top = reminders.first;
    final ReminderStatus st = top.evaluate(currentOdometerKm: currentKm);
    final Color bg = st.isOverdue
        ? t.dangerBg
        : st.isDueSoon
        ? t.accentBg
        : t.positiveBg;
    final Color fg = st.isOverdue
        ? t.danger
        : st.isDueSoon
        ? t.accent
        : t.positive;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              st.isOverdue
                  ? Icons.warning_amber_rounded
                  : Icons.notifications_active_outlined,
              size: 18,
              color: fg,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                '${top.title} • ${st.summaryLabel}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: fg,
                  fontFeatures: AppTheme.tabularNums,
                ),
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: fg),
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

  @override
  Widget build(BuildContext context) {
    final String q = _searchQuery.trim().toLowerCase();
    final List<AnalyzedFuelEntry> list = widget.fleet.historyNewestFirst
        .where((AnalyzedFuelEntry item) {
          if (q.isEmpty) return true;
          final FuelEntry e = item.entry;
          return (e.stationName ?? '').toLowerCase().contains(q) ||
              (e.notes ?? '').toLowerCase().contains(q) ||
              (e.driverName ?? '').toLowerCase().contains(q) ||
              e.odometerKm.toString().contains(q);
        })
        .toList(growable: false);

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
          child: TextField(
            onChanged: (String v) => setState(() => _searchQuery = v),
            decoration: const InputDecoration(
              hintText: 'İstasyon, sürücü veya KM ara',
              prefixIcon: Icon(Icons.search, size: 19),
              isDense: true,
            ),
          ),
        ),
        if (widget.fleet.drivers.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 6),
            child: Row(
              children: <Widget>[
                FilterChip(
                  label: const Text('Tümü'),
                  selected: widget.fleet.filterDriverId == null,
                  onSelected: (_) => ref
                      .read(fleetControllerProvider.notifier)
                      .setDriverFilter(null),
                ),
                const SizedBox(width: 8),
                ...widget.fleet.drivers.map(
                  (Driver d) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(d.fullName),
                      selected: widget.fleet.filterDriverId == d.id,
                      onSelected: (_) => ref
                          .read(fleetControllerProvider.notifier)
                          .setDriverFilter(
                            widget.fleet.filterDriverId == d.id ? null : d.id,
                          ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: list.isEmpty
              ? KontakEmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'Kayıt Bulunamadı',
                  actionLabel: 'Yakıt Ekle',
                  onAction: widget.onAddFuelTap,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 92),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (BuildContext context, int index) {
                    final AnalyzedFuelEntry item = list[index];
                    return FuelEntryCard(
                      analyzed: item,
                      onEdit: () => widget.onEditFuelTap(item.entry),
                      onDelete: () async {
                        final bool confirm = await confirmDestructive(
                          context,
                          title: 'Kaydı Sil',
                          message:
                              '${TrFormatters.km(item.entry.odometerKm)} kaydı kalıcı olarak silinsin mi?',
                        );
                        if (!confirm || !context.mounted) return;
                        await runGuarded(
                          context,
                          () => ref
                              .read(fleetControllerProvider.notifier)
                              .removeFuelEntry(item.entry.id),
                          successMessage: 'Kayıt silindi.',
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _DarkStatItem extends StatelessWidget {
  const _DarkStatItem({required this.label, required this.value, this.accent});

  final String label;
  final String value;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: const TextStyle(
              color: Colors.white60,
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: accent ?? Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                fontFeatures: AppTheme.tabularNums,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryStatCard extends StatelessWidget {
  const _SummaryStatCard({
    required this.label,
    required this.value,
    required this.sub,
  });

  final String label;
  final String value;
  final String sub;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: t.subInk,
              ),
            ),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: t.ink,
                  fontFeatures: AppTheme.tabularNums,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: t.hintInk,
                fontFeatures: AppTheme.tabularNums,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
