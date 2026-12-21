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
import '../../widgets/kontak_widgets.dart';
import '../vehicles/vehicle_form_sheet.dart';

class AnalyticsAndToolsView extends ConsumerStatefulWidget {
  const AnalyticsAndToolsView({super.key});

  @override
  ConsumerState<AnalyticsAndToolsView> createState() =>
      _AnalyticsAndToolsViewState();
}

class _AnalyticsAndToolsViewState extends ConsumerState<AnalyticsAndToolsView> {
  int _subTab = 0; // 0: Rapor, 1: Fiyatlar, 2: Hesapla, 3: Aktarım

  @override
  Widget build(BuildContext context) {
    final FleetState fleet = ref.watch(fleetControllerProvider);
    final Vehicle? vehicle = fleet.selectedVehicle;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
          child: KontakTrackTabs<int>(
            selected: _subTab,
            onChanged: (int next) => setState(() => _subTab = next),
            options: const <KontakTabOption<int>>[
              KontakTabOption<int>(value: 0, label: 'Rapor'),
              KontakTabOption<int>(value: 1, label: 'Fiyatlar'),
              KontakTabOption<int>(value: 2, label: 'Hesapla'),
              KontakTabOption<int>(value: 3, label: 'Aktarım'),
            ],
          ),
        ),
        Expanded(
          child: switch (_subTab) {
            0 => _ReportSubView(fleet: fleet, vehicle: vehicle),
            1 => _RegionalPricesSubView(fleet: fleet, vehicle: vehicle),
            2 => _UnifiedCalculatorSubView(fleet: fleet, vehicle: vehicle),
            _ => _ExportImportSubView(fleet: fleet, vehicle: vehicle),
          },
        ),
      ],
    );
  }
}

class _ReportSubView extends StatelessWidget {
  const _ReportSubView({required this.fleet, required this.vehicle});

  final FleetState fleet;
  final Vehicle? vehicle;

