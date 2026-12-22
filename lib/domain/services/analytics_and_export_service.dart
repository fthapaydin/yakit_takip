import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/l10n/l10n.dart';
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
    this.isFullTank = true,
    this.stationName,
  });

  final DateTime recordedAt;
  final int odometerKm;
  final double liters;
  final double pricePerLiter;
  final double totalCost;
  final bool isFullTank;
  final String? stationName;
}

/// V10 — CSV içe aktarma sonucu: okunan satırlar + atlanan satır sayısı.
class CsvImportParseResult {
  const CsvImportParseResult({
    required this.rows,
    required this.skippedLines,
    required this.detectedFormat,
  });

  final List<ImportedFuelRow> rows;
  final int skippedLines;

  /// 'fuelio', 'header' (başlık eşlemeli) veya 'legacy' (sabit sıra).
  final String detectedFormat;
}

class AnalyticsAndExportService {
  const AnalyticsAndExportService._();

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
          label: '${TrFormatters.shortMonth(target)} ${y % 100}',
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
                '${a.entry.recordedAt.day.toString().padLeft(2, '0')} ${TrFormatters.shortMonth(a.entry.recordedAt)}',
            odometerKm: a.entry.odometerKm,
            consumptionPer100Km: a.consumptionPer100Km!,
            unitPrice: a.entry.pricePerLiter,
          ),
        );
      }
    }
    return points.length > 10 ? points.sublist(points.length - 10) : points;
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
          averageConsumptionPer100Km: consCount > 0
              ? (consSum / consCount)
              : null,
        ),
      );
    }

    result.sort((StationPerformanceSummary a, StationPerformanceSummary b) {
      if (a.averageConsumptionPer100Km != null &&
          b.averageConsumptionPer100Km != null) {
        return a.averageConsumptionPer100Km!.compareTo(
          b.averageConsumptionPer100Km!,
        );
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
      final String label =
          (a.entry.driverName != null && a.entry.driverName!.trim().isNotEmpty)
          ? a.entry.driverName!.trim()
          : tr('Şahsi (Kendim)');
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
          averageConsumptionPer100Km: dist > 0
              ? (litersWithDistance / dist) * 100.0
              : null,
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
  static String buildCsv({
    required Vehicle vehicle,
    required List<AnalyzedFuelEntry> analyzedEntries,
    required List<VehicleExpense> expenses,
  }) {
    final StringBuffer sb = StringBuffer();
    sb.writeln(
      _csvRow(
        tr(
          'Kayıt Türü;Tarih;Plaka;Sürücü;Kadran (km);Yapılan Yol (km);Sürüş Koşulu;UTTS Fişi;Yakıt Alt Türü;Miktar ({0});Birim Fiyat (TL);Toplam Tutar (TL);KDV Hariç Matrah (TL);%20 KDV (TL);Ort. Tüketim ({1}/100km);KM Maliyeti (TL/km);Anomali / Denetim;İstasyon / Kategori;Not',
          <Object?>[vehicle.fuelType.unitSymbol, vehicle.fuelType.unitSymbol],
        ).split(';'),
      ),
    );

    for (final AnalyzedFuelEntry a in analyzedEntries) {
      final FuelEntry e = a.entry;
      final double netBase = e.totalCost / 1.20;
      final double vat20 = e.totalCost - netBase;
      final String anomalySummary = a.anomalies.isEmpty
          ? tr('Temiz')
          : a.anomalies.map((FuelAnomalyFlag f) => f.title).join(' | ');
      sb.writeln(
        <String>[
          tr('Yakıt Alımı'),
          _csvDate(e.recordedAt),
          _csvSafe(vehicle.plate),
          _csvSafe(e.driverName ?? tr('Şahsi')),
          _csvInteger(e.odometerKm),
          a.distanceDeltaKm != null ? _csvInteger(a.distanceDeltaKm!) : '-',
          e.drivingCondition.label,
          e.isUttsVerified ? tr('Evet (UTTS)') : tr('Hayır'),
          _csvSafe(e.fuelSubTypeLabel ?? vehicle.fuelType.label),
          _csvNumber(e.liters),
          _csvNumber(e.pricePerLiter),
          _csvNumber(e.totalCost),
          _csvNumber(netBase),
          _csvNumber(vat20),
          a.consumptionPer100Km != null
              ? _csvNumber(a.consumptionPer100Km!)
              : '-',
          a.costPerKm != null ? _csvNumber(a.costPerKm!) : '-',
          _csvSafe(anomalySummary),
          _csvSafe(e.stationName ?? ''),
          _csvSafe(e.notes ?? ''),
        ]._asCsvRow,
      );
    }

    for (final VehicleExpense ex in expenses) {
      // Başlıktaki 19 sütunla hizalı: tutar "Toplam Tutar" (11), kategori 17, not 18
      sb.writeln(
        <String>[
          tr('Masraf / Bakım'),
          _csvDate(ex.recordedAt),
          _csvSafe(vehicle.plate),
          '-',
          ex.odometerKm != null ? _csvInteger(ex.odometerKm!) : '-',
          '-',
          '-',
          '-',
          '-',
          '-',
          '-',
          _csvNumber(ex.amount),
          '-',
          '-',
          '-',
          '-',
          '-',
          _csvSafe('${ex.category.label} - ${ex.displayTitle}'),
          _csvSafe(ex.notes ?? ''),
        ]._asCsvRow,
      );
    }

    return sb.toString();
  }

  // Dosya aynı uygulamaya geri alınabilsin ve tabloda sayı olarak açılsın diye:
  // Türkçede "01.12.2026", "1.800,00" ve ";"; İngilizcede "2026-12-01",
  // "1800.00" ve ",".
  static bool get _english => L10n.current == AppLanguage.english;

  static String _csvDate(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    final String time = '${two(d.hour)}:${two(d.minute)}';
    return _english
        ? '${d.year}-${two(d.month)}-${two(d.day)} $time'
        : '${two(d.day)}.${two(d.month)}.${d.year} $time';
  }

  static String _csvNumber(double v) =>
      _english ? v.toStringAsFixed(2) : TrFormatters.decimal(v);

  static String _csvInteger(int v) => _english ? '$v' : TrFormatters.integer(v);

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
      'fuelEntries': entries
          .map((FuelEntry e) => e.toJson())
          .toList(growable: false),
      'expenses': expenses
          .map((VehicleExpense e) => e.toJson())
          .toList(growable: false),
      'reminders': reminders
          .map((ServiceReminder r) => r.toJson())
          .toList(growable: false),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static const int maxImportLines = 20000;

  /// Geriye uyumlu kısa yol: yalnızca satırları döner.
  static List<ImportedFuelRow> parseExternalCsv(String rawCsv) =>
      parseExternalCsvDetailed(rawCsv).rows;

  /// V10 — Dış CSV'den yakıt satırlarını ayrıştırır.
  /// - Fuelio dışa aktarımı: `## Log` bölümü okunur (Price = toplam tutar, Full 0/1).
  /// - Başlık satırı varsa sütunlar ada göre eşlenir (Drivvo/genel tablo).
  /// - Başlık yoksa eski sabit sıra: Tarih;KM;Litre;Birim Fiyat;Tutar;İstasyon.
  static CsvImportParseResult parseExternalCsvDetailed(String rawCsv) {
    final List<String> allLines = rawCsv
        .replaceAll('\ufeff', '')
        .split(RegExp(r'\r\n|\r|\n'))
        .take(maxImportLines)
        .toList(growable: false);

    // Fuelio: "## Vehicle" / "## Log" / "## Costs" bölümleri
    // Fuelio bölüm başlıkları tırnaklı da olabilir: "## Log"
    String unquote(String l) => l.replaceAll('"', '').trim();
    final bool hasSections = allLines.any(
      (String l) => unquote(l).startsWith('##'),
    );
    final List<String> lines = <String>[];
    String section = '';
    for (final String raw in allLines) {
      final String l = raw.trim();
      if (unquote(l).startsWith('##')) {
        section = unquote(l).substring(2).trim().toLowerCase();
        continue;
      }
      if (l.isEmpty) continue;
      if (hasSections && section != 'log') continue;
      lines.add(l);
    }
    if (lines.isEmpty) {
      return const CsvImportParseResult(
        rows: <ImportedFuelRow>[],
        skippedLines: 0,
        detectedFormat: 'legacy',
      );
    }

    final String delimiter = _detectDelimiter(lines.first);
    final bool dotIsDecimal = delimiter != ';';
    final _CsvColumns? mapped = _CsvColumns.fromHeader(
      _splitCsvLine(lines.first, delimiter),
    );
    final _CsvColumns cols = mapped ?? _CsvColumns.legacy;
    final Iterable<String> dataLines = mapped != null ? lines.skip(1) : lines;
    final String format = hasSections
        ? 'fuelio'
        : (mapped != null ? 'header' : 'legacy');

    final DateTime now = DateTime.now();
    final List<ImportedFuelRow> rows = <ImportedFuelRow>[];
    int skipped = 0;
    for (final String line in dataLines) {
      final List<String> c = _splitCsvLine(line, delimiter);
      String cell(int? i) => (i == null || i >= c.length) ? '' : c[i].trim();

      final DateTime? dt = _parseFlexibleDate(cell(cols.date));
      final double? kmRaw = parseFlexibleNumber(
        cell(cols.odometer),
        dotIsDecimal: dotIsDecimal,
      );
      final double? liters = parseFlexibleNumber(
        cell(cols.liters),
        dotIsDecimal: dotIsDecimal,
      );
      double? unit = parseFlexibleNumber(
        cell(cols.unitPrice),
        dotIsDecimal: dotIsDecimal,
      );
      double? total = parseFlexibleNumber(
        cell(cols.total),
        dotIsDecimal: dotIsDecimal,
      );

      if (dt == null ||
          dt.year < 1990 ||
          dt.isAfter(now.add(const Duration(days: 1))) ||
          kmRaw == null ||
          kmRaw <= 0 ||
          kmRaw > 9999999 ||
          liters == null ||
          liters < 0.5 ||
          liters > 2000) {
        skipped++;
        continue;
      }
      if ((unit == null || unit <= 0) && total != null && total > 0) {
        unit = total / liters;
      }
      if (unit == null || unit < 1.0 || unit > 500) {
        skipped++;
        continue;
      }
      if (total == null || total <= 0) total = liters * unit;

      final String fullRaw = cell(cols.full).toLowerCase();
      final bool isFull =
          fullRaw.isEmpty ||
          !<String>{
            '0',
            'false',
            'hayır',
            'hayir',
            'no',
            'kısmi',
            'partial',
          }.contains(fullRaw);
      final String station = cell(cols.station);

      rows.add(
        ImportedFuelRow(
          recordedAt: dt,
          odometerKm: kmRaw.round(),
          liters: liters,
          pricePerLiter: unit,
          totalCost: total,
          isFullTank: isFull,
          stationName: station.isEmpty
              ? null
              : (station.length > 60 ? station.substring(0, 60) : station),
        ),
      );
    }

    rows.sort(
      (ImportedFuelRow a, ImportedFuelRow b) =>
          a.recordedAt.compareTo(b.recordedAt),
    );
    return CsvImportParseResult(
      rows: rows,
      skippedLines: skipped,
      detectedFormat: format,
    );
  }

  static String _detectDelimiter(String line) {
    int count(String ch) => _splitCsvLine(line, ch).length;
    final int semi = count(';');
    final int comma = count(',');
    final int tab = count('\t');
    if (tab > semi && tab > comma) return '\t';
    return semi >= comma ? ';' : ',';
  }

  /// Tırnak duyarlı CSV satır bölücü ("45,50" tek hücre kalır, "" kaçışı desteklenir).
  static List<String> _splitCsvLine(String line, String delimiter) {
    final List<String> out = <String>[];
    final StringBuffer cur = StringBuffer();
    bool inQuotes = false;
    for (int i = 0; i < line.length; i++) {
      final String ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          cur.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == delimiter && !inQuotes) {
        out.add(cur.toString());
        cur.clear();
      } else {
        cur.write(ch);
      }
    }
    out.add(cur.toString());
    return out;
  }

  /// İçe aktarma için esnek sayı ayrıştırıcı.
  /// "2.092,50" → 2092.5 · "1,234.56" → 1234.56 · "46.859" (nokta ondalık
  /// biçimde) → 46.859 · ";" ayraçlı TR dosyada "142.300" → 142300.
  static double? parseFlexibleNumber(String raw, {required bool dotIsDecimal}) {
    String s = raw.replaceAll(RegExp(r'[^0-9.,\-]'), '');
    if (s.isEmpty || s == '-') return null;
    final int lastDot = s.lastIndexOf('.');
    final int lastComma = s.lastIndexOf(',');
    if (lastDot >= 0 && lastComma >= 0) {
      s = lastComma > lastDot
          ? s.replaceAll('.', '').replaceAll(',', '.')
          : s.replaceAll(',', '');
    } else if (lastComma >= 0) {
      s = ','.allMatches(s).length > 1
          ? s.replaceAll(',', '')
          : s.replaceAll(',', '.');
    } else if (lastDot >= 0) {
      final bool thousands =
          '.'.allMatches(s).length > 1 ||
          (!dotIsDecimal && RegExp(r'^-?\d{1,3}\.\d{3}$').hasMatch(s));
      if (thousands) s = s.replaceAll('.', '');
    }
    return double.tryParse(s);
  }

  static DateTime? _parseFlexibleDate(String raw) {
    final String v = raw.trim();
    if (v.isEmpty) return null;
    final DateTime? iso = DateTime.tryParse(v);
    if (iso != null) return iso.isUtc ? iso.toLocal() : iso;
    final RegExpMatch? m = RegExp(
      r'^(\d{1,2})[./-](\d{1,2})[./-](\d{4})(?:[ T](\d{1,2}):(\d{2}))?',
    ).firstMatch(v);
    if (m == null) return null;
    final int day = int.parse(m.group(1)!);
    final int month = int.parse(m.group(2)!);
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    return DateTime(
      int.parse(m.group(3)!),
      month,
      day,
      m.group(4) != null ? int.parse(m.group(4)!) : 12,
      m.group(5) != null ? int.parse(m.group(5)!) : 0,
    );
  }

  static String _csvSafe(String input) {
    final String flat = input
        .replaceAll('\r', ' ')
        .replaceAll('\n', ' ')
        .replaceAll('\t', ' ')
        .trim();
    // CSV/formül enjeksiyonu: = + - @ ile başlayan metin Excel'de formül olarak çalışır
    if (flat.isNotEmpty && '=+-@'.contains(flat[0])) return "'$flat";
    return flat;
  }

  static String _csvRow(List<String> cells) => cells
      .map((String c) => '"${c.replaceAll('"', '""')}"')
      .join(_english ? ',' : ';');
}

extension on List<String> {
  String get _asCsvRow => AnalyticsAndExportService._csvRow(this);
}

class _CsvColumns {
  const _CsvColumns({
    this.date,
    this.odometer,
    this.liters,
    this.unitPrice,
    this.total,
    this.full,
    this.station,
  });

  final int? date;
  final int? odometer;
  final int? liters;
  final int? unitPrice;
  final int? total;
  final int? full;
  final int? station;

  /// Başlıksız eski biçim: Tarih;KM;Litre;Birim;Tutar;İstasyon
  static const _CsvColumns legacy = _CsvColumns(
    date: 0,
    odometer: 1,
    liters: 2,
    unitPrice: 3,
    total: 4,
    station: 5,
  );

  static _CsvColumns? fromHeader(List<String> header) {
    final List<String> h = header
        .map((String c) => c.trim().toLowerCase())
        .toList(growable: false);
    // Rakamla başlayan hücre varsa bu bir veri satırıdır
    if (h.any((String c) => RegExp(r'^\d').hasMatch(c))) return null;

    int? find(bool Function(String c) test, {Set<int> exclude = const {}}) {
      for (int i = 0; i < h.length; i++) {
        if (!exclude.contains(i) && test(h[i])) return i;
      }
      return null;
    }

    final int? date = find(
      (String c) =>
          c.startsWith('tarih') ||
          c.startsWith('date') ||
          c == 'data' ||
          c.startsWith('datum') ||
          c.startsWith('fecha'),
    );
    final int? odo = find(
      (String c) =>
          !c.contains('/100') &&
          !c.contains('yapılan') &&
          !c.contains('trip') &&
          (c.startsWith('odo') ||
              c.startsWith('kadran') ||
              c.startsWith('kilometre') ||
              c.startsWith('mileage') ||
              c == 'km' ||
              c.startsWith('km ') ||
              c.startsWith('km(')),
    );
    final int? unit = find(
      (String c) =>
          c.contains('volumeprice') ||
          c.contains('birim') ||
          c.contains('unit price') ||
          c.contains('price per') ||
          c.contains('price/l') ||
          c.contains('fiyat/l'),
    );
    final Set<int> notUnit = <int>{?unit};
    final int? liters = find(
      (String c) =>
          !c.contains('type') &&
          !c.contains('tür') &&
          !c.contains('price') &&
          !c.contains('/100') &&
          (c.startsWith('litre') ||
              c.startsWith('liter') ||
              c.startsWith('miktar') ||
              c.startsWith('volume') ||
              c.startsWith('quantity') ||
              c.startsWith('fuel (') ||
              c == 'fuel'),
      exclude: notUnit,
    );
    final int? total = find(
      (String c) =>
          c.contains('tutar') ||
          c.contains('toplam') ||
          c.contains('total') ||
          c.contains('cost') ||
          c.startsWith('price') ||
          c.startsWith('fiyat'),
      exclude: notUnit,
    );
    final int? full = find(
      (String c) =>
          c == 'full' ||
          c.startsWith('full ') ||
          c.contains('dolu') ||
          c.contains('full tank'),
    );
    final int? station = find(
      (String c) =>
          !c.contains('id') &&
          (c.contains('istasyon') ||
              c.contains('station') ||
              c.startsWith('city') ||
              c.contains('şehir') ||
              c.contains('location')),
      exclude: <int>{?unit, ?total},
    );

    if (date == null || odo == null || liters == null) return null;
    if (unit == null && total == null) return null;
    return _CsvColumns(
      date: date,
      odometer: odo,
      liters: liters,
      unitPrice: unit,
      total: total,
      full: full,
      station: station,
    );
  }
}
