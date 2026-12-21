import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/services/regional_fuel_prices_service.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/services/analytics_and_export_service.dart';
import '../../providers/fleet_provider.dart';

class AnalyticsAndToolsView extends ConsumerStatefulWidget {
  const AnalyticsAndToolsView({super.key});

  @override
  ConsumerState<AnalyticsAndToolsView> createState() =>
      _AnalyticsAndToolsViewState();
}

class _AnalyticsAndToolsViewState extends ConsumerState<AnalyticsAndToolsView> {
  int _subTab = 0; // 0: Analiz & Grafikler, 1: Yol & Depo Hesapla, 2: Dışa/İçe Aktar

  @override
  Widget build(BuildContext context) {
    final FleetState fleet = ref.watch(fleetControllerProvider);
    final Vehicle? vehicle = fleet.selectedVehicle;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
          child: SegmentedButton<int>(
            segments: const <ButtonSegment<int>>[
              ButtonSegment<int>(
                value: 0,
                label: Text('Grafikler'),
              ),
              ButtonSegment<int>(
                value: 1,
                label: Text('Fiyatlar'),
              ),
              ButtonSegment<int>(
                value: 2,
                label: Text('Hesapla'),
              ),
              ButtonSegment<int>(
                value: 3,
                label: Text('CSV/Yedek'),
              ),
            ],
            selected: <int>{_subTab},
            onSelectionChanged: (Set<int> next) =>
                setState(() => _subTab = next.first),
          ),
        ),
        Expanded(
          child: switch (_subTab) {
            0 => _ChartsSubView(fleet: fleet, vehicle: vehicle),
            1 => _RegionalPricesSubView(fleet: fleet, vehicle: vehicle),
            2 => _TripAndTankCalculatorSubView(fleet: fleet, vehicle: vehicle),
            _ => _ExportImportSubView(fleet: fleet, vehicle: vehicle),
          },
        ),
      ],
    );
  }
}

class _ChartsSubView extends StatelessWidget {
  const _ChartsSubView({required this.fleet, required this.vehicle});

  final FleetState fleet;
  final Vehicle? vehicle;