  @override
  Widget build(BuildContext context) {
    if (vehicle == null) {
      return KontakEmptyState(
        icon: Icons.equalizer_rounded,
        title: 'Henüz Araç Yok',
        subtitle: 'Tüketim ve maliyet raporları için aracınızı ekleyin.',
        actionLabel: 'Araç Ekle',
        onAction: () => showAddVehicleSheet(context),
      );
    }

    final KontakTokens t = KontakTokens.of(context);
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
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 88),
      children: <Widget>[
        // SÜRÜŞ KOŞULU VE VERGİ ÖZET ŞERİDİ
        Row(
          children: <Widget>[
            Expanded(
              child: _CompactKpiTile(
                label: 'Şehir İçi',
                value: fleet.summary.cityConsumptionPer100Km != null
                    ? '${TrFormatters.decimal(fleet.summary.cityConsumptionPer100Km!)} $unit'
                    : '—',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CompactKpiTile(
                label: 'Uzun Yol',
                value: fleet.summary.highwayConsumptionPer100Km != null
                    ? '${TrFormatters.decimal(fleet.summary.highwayConsumptionPer100Km!)} $unit'
                    : '—',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CompactKpiTile(
                label: 'UTTS KDV (%20)',
                value: fleet.summary.uttsVerifiedCost > 0
                    ? TrFormatters.currency(fleet.summary.uttsDeductibleVat)
                    : '0,00 ₺',
                accentColor:
                    fleet.summary.uttsVerifiedCost > 0 ? t.positive : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // AYLIK HARCAMA GRAFİĞİ
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      '6 Aylık Gider',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: t.ink,
                      ),
                    ),
                    Row(
                      children: <Widget>[
                        _LegendDot(
                          color: t.isDark
                              ? const Color(0xFF64748B)
                              : AppColors.slateDark,
                          label: 'Yakıt',
                        ),
                        const SizedBox(width: 10),
                        _LegendDot(color: t.accent, label: 'Bakım'),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 156,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _MonthlyCostBarChartPainter(
                      buckets: buckets,
                      labelColor: t.ink,
                      gridColor: t.border,
                      fuelBarColor: t.isDark
                          ? const Color(0xFF64748B)
                          : AppColors.slateDark,
                      expenseBarColor: t.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // TÜKETİM TRENDİ
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      'Tüketim Seyri ($unit/100 km)',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: t.ink,
                      ),
                    ),
                    if (fleet.summary.averageConsumptionPer100Km != null)
                      Text(
                        'Ort. ${TrFormatters.decimal(fleet.summary.averageConsumptionPer100Km!)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: t.positive,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (trend.length < 2)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: t.muted,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'En az 3 dolum kaydından sonra tüketim eğrisi oluşur.',
                      style: TextStyle(fontSize: 12.5, color: t.subInk),
                    ),
                  )
                else
                  SizedBox(
                    height: 148,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: _ConsumptionLineChartPainter(
                        points: trend,
                        average: fleet.summary.averageConsumptionPer100Km,
                        labelColor: t.ink,
                        gridColor: t.border,
                        lineColor: t.accent,
                        avgColor: t.positive,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),

        // İSTASYON SIRALAMASI
        if (stations.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'İstasyon Performansı',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: t.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...stations.map(
                    (StationPerformanceSummary s) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  s.stationName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                    color: t.ink,
                                  ),
                                ),
                                Text(
                                  '${s.fillCount} dolum • ${TrFormatters.decimal(s.totalLiters)} $unit',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: t.subInk,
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
                                  '${TrFormatters.decimal(s.averageConsumptionPer100Km!)} $unit/100km',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                    color: t.positive,
                                    fontFeatures: AppTheme.tabularNums,
                                  ),
                                ),
                              Text(
                                TrFormatters.unitPrice(s.averageUnitPrice),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: t.subInk,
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

        // SÜRÜCÜ ÖZETİ
        if (drivers.length > 1 ||
            (drivers.length == 1 &&
                drivers.first.driverLabel != 'Şahsi (Kendim)')) ...<Widget>[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Sürücü Özeti',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: t.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...drivers.map(
                    (DriverPerformanceSummary d) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  d.driverLabel,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                    color: t.ink,
                                  ),
                                ),
                                Text(
                                  '${d.fillCount} kayıt • ${TrFormatters.currency(d.totalCost)}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: t.subInk,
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
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                  color: t.ink,
                                  fontFeatures: AppTheme.tabularNums,
                                ),
                              ),
                              if (d.averageConsumptionPer100Km != null)
                                Text(
                                  '${TrFormatters.decimal(d.averageConsumptionPer100Km!)} $unit/100km',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: t.accent,
                                    fontWeight: FontWeight.w700,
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
      ],
    );
  }
}

/// 5 ayrı kart yığını yerine tek bir odaklanmış, taşma yapmayan otomotiv hesap konsolu.
class _UnifiedCalculatorSubView extends StatefulWidget {
  const _UnifiedCalculatorSubView({
    required this.fleet,
    required this.vehicle,
  });

  final FleetState fleet;
  final Vehicle? vehicle;

  @override
  State<_UnifiedCalculatorSubView> createState() =>
      _UnifiedCalculatorSubViewState();
}

class _UnifiedCalculatorSubViewState extends State<_UnifiedCalculatorSubView> {
  int _mode = 0; // 0: Yolculuk, 1: Bütçe, 2: Depo, 3: Zam Farkı, 4: Sefer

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

    _consCtrl = TextEditingController(text: TrFormatters.decimal(defaultCons));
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
    final KontakTokens t = KontakTokens.of(context);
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
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 88),
      children: <Widget>[
        KontakModeChips<int>(
          selected: _mode,
          onChanged: (int next) => setState(() => _mode = next),
          options: const <KontakTabOption<int>>[
            KontakTabOption<int>(value: 0, label: 'Yolculuk'),
            KontakTabOption<int>(value: 1, label: 'Bütçe & Menzil'),
            KontakTabOption<int>(value: 2, label: 'Depo Dolum'),
            KontakTabOption<int>(value: 3, label: 'Zam Farkı'),
            KontakTabOption<int>(value: 4, label: 'Sefer Kârı'),
          ],
        ),
        const SizedBox(height: 12),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // BAZ PARAMETRELER (Sadece ilgili modlarda göster)
                Row(
                  children: <Widget>[
                    if (_mode != 2 && _mode != 3) ...<Widget>[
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
                            labelText: 'Tüketim',
                            suffixText: 'L/100',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    if (_mode != 3)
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
                            labelText: 'Birim Fiyat',
                            suffixText: '₺/L',
                          ),
                        ),
                      ),
                  ],
                ),
                if (_mode != 3) const SizedBox(height: 12),

