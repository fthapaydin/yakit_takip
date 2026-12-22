import '../entities/expense_and_reminder.dart';
import '../entities/fuel_entry.dart';
import '../entities/vehicle.dart';
import 'fuel_analysis_engine.dart';

/// V8 — Muhasebe & Filo PDF raporu için dönem bazlı, plaka satırlı veri modeli.
/// Saf Dart: PDF çizimi (`PdfReportService`) bu modeli yalnızca biçimlendirir.

class ReportPeriod {
  const ReportPeriod({required this.from, required this.to});

  /// Bu ayın başından bugüne.
  factory ReportPeriod.thisMonth(DateTime now) =>
      ReportPeriod(from: DateTime(now.year, now.month), to: now);

  /// Geçen takvim ayı (muhasebe kapanışı için en sık kullanılan).
  factory ReportPeriod.lastMonth(DateTime now) {
    final DateTime start = DateTime(now.year, now.month - 1);
    final DateTime end = DateTime(
      now.year,
      now.month,
    ).subtract(const Duration(milliseconds: 1));
    return ReportPeriod(from: start, to: end);
  }

  factory ReportPeriod.yearToDate(DateTime now) =>
      ReportPeriod(from: DateTime(now.year), to: now);

  final DateTime from;
  final DateTime to;

  bool contains(DateTime t) => !t.isBefore(from) && !t.isAfter(to);
}

class VehicleReportInput {
  const VehicleReportInput({
    required this.vehicle,
    required this.entries,
    this.expenses = const <VehicleExpense>[],
  });

  final Vehicle vehicle;

  /// Aracın TÜM kayıtları: dönem başındaki mesafe farkı doğru hesaplansın diye
  /// dönem öncesi son kayıt da analize dahil edilir.
  final List<FuelEntry> entries;
  final List<VehicleExpense> expenses;
}

class VehicleReportRow {
  const VehicleReportRow({
    required this.vehicle,
    required this.fillCount,
    required this.distanceKm,
    required this.liters,
    required this.fuelCost,
    required this.uttsCost,
    required this.expenseCost,
    this.consumptionPer100Km,
  });

  final Vehicle vehicle;
  final int fillCount;
  final int distanceKm;
  final double liters;
  final double fuelCost;
  final double uttsCost;
  final double expenseCost;
  final double? consumptionPer100Km;

  /// %20 KDV dahil tutardan KDV hariç matrah ve indirilebilir KDV (yalnızca UTTS fişleri).
  double get uttsNetBase => FleetReportBuilder.netOfVat(uttsCost);
  double get uttsVat => uttsCost - uttsNetBase;
  double get totalCost => fuelCost + expenseCost;
  double? get costPerKm => distanceKm > 0 ? totalCost / distanceKm : null;
}

class FuelReportLine {
  const FuelReportLine({required this.plate, required this.analyzed});

  final String plate;
  final AnalyzedFuelEntry analyzed;
}

class FleetReportData {
  const FleetReportData({
    required this.period,
    required this.generatedAt,
    required this.rows,
    required this.lines,
    required this.ownerName,
  });

  final ReportPeriod period;
  final DateTime generatedAt;
  final List<VehicleReportRow> rows;
  final List<FuelReportLine> lines;
  final String ownerName;

  int get totalDistanceKm =>
      rows.fold<int>(0, (int s, VehicleReportRow r) => s + r.distanceKm);
  double get totalLiters =>
      rows.fold<double>(0, (double s, VehicleReportRow r) => s + r.liters);
  double get totalFuelCost =>
      rows.fold<double>(0, (double s, VehicleReportRow r) => s + r.fuelCost);
  double get totalUttsCost =>
      rows.fold<double>(0, (double s, VehicleReportRow r) => s + r.uttsCost);
  double get totalUttsNetBase => FleetReportBuilder.netOfVat(totalUttsCost);
  double get totalUttsVat => totalUttsCost - totalUttsNetBase;
  double get totalExpenseCost =>
      rows.fold<double>(0, (double s, VehicleReportRow r) => s + r.expenseCost);
  double get grandTotal => totalFuelCost + totalExpenseCost;
  double? get costPerKm =>
      totalDistanceKm > 0 ? grandTotal / totalDistanceKm : null;
  bool get isEmpty => rows.every(
    (VehicleReportRow r) => r.fillCount == 0 && r.expenseCost == 0,
  );
}

class FleetReportBuilder {
  const FleetReportBuilder._();

  static const double vatRate = 0.20;

  static double netOfVat(double grossWithVat) => grossWithVat / (1 + vatRate);

  static FleetReportData build({
    required List<VehicleReportInput> vehicles,
    required ReportPeriod period,
    required String ownerName,
    DateTime? generatedAt,
  }) {
    final List<VehicleReportRow> rows = <VehicleReportRow>[];
    final List<FuelReportLine> lines = <FuelReportLine>[];

    for (final VehicleReportInput input in vehicles) {
      final List<AnalyzedFuelEntry> analyzed =
          FuelAnalysisEngine.analyzeEntries(
            input.entries,
            vehicleTankCapacityLiters: input.vehicle.tankCapacityLiters,
          );
      final List<AnalyzedFuelEntry> inPeriod = analyzed
          .where((AnalyzedFuelEntry a) => period.contains(a.entry.recordedAt))
          .toList(growable: false);

      int distance = 0;
      double liters = 0;
      double litersWithDistance = 0;
      double fuelCost = 0;
      double utts = 0;
      for (final AnalyzedFuelEntry a in inPeriod) {
        liters += a.entry.liters;
        fuelCost += a.entry.totalCost;
        if (a.entry.isUttsVerified) utts += a.entry.totalCost;
        // Aracın ilk (taban) kaydı mesafe üretmez; dönem öncesi kayıt varsa
        // dönemdeki ilk dolumun mesafesi doğru şekilde hesaba katılır.
        final int? d = a.distanceDeltaKm;
        if (!a.isBaseline && d != null && d > 0) {
          distance += d;
          litersWithDistance += a.entry.liters;
        }
      }
      final double expenseCost = input.expenses
          .where((VehicleExpense e) => period.contains(e.recordedAt))
          .fold<double>(0, (double s, VehicleExpense e) => s + e.amount);

      rows.add(
        VehicleReportRow(
          vehicle: input.vehicle,
          fillCount: inPeriod.length,
          distanceKm: distance,
          liters: liters,
          fuelCost: fuelCost,
          uttsCost: utts,
          expenseCost: expenseCost,
          consumptionPer100Km: distance > 0
              ? litersWithDistance / distance * 100
              : null,
        ),
      );
      lines.addAll(
        inPeriod.map(
          (AnalyzedFuelEntry a) =>
              FuelReportLine(plate: input.vehicle.plate, analyzed: a),
        ),
      );
    }

    rows.sort(
      (VehicleReportRow a, VehicleReportRow b) =>
          b.totalCost.compareTo(a.totalCost),
    );
    lines.sort(
      (FuelReportLine a, FuelReportLine b) =>
          a.analyzed.entry.recordedAt.compareTo(b.analyzed.entry.recordedAt),
    );

    return FleetReportData(
      period: period,
      generatedAt: generatedAt ?? DateTime.now(),
      rows: rows,
      lines: lines,
      ownerName: ownerName,
    );
  }
}