  @override
  Widget build(BuildContext context) {
    if (vehicle == null) {
      return const Center(
        child: Text('Analiz için önce bir araç ekleyiniz.'),
      );
    }

    final List<MonthlyCostBucket> buckets =
        AnalyticsAndExportService.buildLast6MonthsBuckets(
      entries: fleet.entries,
      expenses: fleet.expenses,
    );
    final List<ConsumptionTrendPoint> trend =
        AnalyticsAndExportService.buildConsumptionTrend(fleet.analyzedEntries);
    final List<StationPerformanceSummary> stations =
        AnalyticsAndExportService.buildStationRankings(fleet.analyzedEntries);
    final List<DriverPerformanceSummary> drivers =
        AnalyticsAndExportService.buildDriverRankings(fleet.analyzedEntries);

    final String unit = vehicle!.fuelType.unitSymbol;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 88),
      children: <Widget>[
        // 1. SON 6 AY HARCAMA ÇUBUK GRAFİĞİ
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Son 6 Ay Yakıt ve Bakım Harcamaları',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                const Row(
                  children: <Widget>[
                    _LegendDot(color: AppColors.slateDark, label: 'Yakıt'),
                    SizedBox(width: 14),
                    _LegendDot(
                      color: AppColors.fuelAmber,
                      label: 'Bakım / Vergi / Sigorta',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 165,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _MonthlyCostBarChartPainter(
                      buckets: buckets,
                      labelColor: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 2. TÜKETİM TREND ÇİZGİ GRAFİĞİ
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '100 KM Tüketim Trendi ($unit/100 km)',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                if (trend.length < 2)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      'Tüketim eğrisini çizmek için en az 3 yakıt alımı (2 mesafe aralığı) gereklidir.',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.inkSecondary,
                      ),
                    ),
                  )
                else
                  SizedBox(
                    height: 155,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: _ConsumptionLineChartPainter(
                        points: trend,
                        average: fleet.summary.averageConsumptionPer100Km,
                        labelColor: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 3. İSTASYON VERİMLİLİK VE FİYAT SIRALAMASI
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'İstasyon Verimlilik ve Birim Fiyat Kıyaslaması',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                if (stations.isEmpty)
                  const Text(
                    'Yakıt girerken istasyon adı yazdığınızda en az yakan ve en uygun fiyatlı istasyonlar burada sıralanır.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.inkSecondary,
                    ),
                  )
                else
                  ...stations.map(
                    (StationPerformanceSummary s) => Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  s.stationName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  '${s.fillCount} dolum • Toplam ${TrFormatters.decimal(s.totalLiters)} $unit',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.inkSecondary,
                                    fontFeatures: AppTheme.tabularNums,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: <Widget>[
                              if (s.averageConsumptionPer100Km != null)
                                Text(
                                  '${TrFormatters.decimal(s.averageConsumptionPer100Km!)} $unit/100 km',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                    color: AppColors.positive,
                                    fontFeatures: AppTheme.tabularNums,
                                  ),
                                ),
                              Text(
                                'Ort. ${TrFormatters.unitPrice(s.averageUnitPrice)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.inkSecondary,
                                  fontFeatures: AppTheme.tabularNums,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 4. ŞEHİR İÇİ vs UZUN YOL & UTTS / %20 KDV MUHASEBE KARTI
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Sürüş Koşulu Kıyaslaması & UTTS Vergi Özeti',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _MiniInfoBox(
                        title: 'Şehir İçi Ort.',
                        value: fleet.summary.cityConsumptionPer100Km != null
                            ? '${TrFormatters.decimal(fleet.summary.cityConsumptionPer100Km!)} $unit/100km'
                            : 'Veri bekleniyor',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MiniInfoBox(
                        title: 'Uzun Yol Ort.',
                        value: fleet.summary.highwayConsumptionPer100Km != null
                            ? '${TrFormatters.decimal(fleet.summary.highwayConsumptionPer100Km!)} $unit/100km'
                            : 'Veri bekleniyor',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        'UTTS Doğrulanmış Ticari Gider & %20 KDV Özeti',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          const Text(
                            'UTTS Toplam Fiş:',
                            style: TextStyle(fontSize: 12.5),
                          ),
                          Text(
                            TrFormatters.currency(
                              fleet.summary.uttsVerifiedCost,
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              fontFeatures: AppTheme.tabularNums,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          const Text(
                            'KDV Hariç Net Matrah:',
                            style: TextStyle(fontSize: 12.5),
                          ),
                          Text(
                            TrFormatters.currency(fleet.summary.uttsNetTaxBase),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              fontFeatures: AppTheme.tabularNums,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          const Text(
                            'İndirilebilir KDV (%20):',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.positive,
                            ),
                          ),
                          Text(
                            TrFormatters.currency(
                              fleet.summary.uttsDeductibleVat,
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: AppColors.positive,
                              fontFeatures: AppTheme.tabularNums,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 5. SÜRÜCÜ / ŞOFÖR PERFORMANS ÖZETİ
        if (drivers.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Sürücü / Şoför Mesafe ve Tüketim Tablosu',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  ...drivers.map(
                    (DriverPerformanceSummary d) => Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  d.driverLabel,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  '${d.fillCount} kayıt • ${TrFormatters.currency(d.totalCost)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.inkSecondary,
                                    fontFeatures: AppTheme.tabularNums,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: <Widget>[
                              Text(
                                TrFormatters.km(d.totalDistanceKm),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                  fontFeatures: AppTheme.tabularNums,
                                ),
                              ),
                              if (d.averageConsumptionPer100Km != null)
                                Text(
                                  '${TrFormatters.decimal(d.averageConsumptionPer100Km!)} $unit/100 km',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.fuelAmber,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: AppTheme.tabularNums,
                                  ),
                                ),
                            ],
                          ),
                        ],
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

class _TripAndTankCalculatorSubView extends StatefulWidget {
  const _TripAndTankCalculatorSubView({
    required this.fleet,
    required this.vehicle,
  });

  final FleetState fleet;
  final Vehicle? vehicle;

  @override
  State<_TripAndTankCalculatorSubView> createState() =>
      _TripAndTankCalculatorSubViewState();
}

class _TripAndTankCalculatorSubViewState
    extends State<_TripAndTankCalculatorSubView> {
  final TextEditingController _distanceCtrl =
      TextEditingController(text: '450');
  late final TextEditingController _consCtrl;
  late final TextEditingController _priceCtrl;
  final TextEditingController _budgetCtrl =
      TextEditingController(text: '1.500,00');
  late final TextEditingController _tankCapCtrl;
  final TextEditingController _priceDeltaCtrl =
      TextEditingController(text: '2,15');
  final TextEditingController _tripStartKmCtrl =
      TextEditingController(text: '142.000');
  final TextEditingController _tripEndKmCtrl =
      TextEditingController(text: '142.650');
  final TextEditingController _tripExtraExpenseCtrl =
      TextEditingController(text: '420,00');
  final TextEditingController _tripRevenueCtrl =
      TextEditingController(text: '6.500,00');

  int _passengers = 1;
  double _currentTankPercent = 25;

  @override
  void initState() {
    super.initState();
    final double defaultCons =
        widget.fleet.summary.averageConsumptionPer100Km ?? 6.80;
    final double defaultPrice = widget.fleet.entries.isNotEmpty
        ? widget.fleet.entries.last.pricePerLiter
        : 46.90;
    final double defaultCap = widget.vehicle?.tankCapacityLiters ?? 55.0;

    _consCtrl =
        TextEditingController(text: TrFormatters.decimal(defaultCons));
    _priceCtrl =
        TextEditingController(text: TrFormatters.decimal(defaultPrice));
    _tankCapCtrl =
        TextEditingController(text: TrFormatters.decimal(defaultCap));
  }

  @override
  void dispose() {
    _distanceCtrl.dispose();
    _consCtrl.dispose();
    _priceCtrl.dispose();
    _budgetCtrl.dispose();
    _tankCapCtrl.dispose();
    _priceDeltaCtrl.dispose();
    _tripStartKmCtrl.dispose();
    _tripEndKmCtrl.dispose();
    _tripExtraExpenseCtrl.dispose();
    _tripRevenueCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int distKm = TrFormatters.parseInteger(_distanceCtrl.text) ?? 0;
    final double cons = TrFormatters.parseDecimal(_consCtrl.text) ?? 0;
    final double price = TrFormatters.parseDecimal(_priceCtrl.text) ?? 0;
    final double budget = TrFormatters.parseDecimal(_budgetCtrl.text) ?? 0;
    final double tankCap = TrFormatters.parseDecimal(_tankCapCtrl.text) ?? 55;

    final double neededLiters = (distKm * cons) / 100.0;
    final double tripCost = neededLiters * price;
    final double perPersonCost =
        _passengers > 0 ? (tripCost / _passengers) : tripCost;

    final double budgetLiters = price > 0 ? (budget / price) : 0;
    final int budgetRangeKm =
        cons > 0 ? ((budgetLiters / cons) * 100).round() : 0;

    final double missingLiters =
        tankCap * ((100.0 - _currentTankPercent) / 100.0);
    final double fullFillCost = missingLiters * price;

    final double expectedPriceDelta =
        TrFormatters.parseDecimal(_priceDeltaCtrl.text) ?? 0;
    final double hikeSavings = missingLiters * expectedPriceDelta;

    final int tripStartKm =
        TrFormatters.parseInteger(_tripStartKmCtrl.text) ?? 0;
    final int tripEndKm = TrFormatters.parseInteger(_tripEndKmCtrl.text) ?? 0;
    final int missionDistanceKm =
        tripEndKm > tripStartKm ? (tripEndKm - tripStartKm) : 0;
    final double missionFuelCost = ((missionDistanceKm * cons) / 100.0) * price;
    final double missionExtra =
        TrFormatters.parseDecimal(_tripExtraExpenseCtrl.text) ?? 0;
    final double missionRevenue =
        TrFormatters.parseDecimal(_tripRevenueCtrl.text) ?? 0;
    final double missionNetProfit =
        missionRevenue - (missionFuelCost + missionExtra);

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 88),
      children: <Widget>[
        // ORTAK PARAMETRELER (Tüketim & Birim Fiyat — Aracın gerçek ortalamasından dolu gelir)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Hesaplama Baz Değerleri (Aracınızdan Otomatik Alındı)',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _consCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          TrDecimalInputFormatter(maxIntegerDigits: 3),
                        ],
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Ort. Tüketim',
                          suffixText: 'L/100 km',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          TrDecimalInputFormatter(maxIntegerDigits: 4),
                        ],
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Güncel Fiyat',
                          suffixText: '₺/L',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // MOD 1: YOLCULUK MALİYETİ VE KİŞİ BAŞI BÖLÜŞÜM
        Card(
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  '1. Yolculuk Yakıt Maliyeti & Kişi Başı Paylaşım',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _distanceCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [TrIntegerInputFormatter()],
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Gidilecek Mesafe',
                          suffixText: 'km',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: _passengers,
                        decoration: const InputDecoration(
                          labelText: 'Araçtaki Kişi',
                        ),
                        items: List<int>.generate(8, (int i) => i + 1)
                            .map(
                              (int count) => DropdownMenuItem<int>(
                                value: count,
                                child: Text('$count Kişi'),
                              ),
                            )
                            .toList(growable: false),
                        onChanged: (int? v) {
                          if (v != null) setState(() => _passengers = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.slateDark,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Gereken: ${TrFormatters.liters(neededLiters)}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                              fontFeatures: AppTheme.tabularNums,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            TrFormatters.currency(tripCost),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              fontFeatures: AppTheme.tabularNums,
                            ),
                          ),
                        ],
                      ),
                      if (_passengers > 1)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            const Text(
                              'Kişi Başı Pay',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 11.5,
                              ),
                            ),
                            Text(
                              TrFormatters.currency(perPersonCost),
                              style: const TextStyle(
                                color: Color(0xFFF59E56),
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                fontFeatures: AppTheme.tabularNums,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // MOD 2: BÜTÇE İLE KAÇ LİTRE VE KAÇ KM MENZİL
        Card(
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  '2. Bütçeyle Kaç Litre & Kaç KM Giderim?',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _budgetCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    TrDecimalInputFormatter(maxIntegerDigits: 7),
                  ],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Yakıt Bütçesi',
                    suffixText: '₺',
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.positiveSoft,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        'Alınacak: ${TrFormatters.liters(budgetLiters)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.positive,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                      Text(
                        'Tahmini Menzil: ${TrFormatters.km(budgetRangeKm)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                          color: AppColors.positive,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // MOD 3: KALAN DEPO KAYDIRICISI İLE TAM DOLUM MALİYETİ
        Card(
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  '3. Depo Fullemek Kaç TL Tutar?',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _tankCapCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    TrDecimalInputFormatter(maxIntegerDigits: 4),
                  ],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Toplam Depo Kapasitesi',
                    suffixText: 'L',
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Mevcut Depo Doluluğu: %${_currentTankPercent.round()}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    fontFeatures: AppTheme.tabularNums,
                  ),
                ),
                Slider(
                  value: _currentTankPercent,
                  min: 0,
                  max: 95,
                  divisions: 19,
                  activeColor: AppColors.fuelAmber,
                  label: '%${_currentTankPercent.round()}',
                  onChanged: (double v) =>
                      setState(() => _currentTankPercent = v),
                ),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.fuelAmberSoft,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        'Eklenecek: ${TrFormatters.liters(missingLiters)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.fuelAmber,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                      Text(
                        'Dolum: ${TrFormatters.currency(fullFillCost)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: AppColors.fuelAmber,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // MOD 4: AKARYAKIT ZAM / İNDİRİM KUYRUK DEĞERİ SİMÜLATÖRÜ
        Card(
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  '4. Zam Öncesi Kuyruğa Girmeye Değer Mi?',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Yukarıdaki depo doluluğuna göre boş kapasiteniz ${TrFormatters.liters(missingLiters)} olarak baz alınır.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.inkSecondary,
                    fontFeatures: AppTheme.tabularNums,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _priceDeltaCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    TrDecimalInputFormatter(maxIntegerDigits: 3),
                  ],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Beklenen Litre Başına Zam / İndirim Farkı',
                    hintText: '2,15',
                    suffixText: '₺/L',
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: hikeSavings >= 100
                        ? AppColors.positiveSoft
                        : AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          hikeSavings >= 100
                              ? 'Şimdi doldurmaya değer (anlamlı fark):'
                              : 'Fark düşük (uzun kuyruk beklemeye değmeyebilir):',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        TrFormatters.currency(hikeSavings),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: hikeSavings >= 100
                              ? AppColors.positive
                              : AppColors.ink,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // MOD 5: SEFER / GÖREV NET KÂRLILIK HESAPLAYICI
        Card(
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  '5. Sefer / Sevkiyat Net Maliyet ve Kâr Hesabı',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _tripStartKmCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [TrIntegerInputFormatter()],
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Sefer Başlangıç KM',
                          suffixText: 'km',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _tripEndKmCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [TrIntegerInputFormatter()],
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Sefer Bitiş KM',
                          suffixText: 'km',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _tripExtraExpenseCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          TrDecimalInputFormatter(maxIntegerDigits: 7),
                        ],
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'HGS / Köprü / Ek Gider',
                          suffixText: '₺',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _tripRevenueCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          TrDecimalInputFormatter(maxIntegerDigits: 7),
                        ],
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Sefer Geliri (Varsa)',
                          suffixText: '₺',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.slateDark,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: <Widget>[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Text(
                            'Sefer Mesafesi: ${TrFormatters.km(missionDistanceKm)}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                              fontFeatures: AppTheme.tabularNums,
                            ),
                          ),
                          Text(
                            'Yakıt: ${TrFormatters.currency(missionFuelCost)}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                              fontFeatures: AppTheme.tabularNums,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          const Text(
                            'Net Sefer Sonucu (Gelir - Tüm Giderler):',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            TrFormatters.currency(
                              missionNetProfit,
                              showPlusSign: true,
                            ),
                            style: TextStyle(
                              color: missionNetProfit >= 0
                                  ? const Color(0xFF6EE7B7)
                                  : const Color(0xFFFCA5A5),
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              fontFeatures: AppTheme.tabularNums,
                            ),
                          ),
                        ],
                      ),
                    ],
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

class _ExportImportSubView extends ConsumerStatefulWidget {
  const _ExportImportSubView({required this.fleet, required this.vehicle});

