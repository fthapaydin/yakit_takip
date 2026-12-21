import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/formatters/tr_formatters.dart';
import '../entities/expense_and_reminder.dart';
import '../entities/fuel_entry.dart';
import '../entities/vehicle.dart';

class MonthlyCostBucket {
  const MonthlyCostBucket({
    required this.year,
    required this.month,
    required this.label,
    required this.fuelCost,
    required this.expenseCost,
    required this.liters,
  });

  final int year;
  final int month;
  final String label;
  final double fuelCost;
  final double expenseCost;
  final double liters;

  double get totalCost => fuelCost + expenseCost;
}

class ConsumptionTrendPoint {
  const ConsumptionTrendPoint({
    required this.dateLabel,
    required this.odometerKm,
    required this.consumptionPer100Km,
    required this.unitPrice,
  });

  final String dateLabel;
  final int odometerKm;
  final double consumptionPer100Km;
  final double unitPrice;
}

class StationPerformanceSummary {
  const StationPerformanceSummary({
    required this.stationName,
    required this.fillCount,
    required this.totalLiters,
    required this.averageUnitPrice,
    this.averageConsumptionPer100Km,
  });

  final String stationName;
  final int fillCount;
  final double totalLiters;
  final double averageUnitPrice;
  final double? averageConsumptionPer100Km;
}

class DriverPerformanceSummary {
  const DriverPerformanceSummary({
    required this.driverLabel,
    required this.fillCount,
    required this.totalDistanceKm,
    required this.totalLiters,
    required this.totalCost,
    this.averageConsumptionPer100Km,
  });

  final String driverLabel;
  final int fillCount;
  final int totalDistanceKm;
  final double totalLiters;
  final double totalCost;
  final double? averageConsumptionPer100Km;
}

class ImportedFuelRow {
  const ImportedFuelRow({
    required this.recordedAt,
    required this.odometerKm,
    required this.liters,
    required this.pricePerLiter,
    required this.totalCost,
    this.stationName,
  });

  final DateTime recordedAt;
  final int odometerKm;
  final double liters;
  final double pricePerLiter;
  final double totalCost;
  final String? stationName;
}

class AnalyticsAndExportService {
  const AnalyticsAndExportService._();

  static const List<String> _shortMonths = <String>[
    'Oca',
    'Şub',
    'Mar',
    'Nis',
    'May',
    'Haz',
    'Tem',
    'Ağu',
    'Eyl',
    'Eki',
    'Kas',
    'Ara',
  ];

  static List<MonthlyCostBucket> buildLast6MonthsBuckets({
    required List<FuelEntry> entries,
    required List<VehicleExpense> expenses,
    DateTime? nowOverride,
  }) {
    final DateTime now = nowOverride ?? DateTime.now();
    final List<MonthlyCostBucket> buckets = <MonthlyCostBucket>[];

    for (int offset = 5; offset >= 0; offset--) {
      final DateTime target = DateTime(now.year, now.month - offset, 1);
      final int y = target.year;
      final int m = target.month;

      double fuelSum = 0;
      double litersSum = 0;
      for (final FuelEntry e in entries) {
        if (e.recordedAt.year == y && e.recordedAt.month == m) {
          fuelSum += e.totalCost;
          litersSum += e.liters;
        }
      }

      double expSum = 0;
      for (final VehicleExpense ex in expenses) {
        if (ex.recordedAt.year == y && ex.recordedAt.month == m) {
          expSum += ex.amount;
        }
      }

      buckets.add(
        MonthlyCostBucket(
          year: y,
          month: m,
          label: '${_shortMonths[m - 1]} ${y % 100}',
          fuelCost: fuelSum,
          expenseCost: expSum,
          liters: litersSum,
        ),
      );
    }
    return buckets;
  }

