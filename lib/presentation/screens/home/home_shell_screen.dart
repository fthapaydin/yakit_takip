import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/fuel_entry.dart';
import '../../../domain/entities/vehicle.dart';
import '../../providers/auth_provider.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/fuel_entry_card.dart';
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

  Future<void> _openAddFuel(Vehicle? vehicle) async {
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

    await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => AddFuelEntryScreen(vehicle: vehicle),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final FleetState fleet = ref.watch(fleetControllerProvider);
    final AuthState auth = ref.watch(authControllerProvider);
    final Vehicle? activeVehicle = fleet.selectedVehicle;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          switch (_tabIndex) {
            0 => 'Yakıt & Kadran Özeti',
            1 => 'Geçmiş ve Farklar',
            _ => 'Araçlar ve Hesap',
          },
        ),
        actions: <Widget>[
          if (_tabIndex != 2 && fleet.vehicles.length > 1)
            PopupMenuButton<String>(
              tooltip: 'Araç Değiştir',
              onSelected: (String id) =>
                  ref.read(fleetControllerProvider.notifier).selectVehicle(id),
              itemBuilder: (BuildContext context) => fleet.vehicles
                  .map(
                    (Vehicle v) => PopupMenuItem<String>(
                      value: v.id,
                      child: Text('${v.name} (${v.plate})'),
                    ),
                  )
                  .toList(growable: false),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: <Widget>[
                    Text(
                      activeVehicle?.plate ?? '',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.slateDark,
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down, color: AppColors.slateDark),
                  ],
                ),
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
                  onAddFuelTap: () => _openAddFuel(activeVehicle),
                  onSeeAllTap: () => setState(() => _tabIndex = 1),
                ),
                _HistoryTab(
                  fleet: fleet,
                  onAddFuelTap: () => _openAddFuel(activeVehicle),
                ),
                const FleetManagementView(),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: _tabIndex == 2
          ? null
          : FloatingActionButton.extended(
              backgroundColor: AppColors.fuelAmber,
              foregroundColor: Colors.white,
              elevation: 1,
              onPressed: () => _openAddFuel(activeVehicle),
              icon: const Icon(Icons.add_a_photo_outlined, size: 19),
              label: const Text(
                'Yakıt / Kadran Ekle',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.surfaceMuted,
        onDestinationSelected: (int idx) => setState(() => _tabIndex = idx),
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.speed_outlined),
            selectedIcon: Icon(Icons.speed),
            label: 'Özet',
          ),
          NavigationDestination(
            icon: Icon(Icons.compare_arrows_outlined),
            selectedIcon: Icon(Icons.compare_arrows),
            label: 'Geçmiş & Fark',
          ),
          NavigationDestination(
            icon: Icon(Icons.directions_car_outlined),
            selectedIcon: Icon(Icons.directions_car),
            label: 'Araç & Hesap',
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
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(18, 8, 18, 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.fuelAmberSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppColors.fuelAmber.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Row(
            children: <Widget>[
              Icon(Icons.key_outlined, size: 18, color: AppColors.fuelAmber),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Şifre Kurtarma Anahtarınız (Lütfen Saklayın)',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Şifrenizi unuttuğunuzda hesabınızı sıfırlamak için bu anahtara ihtiyacınız olacak:',
            style: TextStyle(fontSize: 12.5, color: AppColors.inkSecondary),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: <Widget>[
                Text(
                  recoveryKey,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: AppColors.slateDark,
                    fontFeatures: AppTheme.tabularNums,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: recoveryKey));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Kurtarma anahtarı panoya kopyalandı.'),
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy, size: 15),
                      label: const Text('Kopyala'),
                    ),
                    TextButton(
                      onPressed: () => ref
                          .read(authControllerProvider.notifier)
                          .dismissRecoveryKeyBanner(),
                      child: const Text('Not Ettim'),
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
    required this.onSeeAllTap,
  });

  final FleetState fleet;
  final VoidCallback onAddFuelTap;
  final VoidCallback onSeeAllTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (fleet.isLoading && fleet.vehicles.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final Vehicle? vehicle = fleet.selectedVehicle;
    if (vehicle == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.directions_car_outlined,
                      size: 32,
                      color: AppColors.slateDark,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'İlk Aracınızı Tanımlayın',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Aracınızı ekledikten sonra yakıt fişi ve kadran görüntülerini kaydedip her alım arasındaki kilometre ve tüketim farklarını görebilirsiniz.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AppColors.inkSecondary,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: () => showAddVehicleSheet(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Araç Ekle'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final VehicleFuelSummary summary = fleet.summary;
    final AnalyzedFuelEntry? latest = summary.latestAnalyzed;
    final int displayedKm = summary.latestOdometerKm ?? vehicle.initialKm;

    return RefreshIndicator(
      onRefresh: () => ref.read(fleetControllerProvider.notifier).refreshAll(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 92),
        children: <Widget>[
          // Araç başlık şeridi
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  vehicle.plate,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: AppColors.slateDark,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${vehicle.name} • ${vehicle.fuelType.label}',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // ANA KADRAN VE SON ALIM FARK GÖSTERGESİ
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
                        fontSize: 11,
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
                Text(
                  TrFormatters.km(displayedKm),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    fontFeatures: AppTheme.tabularNums,
                  ),
                ),
                const SizedBox(height: 14),
                if (latest == null)
                  const Text(
                    'Henüz yakıt alımı girilmedi. İlk yakıt ve kadran kaydınızı ekleyerek takibi başlatın.',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  )
                else if (latest.isBaseline)
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      'Başlangıç kaydı alındı (${TrFormatters.liters(latest.entry.liters)} • ${TrFormatters.currency(latest.entry.totalCost)}). Bir sonraki yakıt alışında yapılan KM ve farklar otomatik hesaplanacak.',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        height: 1.4,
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
                            label: 'SON YAPILAN YOL',
                            value: TrFormatters.km(
                              latest.distanceDeltaKm ?? 0,
                              showPlusSign: true,
                            ),
                            accent: const Color(0xFFF59E56),
                          ),
                        ),
                        Expanded(
                          child: _DarkStatItem(
                            label: 'SON TÜKETİM',
                            value: latest.consumptionPer100Km != null
                                ? TrFormatters.consumption(
                                    latest.consumptionPer100Km!,
                                  )
                                : '-',
                          ),
                        ),
                        Expanded(
                          child: _DarkStatItem(
                            label: 'KM MALİYETİ',
                            value: latest.costPerKm != null
                                ? TrFormatters.costPerKm(latest.costPerKm!)
                                : '-',
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // TOPLAM METRİK KARTLARI (4'lü Grid)
          Row(
            children: <Widget>[
              Expanded(
                child: _SummaryStatCard(
                  label: 'Toplam Yapılan Yol',
                  value: TrFormatters.km(summary.totalTrackedDistanceKm),
                  sub: '${summary.totalEntries} kayıt',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryStatCard(
                  label: 'Genel Ort. Tüketim',
                  value: summary.averageConsumptionPer100Km != null
                      ? TrFormatters.consumption(
                          summary.averageConsumptionPer100Km!,
                        )
                      : 'Bekleniyor',
                  sub: summary.averageCostPerKm != null
                      ? 'Ort. ${TrFormatters.costPerKm(summary.averageCostPerKm!)}'
                      : 'En az 2 kayıt gerekir',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: _SummaryStatCard(
                  label: 'Toplam Alınan Yakıt',
                  value: TrFormatters.liters(summary.totalLiters),
                  sub: vehicle.fuelType.label,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryStatCard(
                  label: 'Toplam Yakıt Tutarı',
                  value: TrFormatters.currency(summary.totalCost),
                  sub: 'Tüm alımlar toplamı',
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // SON KAYITLAR VE KARŞILAŞTIRMA LİSTESİ
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              const Text(
                'Son Yakıt ve Kadran Kayıtları',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              if (fleet.analyzedNewestFirst.length > 3)
                TextButton(
                  onPressed: onSeeAllTap,
                  child: const Text('Tümünü Gör'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (fleet.analyzedNewestFirst.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: <Widget>[
                    const Text(
                      'Bu araç için henüz yakıt kaydı bulunmuyor.',
                      style: TextStyle(color: AppColors.inkSecondary),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: onAddFuelTap,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('İlk Yakıt ve Kadranı Gir'),
                    ),
                  ],
                ),
              ),
            )
          else
            ...fleet.analyzedNewestFirst.take(4).map(
                  (AnalyzedFuelEntry item) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: FuelEntryCard(analyzed: item),
                  ),
                ),
        ],
      ),
    );
  }
}

class _HistoryTab extends ConsumerWidget {
  const _HistoryTab({
    required this.fleet,
    required this.onAddFuelTap,
  });

  final FleetState fleet;
  final VoidCallback onAddFuelTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<AnalyzedFuelEntry> list = fleet.analyzedNewestFirst;

    return Column(
      children: <Widget>[
        if (fleet.drivers.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 6),
            child: Row(
              children: <Widget>[
                FilterChip(
                  label: const Text('Tüm Sürücüler'),
                  selected: fleet.filterDriverId == null,
                  onSelected: (_) => ref
                      .read(fleetControllerProvider.notifier)
                      .setDriverFilter(null),
                ),
                const SizedBox(width: 8),
                ...fleet.drivers.map(
                  (Driver d) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(d.fullName),
                      selected: fleet.filterDriverId == d.id,
                      onSelected: (_) => ref
                          .read(fleetControllerProvider.notifier)
                          .setDriverFilter(
                            fleet.filterDriverId == d.id ? null : d.id,
                          ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(
                          Icons.receipt_long_outlined,
                          size: 40,
                          color: AppColors.inkMuted,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Gösterilecek yakıt kaydı bulunamadı.',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: onAddFuelTap,
                          icon: const Icon(Icons.add),
                          label: const Text('Yeni Kayıt Ekle'),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 92),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (BuildContext context, int index) {
                    final AnalyzedFuelEntry item = list[index];
                    return FuelEntryCard(
                      analyzed: item,
                      onDelete: () async {
                        final bool? confirm = await showDialog<bool>(
                          context: context,
                          builder: (BuildContext ctx) => AlertDialog(
                            title: const Text('Kaydı Sil'),
                            content: Text(
                              '${TrFormatters.km(item.entry.odometerKm)} tarihli yakıt kaydını silmek istiyor musunuz?',
                            ),
                            actions: <Widget>[
                              TextButton(
                                onPressed: () => Navigator.of(ctx).pop(false),
                                child: const Text('Vazgeç'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.of(ctx).pop(true),
                                child: const Text('Sil'),
                              ),
                            ],
                          ),
                        );
                        if (confirm == true) {
                          await ref
                              .read(fleetControllerProvider.notifier)
                              .removeFuelEntry(item.entry.id);
                        }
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
  const _DarkStatItem({
    required this.label,
    required this.value,
    this.accent,
  });

  final String label;
  final String value;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return Column(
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
        Text(
          value,
          style: TextStyle(
            color: accent ?? Colors.white,
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            fontFeatures: AppTheme.tabularNums,
          ),
        ),
      ],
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.inkSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
                fontFeatures: AppTheme.tabularNums,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              sub,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.inkMuted,
                fontFeatures: AppTheme.tabularNums,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