  final FleetState fleet;
  final Vehicle? vehicle;

  @override
  ConsumerState<_ExportImportSubView> createState() =>
      _ExportImportSubViewState();
}

class _ExportImportSubViewState extends ConsumerState<_ExportImportSubView> {
  final TextEditingController _csvImportCtrl = TextEditingController();
  String? _lastSavedFilePath;

  @override
  void dispose() {
    _csvImportCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Vehicle? vehicle = widget.vehicle;
    if (vehicle == null) {
      return const Center(
        child: Text('Dışa/içe aktarım için önce bir araç tanımlayınız.'),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 88),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  'Muhasebe & Excel Raporu (Ücretsiz • Sınırsız)',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Tüm yakıt alımlarınızı, iki alım arası yapılan kilometre farklarını ve masraflarınızı Türkiye Excel formatında (`1.000.000,00`) dışa aktarın.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.inkSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () async {
                    final String csv = AnalyticsAndExportService.buildTurkishCsv(
                      vehicle: vehicle,
                      analyzedEntries: widget.fleet.analyzedEntries,
                      expenses: widget.fleet.expenses,
                    );
                    await Clipboard.setData(ClipboardData(text: csv));
                    final String path =
                        await AnalyticsAndExportService.saveExportFile(
                      fileName:
                          'yakit_raporu_${vehicle.plate.replaceAll(' ', '_')}.csv',
                      content: csv,
                      includeUtf8Bom: true,
                    );
                    if (!context.mounted) return;
                    setState(() => _lastSavedFilePath = path);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Excel CSV raporu dosyaya kaydedildi ve panoya kopyalandı (WhatsApp/E-posta ile yapıştırabilirsiniz).',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.table_view_outlined, size: 18),
                  label: const Text('Excel (CSV) Raporu Oluştur & Kopyala'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final String json =
                        AnalyticsAndExportService.buildFullBackupJson(
                      vehicle: vehicle,
                      entries: widget.fleet.entries,
                      expenses: widget.fleet.expenses,
                      reminders: widget.fleet.reminders,
                    );
                    await Clipboard.setData(ClipboardData(text: json));
                    final String path =
                        await AnalyticsAndExportService.saveExportFile(
                      fileName:
                          'tam_yedek_${vehicle.plate.replaceAll(' ', '_')}.json',
                      content: json,
                    );
                    if (!context.mounted) return;
                    setState(() => _lastSavedFilePath = path);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Tam JSON yedeği kaydedildi ve panoya kopyalandı.',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.backup_outlined, size: 18),
                  label: const Text('Tam JSON Yedeği Oluştur & Kopyala'),
                ),
                if (_lastSavedFilePath != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    'Son kaydedilen dosya: $_lastSavedFilePath',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.positive,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  'Başka Uygulamadan / CSV\'den Toplu İçe Aktar',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Fuelio, Drivvo veya kendi Excel tablonuzdaki satırları yapıştırarak aktarabilirsiniz. Mükerrer kilometreler otomatik atlanır.\nFormat: Tarih;KM;Litre;BirimFiyat;ToplamTutar;İstasyon',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.inkSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _csvImportCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText:
                        '2026-12-01;142300;45,00;46,50;2092,50;Opet\n2026-12-15;143050;48,75;47,00;2291,25;Shell',
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      final int count = await ref
                          .read(fleetControllerProvider.notifier)
                          .importFuelCsv(_csvImportCtrl.text);
                      if (!context.mounted) return;
                      _csvImportCtrl.clear();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            '$count yeni yakıt kaydı başarıyla içe aktarıldı.',
                          ),
                        ),
                      );
                    } on AppException catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(e.message)),
                      );
                    }
                  },
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  label: const Text('Satırları İçe Aktar'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniInfoBox extends StatelessWidget {
  const _MiniInfoBox({required this.title, required this.value});

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.inkSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              fontFeatures: AppTheme.tabularNums,
            ),
          ),
        ],
      ),
    );
  }
}