  static List<ConsumptionTrendPoint> buildConsumptionTrend(
    List<AnalyzedFuelEntry> analyzed,
  ) {
    final List<ConsumptionTrendPoint> points = <ConsumptionTrendPoint>[];
    for (final AnalyzedFuelEntry a in analyzed) {
      if (!a.isBaseline && a.consumptionPer100Km != null) {
        points.add(
          ConsumptionTrendPoint(
            dateLabel:
                '${a.entry.recordedAt.day.toString().padLeft(2, '0')} ${_shortMonths[a.entry.recordedAt.month - 1]}',
            odometerKm: a.entry.odometerKm,
            consumptionPer100Km: a.consumptionPer100Km!,
            unitPrice: a.entry.pricePerLiter,
          ),
        );
      }
    }
    return points.length > 10
        ? points.sublist(points.length - 10)
        : points;
  }

  static List<StationPerformanceSummary> buildStationRankings(
    List<AnalyzedFuelEntry> analyzed,
  ) {
    final Map<String, List<AnalyzedFuelEntry>> grouped =
        <String, List<AnalyzedFuelEntry>>{};

    for (final AnalyzedFuelEntry item in analyzed) {
      final String? raw = item.entry.stationName?.trim();
      if (raw == null || raw.isEmpty) continue;
      grouped.putIfAbsent(raw, () => <AnalyzedFuelEntry>[]).add(item);
    }

    final List<StationPerformanceSummary> result =
        <StationPerformanceSummary>[];
    for (final MapEntry<String, List<AnalyzedFuelEntry>> kv
        in grouped.entries) {
      double liters = 0;
      double weightedPrice = 0;
      double consSum = 0;
      int consCount = 0;

      for (final AnalyzedFuelEntry a in kv.value) {
        liters += a.entry.liters;
        weightedPrice += a.entry.pricePerLiter * a.entry.liters;
        if (!a.isBaseline && a.consumptionPer100Km != null) {
          consSum += a.consumptionPer100Km!;
          consCount++;
        }
      }

      result.add(
        StationPerformanceSummary(
          stationName: kv.key,
          fillCount: kv.value.length,
          totalLiters: liters,
          averageUnitPrice: liters > 0 ? (weightedPrice / liters) : 0,
          averageConsumptionPer100Km:
              consCount > 0 ? (consSum / consCount) : null,
        ),
      );
    }

    result.sort((StationPerformanceSummary a, StationPerformanceSummary b) {
      if (a.averageConsumptionPer100Km != null &&
          b.averageConsumptionPer100Km != null) {
        return a.averageConsumptionPer100Km!
            .compareTo(b.averageConsumptionPer100Km!);
      }
      return a.averageUnitPrice.compareTo(b.averageUnitPrice);
    });
    return result;
  }

  static List<DriverPerformanceSummary> buildDriverRankings(
    List<AnalyzedFuelEntry> analyzed,
  ) {
    final Map<String, List<AnalyzedFuelEntry>> grouped =
        <String, List<AnalyzedFuelEntry>>{};

    for (final AnalyzedFuelEntry a in analyzed) {
      final String label = (a.entry.driverName != null &&
              a.entry.driverName!.trim().isNotEmpty)
          ? a.entry.driverName!.trim()
          : 'Şahsi (Kendim)';
      grouped.putIfAbsent(label, () => <AnalyzedFuelEntry>[]).add(a);
    }

    final List<DriverPerformanceSummary> out = <DriverPerformanceSummary>[];
    for (final MapEntry<String, List<AnalyzedFuelEntry>> kv
        in grouped.entries) {
      int dist = 0;
      double liters = 0;
      double cost = 0;
      double litersWithDistance = 0;

      for (final AnalyzedFuelEntry a in kv.value) {
        liters += a.entry.liters;
        cost += a.entry.totalCost;
        if (!a.isBaseline && (a.distanceDeltaKm ?? 0) > 0) {
          dist += a.distanceDeltaKm!;
          litersWithDistance += a.entry.liters;
        }
      }

      out.add(
        DriverPerformanceSummary(
          driverLabel: kv.key,
          fillCount: kv.value.length,
          totalDistanceKm: dist,
          totalLiters: liters,
          totalCost: cost,
          averageConsumptionPer100Km:
              dist > 0 ? (litersWithDistance / dist) * 100.0 : null,
        ),
      );
    }

    out.sort(
      (DriverPerformanceSummary a, DriverPerformanceSummary b) =>
          b.totalDistanceKm.compareTo(a.totalDistanceKm),
    );
    return out;
  }

