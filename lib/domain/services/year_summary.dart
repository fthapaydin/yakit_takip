import '../../core/formatters/tr_formatters.dart';
import '../../core/l10n/l10n.dart';
import '../entities/expense_and_reminder.dart';
import '../entities/fuel_entry.dart';
import '../entities/vehicle.dart';
import 'fuel_analysis_engine.dart';

/// Bir aracın takvim yılı (spec 23 §4). Paylaşılan görselde plaka, not ve
/// sürücü adı bulunmaz; bu yüzden modelde de yoktur.
class YearSummary {
  const YearSummary({
    required this.year,
    required this.vehicleName,
    required this.unit,
    required this.distanceKm,
    required this.fills,
    required this.liters,
    required this.fuelCost,
    required this.expenseCost,
    required this.consumption,
    required this.topMonth,
    required this.topMonthCost,
    required this.topStation,
    required this.topStationFills,
  });

  final int year;
  final String vehicleName;
  final String unit;
  final int distanceKm;
  final int fills;
  final double liters;
  final double fuelCost;
  final double expenseCost;
  final double? consumption;
  final int topMonth;
  final double topMonthCost;
  final String? topStation;
  final int topStationFills;

  double get totalCost => fuelCost + expenseCost;
  double? get costPerKm => distanceKm > 0 ? totalCost / distanceKm : null;

  /// Kaydı olan yıllar, yeniden eskiye.
  static List<int> years({
    required List<FuelEntry> entries,
    required List<VehicleExpense> expenses,
  }) => <int>{
    for (final FuelEntry e in entries) e.recordedAt.year,
    for (final VehicleExpense e in expenses) e.recordedAt.year,
  }.toList()..sort((int a, int b) => b.compareTo(a));

  static YearSummary? build({
    required Vehicle vehicle,
    required List<FuelEntry> entries,
    required List<VehicleExpense> expenses,
    required int year,
  }) {
    final List<AnalyzedFuelEntry> mine = <AnalyzedFuelEntry>[
      for (final AnalyzedFuelEntry a in FuelAnalysisEngine.analyzeEntries(
        entries,
        vehicleTankCapacityLiters: vehicle.tankCapacityLiters,
      ))
        if (a.entry.recordedAt.year == year) a,
    ];
    final List<VehicleExpense> spent = <VehicleExpense>[
      for (final VehicleExpense e in expenses)
        if (e.recordedAt.year == year) e,
    ];
    if (mine.isEmpty && spent.isEmpty) return null;

    final List<double> months = List<double>.filled(12, 0);
    // Yazımı farklı girilmiş aynı istasyon tek sayılır, son yazılışı görünür
    final Map<String, (String, int)> stations = <String, (String, int)>{};
    double liters = 0;
    double fuelCost = 0;
    for (final AnalyzedFuelEntry a in mine) {
      final FuelEntry e = a.entry;
      liters += e.liters;
      fuelCost += e.totalCost;
      months[e.recordedAt.month - 1] += e.totalCost;
      final String name = e.stationName?.trim() ?? '';
      if (name.isNotEmpty) {
        final String key = TrFormatters.searchKey(name);
        stations[key] = (name, (stations[key]?.$2 ?? 0) + 1);
      }
    }
    double expenseCost = 0;
    for (final VehicleExpense e in spent) {
      expenseCost += e.amount;
      months[e.recordedAt.month - 1] += e.amount;
    }
    int top = 0;
    for (int m = 1; m < 12; m++) {
      if (months[m] > months[top]) top = m;
    }
    (String, int)? station;
    for (final (String, int) s in stations.values) {
      if (station == null || s.$2 > station.$2) station = s;
    }
    return YearSummary(
      year: year,
      vehicleName: vehicle.name,
      unit: vehicle.fuelType.unitSymbol,
      distanceKm: _distance(entries, year),
      fills: mine.length,
      liters: liters,
      fuelCost: fuelCost,
      expenseCost: expenseCost,
      // LPG ve benzin aynı ortalamada toplanamaz
      consumption: vehicle.fuelType.isDualFuel
          ? null
          : FuelAnalysisEngine.measuredAverage(mine)?.per100Km,
      topMonth: top + 1,
      topMonthCost: months[top],
      topStation: station?.$1,
      topStationFills: station?.$2 ?? 0,
    );
  }

  /// Aradan bundan uzun süre geçtiyse yol iki yıla ait sayılmaz.
  static const int _maxGapDays = 60;

  /// Yılın son sayacı eksi önceki yılın son sayacı. Önceki kayıt yoksa veya
  /// çok eskiyse yılın ilk sayacından başlanır.
  static int _distance(List<FuelEntry> entries, int year) {
    FuelEntry? before;
    int? start;
    int? end;
    for (final FuelEntry e in FuelAnalysisEngine.sortChronologically(entries)) {
      if (e.recordedAt.year > year) break;
      if (e.recordedAt.year < year) {
        before = e;
      } else {
        final FuelEntry? b = before;
        start ??=
            b != null &&
                e.recordedAt.difference(b.recordedAt).inDays <= _maxGapDays
            ? b.odometerKm
            : e.odometerKm;
        end = e.odometerKm;
      }
    }
    return end == null || end <= start! ? 0 : end - start;
  }

  /// Ekranda ve görselde aynı sırayla yazılan satırlar.
  List<(String, String)> get lines => <(String, String)>[
    if (fuelCost > 0) (tr('Yakıt'), TrFormatters.currency(fuelCost)),
    if (expenseCost > 0)
      (tr('Bakım ve gider'), TrFormatters.currency(expenseCost)),
    if (consumption != null)
      (tr('Ortalama tüketim'), TrFormatters.per100(consumption!, unit: unit)),
    if (costPerKm != null)
      (tr('Km maliyeti'), TrFormatters.costPerKm(costPerKm!)),
    (
      tr('En pahalı ay'),
      '${TrFormatters.monthYear(DateTime(year, topMonth)).split(' ').first}, '
          '${TrFormatters.currency(topMonthCost)}',
    ),
    if (fills > 0)
      (
        tr('Dolum'),
        '${TrFormatters.integer(fills)}, '
            '${TrFormatters.liters(liters, unit: unit)}',
      ),
    if (topStation != null && topStationFills > 1)
      (tr('En çok gidilen istasyon'), topStation!),
  ];
}