class _RegionalPricesSubView extends ConsumerStatefulWidget {
  const _RegionalPricesSubView({
    required this.fleet,
    required this.vehicle,
  });

  final FleetState fleet;
  final Vehicle? vehicle;

  @override
  ConsumerState<_RegionalPricesSubView> createState() =>
      _RegionalPricesSubViewState();
}

class _RegionalPricesSubViewState
    extends ConsumerState<_RegionalPricesSubView> {
  TurkishCityOption _selectedCity =
      RegionalFuelPricesService.supportedCities.first;
  late String _fuelCode;
  RegionalPriceFeedResult? _feed;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fuelCode = widget.vehicle?.fuelType.code ?? 'diesel';
    if (_fuelCode == 'electric') _fuelCode = 'diesel';
    Future<void>.microtask(_loadPrices);
  }

  Future<void> _loadPrices() async {
    setState(() => _loading = true);
    final RegionalPriceFeedResult res = await ref
        .read(regionalFuelPricesServiceProvider)
        .fetchPricesForCity(
          city: _selectedCity,
          recentUserEntries: widget.fleet.entries,
        );
    if (!mounted) return;
    setState(() {
      _feed = res;
      _loading = false;
    });
  }

  Future<void> _openApiKeyDialog() async {
    final RegionalFuelPricesService svc =
        ref.read(regionalFuelPricesServiceProvider);
    final String? existing = await svc.readSavedCollectApiKey();
    if (!mounted) return;
    final TextEditingController keyCtrl =
        TextEditingController(text: existing ?? '');

    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) {
        return AlertDialog(
          title: const Text('Canlı Fiyat API Anahtarı'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                'CollectAPI (gasPrice/turkey) anahtarınızı girerek veya Backend sunucunuzda COLLECTAPI_KEY tanımlayarak il/ilçe bazlı anlık pompa fiyatlarını çekebilirsiniz. Anahtar cihaz kasasında (Keychain/Keystore) şifreli saklanır.',
                style: TextStyle(fontSize: 12.5, height: 1.4),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: keyCtrl,
                decoration: const InputDecoration(
                  labelText: 'CollectAPI Key (Opsiyonel)',
                  hintText: '0abc123...:4def567...',
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () async {
                await svc.saveCollectApiKey(keyCtrl.text);
                if (ctx.mounted) Navigator.of(ctx).pop();
                await _loadPrices();
              },
              child: const Text('Kaydet ve Yenile'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final double tankCap = widget.vehicle?.tankCapacityLiters ?? 55.0;
    final List<DistributorPriceQuote> sortedQuotes =
        List<DistributorPriceQuote>.from(_feed?.quotes ?? const <DistributorPriceQuote>[])
          ..sort(
            (DistributorPriceQuote a, DistributorPriceQuote b) =>
                a.priceForCode(_fuelCode).compareTo(b.priceForCode(_fuelCode)),
          );

    final double? cheapest = sortedQuotes.isNotEmpty
        ? sortedQuotes.first.priceForCode(_fuelCode)
        : null;
    final double? priciest = sortedQuotes.isNotEmpty
        ? sortedQuotes.last.priceForCode(_fuelCode)
        : null;
    final double fullTankDiff =
        (cheapest != null && priciest != null) ? (priciest - cheapest) * tankCap : 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 88),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const Expanded(
                      child: Text(
                        'Şehir & Bölge En Ucuz Yakıt Kıyaslaması',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _openApiKeyDialog,
                      icon: const Icon(Icons.vpn_key_outlined, size: 16),
                      label: const Text('Canlı API'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<TurkishCityOption>(
                  initialValue: _selectedCity,
                  decoration: const InputDecoration(
                    labelText: 'Bulunduğunuz İl / Bölge',
                    prefixIcon: Icon(Icons.location_on_outlined, size: 20),
                  ),
                  items: RegionalFuelPricesService.supportedCities
                      .map(
                        (TurkishCityOption c) =>
                            DropdownMenuItem<TurkishCityOption>(
                          value: c,
                          child: Text(c.name),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (TurkishCityOption? next) {
                    if (next == null) return;
                    setState(() => _selectedCity = next);
                    _loadPrices();
                  },
                ),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: const <ButtonSegment<String>>[
                    ButtonSegment<String>(
                      value: 'diesel',
                      label: Text('Motorin'),
                    ),
                    ButtonSegment<String>(
                      value: 'gasoline',
                      label: Text('Benzin'),
                    ),
                    ButtonSegment<String>(
                      value: 'lpg',
                      label: Text('LPG'),
                    ),
                  ],
                  selected: <String>{
                    _fuelCode == 'lpg_gasoline' ? 'lpg' : _fuelCode,
                  },
                  onSelectionChanged: (Set<String> s) =>
                      setState(() => _fuelCode = s.first),
                ),
                if (_feed != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    'Kaynak: ${_feed!.sourceDescription}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: _feed!.isLiveApi
                          ? AppColors.positive
                          : AppColors.inkSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...<Widget>[
          if (fullTankDiff > 0.01)
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: AppColors.positiveSoft,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.positive.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'En uygun dağıtıcıyı seçerek 1 tam depoda (${TrFormatters.liters(tankCap)}) elde edeceğiniz fark:',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.positive,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    TrFormatters.currency(fullTankDiff),
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.positive,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                ],
              ),
            ),
          ...List<Widget>.generate(sortedQuotes.length, (int index) {
            final DistributorPriceQuote q = sortedQuotes[index];
            final double unitVal = q.priceForCode(_fuelCode);
            final bool isBest = index == 0;

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: isBest
                        ? AppColors.positive
                        : AppColors.surfaceMuted,
                    foregroundColor:
                        isBest ? Colors.white : AppColors.ink,
                    child: Text(
                      '${index + 1}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  title: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          q.brandName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (isBest)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.positiveSoft,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'EN UCUZ',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.positive,
                            ),
                          ),
                        ),
                    ],
                  ),
                  subtitle: Text(
                    '1 Depo (${TrFormatters.liters(tankCap)}): ${TrFormatters.currency(unitVal * tankCap)}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                  trailing: Text(
                    TrFormatters.unitPrice(unitVal),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: isBest ? AppColors.positive : null,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.inkSecondary),
        ),
      ],
    );
  }
}