  /// Türkiye Excel standardına uygun (UTF-8 ve ';' noktalı virgül ayraçlı) CSV raporu üretir.
  static String buildTurkishCsv({
    required Vehicle vehicle,
    required List<AnalyzedFuelEntry> analyzedEntries,
    required List<VehicleExpense> expenses,
  }) {
    final StringBuffer sb = StringBuffer();
    sb.writeln(
      'Kayıt Türü;Tarih;Plaka;Sürücü;Kadran (km);Yapılan Yol (km);Sürüş Koşulu;UTTS Fişi;Yakıt Alt Türü;Miktar (${vehicle.fuelType.unitSymbol});Birim Fiyat (TL);Toplam Tutar (TL);KDV Hariç Matrah (TL);%20 KDV (TL);Ort. Tüketim (${vehicle.fuelType.unitSymbol}/100km);KM Maliyeti (TL/km);Anomali / Denetim;İstasyon / Kategori;Not',
    );

    for (final AnalyzedFuelEntry a in analyzedEntries) {
      final FuelEntry e = a.entry;
      final double netBase = e.totalCost / 1.20;
      final double vat20 = e.totalCost - netBase;
      final String anomalySummary = a.anomalies.isEmpty
          ? 'Temiz'
          : a.anomalies.map((FuelAnomalyFlag f) => f.title).join(' | ');
      sb.writeln(
        <String>[
          'Yakıt Alımı',
          TrFormatters.dateTime(e.recordedAt),
          _csvSafe(vehicle.plate),
          _csvSafe(e.driverName ?? 'Şahsi'),
          TrFormatters.integer(e.odometerKm),
          a.distanceDeltaKm != null
              ? TrFormatters.integer(a.distanceDeltaKm!)
              : '-',
          e.drivingCondition.label,
          e.isUttsVerified ? 'Evet (UTTS)' : 'Hayır',
          _csvSafe(e.fuelSubTypeLabel ?? vehicle.fuelType.label),
          TrFormatters.decimal(e.liters),
          TrFormatters.decimal(e.pricePerLiter),
          TrFormatters.decimal(e.totalCost),
          TrFormatters.decimal(netBase),
          TrFormatters.decimal(vat20),
          a.consumptionPer100Km != null
              ? TrFormatters.decimal(a.consumptionPer100Km!)
              : '-',
          a.costPerKm != null ? TrFormatters.decimal(a.costPerKm!) : '-',
          _csvSafe(anomalySummary),
          _csvSafe(e.stationName ?? ''),
          _csvSafe(e.notes ?? ''),
        ].join(';'),
      );
    }

    for (final VehicleExpense ex in expenses) {
      sb.writeln(
        <String>[
          'Masraf / Bakım',
          TrFormatters.dateTime(ex.recordedAt),
          _csvSafe(vehicle.plate),
          '-',
          ex.odometerKm != null ? TrFormatters.integer(ex.odometerKm!) : '-',
          '-',
          '-',
          '-',
          '-',
          TrFormatters.decimal(ex.amount),
          '-',
          '-',
          _csvSafe('${ex.category.label} - ${ex.title}'),
          _csvSafe(ex.notes ?? ''),
        ].join(';'),
      );
    }

    return sb.toString();
  }