                // MODA ÖZEL GİRDİLER
                if (_mode == 0) ...<Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _distanceCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [TrIntegerInputFormatter()],
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Mesafe',
                            suffixText: 'km',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _passengers,
                          decoration: const InputDecoration(
                            labelText: 'Yolcu',
                          ),
                          items: List<int>.generate(8, (int i) => i + 1)
                              .map(
                                (int c) => DropdownMenuItem<int>(
                                  value: c,
                                  child: Text('$c Kişi'),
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
                  const SizedBox(height: 16),
                  _InstrumentResultBox(
                    primaryLabel: 'YOLCULUK TUTARI',
                    primaryValue: TrFormatters.currency(tripCost),
                    leftMeta: 'Yakıt: ${TrFormatters.liters(neededLiters)}',
                    rightMeta: _passengers > 1
                        ? 'Kişi Başı: ${TrFormatters.currency(perPersonCost)}'
                        : TrFormatters.km(distKm),
                  ),
                ] else if (_mode == 1) ...<Widget>[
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
                      labelText: 'Bütçe',
                      suffixText: '₺',
                    ),
                  ),
                  const SizedBox(height: 16),
                  _InstrumentResultBox(
                    primaryLabel: 'TAHMİNİ MENZİL',
                    primaryValue: TrFormatters.km(budgetRangeKm),
                    leftMeta: 'Alınacak: ${TrFormatters.liters(budgetLiters)}',
                    rightMeta: TrFormatters.currency(budget),
                  ),
                ] else if (_mode == 2 || _mode == 3) ...<Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _tankCapCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [
                            TrDecimalInputFormatter(maxIntegerDigits: 4),
                          ],
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Depo Kapasitesi',
                            suffixText: 'L',
                          ),
                        ),
                      ),
                      if (_mode == 3) ...<Widget>[
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _priceDeltaCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              TrDecimalInputFormatter(maxIntegerDigits: 3),
                            ],
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Zam Farkı',
                              suffixText: '₺/L',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        'Mevcut Doluluk',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: t.subInk,
                        ),
                      ),
                      Text(
                        '%${_currentTankPercent.round()} • Boş: ${TrFormatters.liters(missingLiters)}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: t.ink,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: _currentTankPercent,
                    min: 0,
                    max: 95,
                    divisions: 19,
                    activeColor: t.accent,
                    onChanged: (double v) =>
                        setState(() => _currentTankPercent = v),
                  ),
                  const SizedBox(height: 6),
                  if (_mode == 2)
                    _InstrumentResultBox(
                      primaryLabel: 'TAM DOLUM TUTARI',
                      primaryValue: TrFormatters.currency(fullFillCost),
                      leftMeta:
                          'Eklenecek: ${TrFormatters.liters(missingLiters)}',
                      rightMeta: 'Kapasite: ${TrFormatters.liters(tankCap)}',
                    )
                  else
                    _InstrumentResultBox(
                      primaryLabel: 'ZAM ÖNCESİ FARK',
                      primaryValue: TrFormatters.currency(hikeSavings),
                      leftMeta: 'Boş: ${TrFormatters.liters(missingLiters)}',
                      rightMeta: hikeSavings >= 100
                          ? 'Doldurmaya değer'
                          : 'Düşük fark',
                    ),
                ] else ...<Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _tripStartKmCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [TrIntegerInputFormatter()],
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Başlangıç KM',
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
                            labelText: 'Bitiş KM',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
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
                            labelText: 'HGS / Ek Gider',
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
                            labelText: 'Sefer Geliri',
                            suffixText: '₺',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _InstrumentResultBox(
                    primaryLabel: 'NET SEFER SONUCU',
                    primaryValue: TrFormatters.currency(
                      missionNetProfit,
                      showPlusSign: true,
                    ),
                    primaryColor: missionNetProfit >= 0
                        ? const Color(0xFF6EE7B7)
                        : const Color(0xFFFCA5A5),
                    leftMeta: 'Yol: ${TrFormatters.km(missionDistanceKm)}',
                    rightMeta:
                        'Yakıt: ${TrFormatters.currency(missionFuelCost)}',
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Milyonluk rakamlarda bile taşma (overflow) üretmeyen dijital gösterge sonuç kutusu.
class _InstrumentResultBox extends StatelessWidget {
  const _InstrumentResultBox({
    required this.primaryLabel,
    required this.primaryValue,
    required this.leftMeta,
    required this.rightMeta,
    this.primaryColor,
  });

  final String primaryLabel;
  final String primaryValue;
  final String leftMeta;
  final String rightMeta;
  final Color? primaryColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.slateDark,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            primaryLabel,
            style: const TextStyle(
              color: Colors.white60,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              primaryValue,
              style: TextStyle(
                color: primaryColor ?? Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w800,
                fontFeatures: AppTheme.tabularNums,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            height: 1,
            color: Colors.white.withValues(alpha: 0.10),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            children: <Widget>[
              Text(
                leftMeta,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppTheme.tabularNums,
                ),
              ),
              Text(
                rightMeta,
                style: const TextStyle(
                  color: Color(0xFFF59E56),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppTheme.tabularNums,
                ),
              ),
            ],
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
    final String raw = widget.vehicle?.fuelType.code ?? 'diesel';
    _fuelCode = switch (raw) {
      'gasoline' || 'hybrid' => 'gasoline',
      'lpg' || 'lpg_gasoline' => 'lpg',
      _ => 'diesel',
    };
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
          title: const Text('CollectAPI Anahtarı'),
          content: TextField(
            controller: keyCtrl,
            decoration: const InputDecoration(
              labelText: 'API Key',
              hintText: '0abc123...:4def567...',
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () async {
                await svc.saveCollectApiKey(keyCtrl.text);
                if (ctx.mounted) Navigator.of(ctx).pop();
                await _loadPrices();
              },
              child: const Text('Kaydet'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final double tankCap = widget.vehicle?.tankCapacityLiters ?? 55.0;
    final List<DistributorPriceQuote> sortedQuotes =
        List<DistributorPriceQuote>.from(
          _feed?.quotes ?? const <DistributorPriceQuote>[],
        )..sort(
            (DistributorPriceQuote a, DistributorPriceQuote b) =>
                a.priceForCode(_fuelCode).compareTo(b.priceForCode(_fuelCode)),
          );

    final double? cheapest = sortedQuotes.isNotEmpty
        ? sortedQuotes.first.priceForCode(_fuelCode)
        : null;
    final double? priciest = sortedQuotes.isNotEmpty
        ? sortedQuotes.last.priceForCode(_fuelCode)
        : null;
    final double fullTankDiff = (cheapest != null && priciest != null)
        ? (priciest - cheapest) * tankCap
        : 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 88),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: DropdownButtonFormField<TurkishCityOption>(
                        initialValue: _selectedCity,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Şehir',
                          prefixIcon:
                              Icon(Icons.location_on_outlined, size: 19),
                        ),
                        items: RegionalFuelPricesService.supportedCities
                            .map(
                              (TurkishCityOption c) =>
                                  DropdownMenuItem<TurkishCityOption>(
                                value: c,
                                child: Text(
                                  c.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(growable: false),
                        onChanged: (TurkishCityOption? next) {
                          if (next == null) return;
                          setState(() => _selectedCity = next);
                          _loadPrices();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: 'Canlı API Anahtarı',
                      onPressed: _openApiKeyDialog,
                      icon: Icon(
                        Icons.vpn_key_outlined,
                        size: 18,
                        color: (_feed?.isLiveApi ?? false)
                            ? t.positive
                            : t.subInk,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                KontakTrackTabs<String>(
                  selected: _fuelCode,
                  onChanged: (String next) => setState(() => _fuelCode = next),
                  options: const <KontakTabOption<String>>[
                    KontakTabOption<String>(value: 'diesel', label: 'Motorin'),
                    KontakTabOption<String>(value: 'gasoline', label: 'Benzin'),
                    KontakTabOption<String>(value: 'lpg', label: 'LPG'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...<Widget>[
          if (fullTankDiff > 0.01)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: t.positiveBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: t.positive.withValues(alpha: 0.28),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    '1 Depo (${TrFormatters.liters(tankCap)}) Avantajı',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: t.positive,
                    ),
                  ),
                  Text(
                    TrFormatters.currency(fullTankDiff),
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: t.positive,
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
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isBest ? t.positive : t.muted,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          '${index + 1}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            color: isBest ? Colors.white : t.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              q.brandName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                                color: t.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: <Widget>[
                                if (isBest) ...<Widget>[
                                  Text(
                                    'EN UYGUN • ',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: t.positive,
                                    ),
                                  ),
                                ],
                                Flexible(
                                  child: Text(
                                    'Depo: ${TrFormatters.currency(unitVal * tankCap)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: t.subInk,
                                      fontFeatures: AppTheme.tabularNums,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        TrFormatters.unitPrice(unitVal),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: isBest ? t.positive : t.ink,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                    ],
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
      return KontakEmptyState(
        icon: Icons.import_export_rounded,
        title: 'Araç Seçilmedi',
        subtitle: 'Yedekleme ve Excel çıktısı için önce araç ekleyin.',
        actionLabel: 'Araç Ekle',
        onAction: () => showAddVehicleSheet(context),
      );
    }

    final KontakTokens t = KontakTokens.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 88),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Dışa Aktar',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: t.ink,
                  ),
                ),
                const SizedBox(height: 12),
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
                          'kontak_rapor_${vehicle.plate.replaceAll(' ', '_')}.csv',
                      content: csv,
                      includeUtf8Bom: true,
                    );
                    if (!context.mounted) return;
                    setState(() => _lastSavedFilePath = path);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Excel CSV kaydedildi ve panoya kopyalandı.',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.table_view_outlined, size: 18),
                  label: const Text('Excel (CSV) İndir & Kopyala'),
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
                          'kontak_yedek_${vehicle.plate.replaceAll(' ', '_')}.json',
                      content: json,
                    );
                    if (!context.mounted) return;
                    setState(() => _lastSavedFilePath = path);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('JSON yedeği kaydedildi ve kopyalandı.'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.backup_outlined, size: 18),
                  label: const Text('Tam JSON Yedeği Al'),
                ),
                if (_lastSavedFilePath != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    _lastSavedFilePath!,
                    style: TextStyle(fontSize: 11, color: t.positive),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'CSV İçe Aktar',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: t.ink,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _csvImportCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: '2026-12-01;142300;45,00;46,50;2092,50;Opet',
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
                          content: Text('$count kayıt içe aktarıldı.'),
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
                  label: const Text('Kayıtları Aktar'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CompactKpiTile extends StatelessWidget {
  const _CompactKpiTile({
    required this.label,
    required this.value,
    this.accentColor,
  });

  final String label;
  final String value;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: t.subInk,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: accentColor ?? t.ink,
                  fontFeatures: AppTheme.tabularNums,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2.5),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: t.subInk),
        ),
      ],
    );
  }
}

class _MonthlyCostBarChartPainter extends CustomPainter {
  _MonthlyCostBarChartPainter({
    required this.buckets,
    required this.labelColor,
    required this.gridColor,
    required this.fuelBarColor,
    required this.expenseBarColor,
  });

  final List<MonthlyCostBucket> buckets;
  final Color labelColor;
  final Color gridColor;
  final Color fuelBarColor;
  final Color expenseBarColor;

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
    final double baseBottom = topLabelPad + chartHeight;

    final Paint gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.9;

    // 3 yatay referans çizgisi (gerçek finans/otomotiv grafiği netliği)
    for (final double ratio in <double>[0.0, 0.5, 1.0]) {
      final double y = topLabelPad + (chartHeight * ratio);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final Paint fuelPaint = Paint()..color = fuelBarColor;
    final Paint expPaint = Paint()..color = expenseBarColor;

    for (int i = 0; i < buckets.length; i++) {
      final MonthlyCostBucket b = buckets[i];
      final double centerX = (i * slotWidth) + (slotWidth / 2);
      final double barWidth = math.min(22, slotWidth * 0.44);

      final double fuelH = (b.fuelCost / maxVal) * chartHeight;
      final double expH = (b.expenseCost / maxVal) * chartHeight;

      if (fuelH > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              centerX - barWidth / 2,
              baseBottom - fuelH,
              barWidth,
              fuelH,
            ),
            const Radius.circular(3.5),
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
            const Radius.circular(3.5),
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
              color: labelColor.withValues(alpha: 0.8),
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
            color: labelColor.withValues(alpha: 0.65),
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
    required this.gridColor,
    required this.lineColor,
    required this.avgColor,
    this.average,
  });

  final List<ConsumptionTrendPoint> points;
  final double? average;
  final Color labelColor;
  final Color gridColor;
  final Color lineColor;
  final Color avgColor;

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

    final Paint gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8;
    canvas.drawLine(
      Offset(0, topPad + h),
      Offset(size.width, topPad + h),
      gridPaint,
    );

    double yFor(double v) {
      final double norm = (v - minV) / (maxV - minV);
      return topPad + h - (norm * h);
    }

    if (average != null && average! >= minV && average! <= maxV) {
      final double avgY = yFor(average!);
      final Paint avgPaint = Paint()
        ..color = avgColor.withValues(alpha: 0.45)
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
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.3;
    canvas.drawPath(path, linePaint);

    final Paint dotPaint = Paint()..color = lineColor;
    for (int i = 0; i < coords.length; i++) {
      final Offset c = coords[i];
      canvas.drawCircle(c, 3.8, dotPaint);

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
          math.max(0, c.dy - 15),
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