class _MonthlyCostBarChartPainter extends CustomPainter {
  _MonthlyCostBarChartPainter({
    required this.buckets,
    required this.labelColor,
  });

  final List<MonthlyCostBucket> buckets;
  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (buckets.isEmpty) return;

    double maxVal = 0;
    for (final MonthlyCostBucket b in buckets) {
      if (b.totalCost > maxVal) maxVal = b.totalCost;
    }
    if (maxVal <= 0) maxVal = 1000;

    const double bottomAxisHeight = 24;
    const double topLabelPad = 18;
    final double chartHeight = size.height - bottomAxisHeight - topLabelPad;
    final double slotWidth = size.width / buckets.length;

    final Paint axisPaint = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, topLabelPad + chartHeight),
      Offset(size.width, topLabelPad + chartHeight),
      axisPaint,
    );

    final Paint fuelPaint = Paint()..color = AppColors.slateDark;
    final Paint expPaint = Paint()..color = AppColors.fuelAmber;

    for (int i = 0; i < buckets.length; i++) {
      final MonthlyCostBucket b = buckets[i];
      final double centerX = (i * slotWidth) + (slotWidth / 2);
      final double barWidth = math.min(24, slotWidth * 0.48);

      final double fuelH = (b.fuelCost / maxVal) * chartHeight;
      final double expH = (b.expenseCost / maxVal) * chartHeight;
      final double baseBottom = topLabelPad + chartHeight;

      if (fuelH > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              centerX - barWidth / 2,
              baseBottom - fuelH,
              barWidth,
              fuelH,
            ),
            const Radius.circular(4),
          ),
          fuelPaint,
        );
      }

      if (expH > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              centerX - barWidth / 2,
              baseBottom - fuelH - expH,
              barWidth,
              expH,
            ),
            const Radius.circular(4),
          ),
          expPaint,
        );
      }

      if (b.totalCost > 0) {
        final TextPainter valTp = TextPainter(
          text: TextSpan(
            text: TrFormatters.integer(b.totalCost.round()),
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: labelColor.withValues(alpha: 0.78),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: slotWidth);
        valTp.paint(
          canvas,
          Offset(
            centerX - valTp.width / 2,
            math.max(0, baseBottom - fuelH - expH - 14),
          ),
        );
      }

      final TextPainter monthTp = TextPainter(
        text: TextSpan(
          text: b.label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: labelColor.withValues(alpha: 0.7),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: slotWidth);
      monthTp.paint(
        canvas,
        Offset(centerX - monthTp.width / 2, baseBottom + 6),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MonthlyCostBarChartPainter oldDelegate) {
    return oldDelegate.buckets != buckets ||
        oldDelegate.labelColor != labelColor;
  }
}

class _ConsumptionLineChartPainter extends CustomPainter {
  _ConsumptionLineChartPainter({
    required this.points,
    required this.labelColor,
    this.average,
  });

  final List<ConsumptionTrendPoint> points;
  final double? average;
  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    double minV = points.first.consumptionPer100Km;
    double maxV = points.first.consumptionPer100Km;
    for (final ConsumptionTrendPoint p in points) {
      if (p.consumptionPer100Km < minV) minV = p.consumptionPer100Km;
      if (p.consumptionPer100Km > maxV) maxV = p.consumptionPer100Km;
    }
    final double pad = math.max(0.8, (maxV - minV) * 0.25);
    minV = math.max(0, minV - pad);
    maxV = maxV + pad;

    const double topPad = 18;
    const double bottomPad = 24;
    final double h = size.height - topPad - bottomPad;
    final double stepX = size.width / (points.length - 1);

    double yFor(double v) {
      final double norm = (v - minV) / (maxV - minV);
      return topPad + h - (norm * h);
    }

    if (average != null && average! >= minV && average! <= maxV) {
      final double avgY = yFor(average!);
      final Paint avgPaint = Paint()
        ..color = AppColors.positive.withValues(alpha: 0.4)
        ..strokeWidth = 1.2;
      canvas.drawLine(Offset(0, avgY), Offset(size.width, avgY), avgPaint);
    }

    final Path path = Path();
    final List<Offset> coords = <Offset>[];
    for (int i = 0; i < points.length; i++) {
      final Offset pt = Offset(i * stepX, yFor(points[i].consumptionPer100Km));
      coords.add(pt);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }

    final Paint linePaint = Paint()
      ..color = AppColors.fuelAmber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    canvas.drawPath(path, linePaint);

    final Paint dotPaint = Paint()..color = AppColors.fuelAmber;
    for (int i = 0; i < coords.length; i++) {
      final Offset c = coords[i];
      canvas.drawCircle(c, 4, dotPaint);

      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: TrFormatters.decimal(
            points[i].consumptionPer100Km,
            fractionDigits: 1,
          ),
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            color: labelColor.withValues(alpha: 0.85),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(
          (c.dx - tp.width / 2).clamp(0, size.width - tp.width),
          math.max(0, c.dy - 16),
        ),
      );

      if (i == 0 || i == coords.length - 1 || i == coords.length ~/ 2) {
        final TextPainter dTp = TextPainter(
          text: TextSpan(
            text: points[i].dateLabel,
            style: TextStyle(
              fontSize: 10,
              color: labelColor.withValues(alpha: 0.65),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        dTp.paint(
          canvas,
          Offset(
            (c.dx - dTp.width / 2).clamp(0, size.width - dTp.width),
            topPad + h + 6,
          ),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ConsumptionLineChartPainter oldDelegate) {
    return oldDelegate.points != points || oldDelegate.average != average;
  }
}