  static Future<String> saveExportFile({
    required String fileName,
    required String content,
    bool includeUtf8Bom = false,
  }) async {
    final Directory docs = await getApplicationDocumentsDirectory();
    final Directory exportDir = Directory(p.join(docs.path, 'exports'));
    if (!exportDir.existsSync()) {
      await exportDir.create(recursive: true);
    }
    final File file = File(p.join(exportDir.path, fileName));
    final List<int> bytes = <int>[
      if (includeUtf8Bom) ...<int>[0xEF, 0xBB, 0xBF],
      ...utf8.encode(content),
    ];
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  static String buildFullBackupJson({
    required Vehicle vehicle,
    required List<FuelEntry> entries,
    required List<VehicleExpense> expenses,
    required List<ServiceReminder> reminders,
  }) {
    final Map<String, Object?> payload = <String, Object?>{
      'schemaVersion': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'vehicle': vehicle.toJson(),
      'fuelEntries':
          entries.map((FuelEntry e) => e.toJson()).toList(growable: false),
      'expenses': expenses
          .map((VehicleExpense e) => e.toJson())
          .toList(growable: false),
      'reminders': reminders
          .map((ServiceReminder r) => r.toJson())
          .toList(growable: false),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Dış CSV metninden (örn. "2026-12-01;142300;45,00;46,50;2092,50;Opet"
  /// veya virgül ayraçlı Fuelio/Drivvo formatı) yakıt satırlarını ayrıştırır.
  static List<ImportedFuelRow> parseExternalCsv(String rawCsv) {
    final List<String> lines = rawCsv
        .split(RegExp(r'[\r\n]+'))
        .map((String l) => l.trim())
        .where((String l) => l.isNotEmpty)
        .toList(growable: false);

    final List<ImportedFuelRow> rows = <ImportedFuelRow>[];
    for (final String line in lines) {
      final bool semicolon = line.contains(';');
      final List<String> cols = (semicolon ? line.split(';') : line.split(','))
          .map((String c) => c.replaceAll('"', '').trim())
          .toList(growable: false);

      if (cols.length < 4) continue;

      // Başlık satırını atla
      if (cols[0].toLowerCase().contains('tarih') ||
          cols[0].toLowerCase().contains('date') ||
          cols[0].toLowerCase().contains('kayıt')) {
        continue;
      }

      DateTime? dt = DateTime.tryParse(cols[0]);
      if (dt == null) {
        // GG.AA.YYYY formatı kontrolü
        final RegExpMatch? trDate =
            RegExp(r'^(\d{1,2})[./-](\d{1,2})[./-](\d{4})').firstMatch(cols[0]);
        if (trDate != null) {
          dt = DateTime(
            int.parse(trDate.group(3)!),
            int.parse(trDate.group(2)!),
            int.parse(trDate.group(1)!),
            12,
          );
        }
      }
      if (dt == null) continue;

      final int? km = TrFormatters.parseInteger(cols[1]);
      final double? liters = TrFormatters.parseDecimal(cols[2]);
      final double? price = TrFormatters.parseDecimal(cols[3]);
      if (km == null || liters == null || price == null) continue;
      if (km <= 0 || liters < 0.5 || price < 1.0) continue;

      final double total = cols.length >= 5
          ? (TrFormatters.parseDecimal(cols[4]) ?? (liters * price))
          : (liters * price);
      final String? station =
          (cols.length >= 6 && cols[5].isNotEmpty) ? cols[5] : null;

      rows.add(
        ImportedFuelRow(
          recordedAt: dt,
          odometerKm: km,
          liters: liters,
          pricePerLiter: price,
          totalCost: total,
          stationName: station,
        ),
      );
    }

    rows.sort(
      (ImportedFuelRow a, ImportedFuelRow b) =>
          a.recordedAt.compareTo(b.recordedAt),
    );
    return rows;
  }

  static String _csvSafe(String input) {
    return input.replaceAll(';', ',').replaceAll('\n', ' ').trim();
  }
}
