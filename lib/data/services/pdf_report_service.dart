import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/formatters/tr_formatters.dart';
import '../../domain/services/fleet_report_builder.dart';
import '../../domain/services/verified_vehicle_passport_service.dart';

/// V8 — Muhasebeye/yönetime gönderilebilir A4 PDF rapor üretici.
///
/// - Türkçe karakterler için gömülü PT Sans (ParaType serbest lisans).
/// - Fontta ₺ glifi olmadığından tutarlar "1.234,56 TL" biçimindedir.
/// - Dosya uygulamanın özel geçici dizinine yazılır; paylaşım sonrası kalıcı kopya tutulmaz.
class PdfReportService {
  PdfReportService({this.fontLoader});

  /// Testlerde font baytlarını doğrudan vermek için.
  final Future<(ByteData, ByteData)> Function()? fontLoader;

  static const PdfColor _ink = PdfColor.fromInt(0xFF17191C);
  static const PdfColor _sub = PdfColor.fromInt(0xFF5B6168);
  static const PdfColor _line = PdfColor.fromInt(0xFFD9D6CF);
  static const PdfColor _band = PdfColor.fromInt(0xFFF6F5F2);
  static const PdfColor _accent = PdfColor.fromInt(0xFFC86D1F);

  static String tl(double v) => '${TrFormatters.decimal(v)} TL';

  Future<(ByteData, ByteData)> _loadFonts() async {
    if (fontLoader != null) return fontLoader!();
    return (
      await rootBundle.load('assets/fonts/PTSans-Regular.ttf'),
      await rootBundle.load('assets/fonts/PTSans-Bold.ttf'),
    );
  }

  Future<Uint8List> buildPdf(
    FleetReportData data, {
    bool maskPlates = false,
    bool includeEntryLines = true,
  }) async {
    final (ByteData regular, ByteData bold) = await _loadFonts();
    final pw.ThemeData theme = pw.ThemeData.withFont(
      base: pw.Font.ttf(regular),
      bold: pw.Font.ttf(bold),
    );
    String plate(String raw) =>
        maskPlates ? VerifiedVehiclePassportService.maskPlate(raw) : raw;

    final pw.Document doc = pw.Document(
      theme: theme,
      title: 'Kontak Yakıt ve Masraf Raporu',
      author: 'Kontak',
      creator: 'Kontak',
    );

    final String periodText =
        '${TrFormatters.shortDate(data.period.from)} – ${TrFormatters.shortDate(data.period.to)}';

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.fromLTRB(28, 26, 28, 26),
        header: (pw.Context ctx) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 8),
          margin: const pw.EdgeInsets.only(bottom: 10),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: _accent, width: 1.4),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: <pw.Widget>[
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: <pw.Widget>[
                  pw.Text(
                    'Yakıt ve Masraf Raporu',
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                      color: _ink,
                    ),
                  ),
                  pw.Text(
                    '${data.ownerName} • Dönem: $periodText',
                    style: const pw.TextStyle(fontSize: 9.5, color: _sub),
                  ),
                ],
              ),
              pw.Text(
                'Kontak • ${TrFormatters.dateTime(data.generatedAt)}',
                style: const pw.TextStyle(fontSize: 8.5, color: _sub),
              ),
            ],
          ),
        ),
        footer: (pw.Context ctx) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: <pw.Widget>[
            pw.Text(
              'KDV ayrıştırması yalnızca UTTS işaretli fişler içindir; '
              'akaryakıt KDV oranı %20 varsayılmıştır. Bilgi amaçlıdır, '
              'resmi muhasebe kaydı yerine geçmez.',
              style: const pw.TextStyle(fontSize: 7, color: _sub),
            ),
            pw.Text(
              'Sayfa ${ctx.pageNumber}/${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: _sub),
            ),
          ],
        ),
        build: (pw.Context ctx) => <pw.Widget>[
          _kpiRow(data),
          pw.SizedBox(height: 14),
          _sectionTitle('Plaka Bazlı Özet'),
          _summaryTable(data, plate),
          pw.SizedBox(height: 14),
          _sectionTitle('UTTS %20 KDV Ayrıştırması'),
          _vatTable(data, plate),
          if (includeEntryLines && data.lines.isNotEmpty) ...<pw.Widget>[
            pw.SizedBox(height: 14),
            _sectionTitle('Yakıt Alım Dökümü (${data.lines.length} kayıt)'),
            _linesTable(data, plate),
          ],
        ],
      ),
    );

    return doc.save();
  }

  pw.Widget _sectionTitle(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 5),
    child: pw.Text(
      text,
      style: pw.TextStyle(
        fontSize: 11,
        fontWeight: pw.FontWeight.bold,
        color: _ink,
      ),
    ),
  );

  pw.Widget _kpiRow(FleetReportData d) {
    pw.Widget kpi(String label, String value) => pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(8),
        margin: const pw.EdgeInsets.only(right: 6),
        decoration: pw.BoxDecoration(
          color: _band,
          border: pw.Border.all(color: _line, width: 0.6),
          borderRadius: pw.BorderRadius.circular(4),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: <pw.Widget>[
            pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: _sub)),
            pw.SizedBox(height: 2),
            pw.Text(
              value,
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
          ],
        ),
      ),
    );
    return pw.Row(
      children: <pw.Widget>[
        kpi('Araç', '${d.rows.length}'),
        kpi('Toplam Mesafe', TrFormatters.km(d.totalDistanceKm)),
        kpi('Toplam Yakıt', TrFormatters.liters(d.totalLiters)),
        kpi('Yakıt Gideri', tl(d.totalFuelCost)),
        kpi('Diğer Masraf', tl(d.totalExpenseCost)),
        kpi('Genel Toplam', tl(d.grandTotal)),
        kpi(
          'Maliyet / km',
          d.costPerKm == null
              ? '—'
              : '${TrFormatters.decimal(d.costPerKm!)} TL',
        ),
      ],
    );
  }

  pw.Widget _table({
    required List<String> headers,
    required List<List<String>> rows,
    List<String>? footer,
    Set<int> leftAligned = const <int>{0},
  }) {
    final Map<int, pw.Alignment> align = <int, pw.Alignment>{
      for (int i = 0; i < headers.length; i++)
        i: leftAligned.contains(i)
            ? pw.Alignment.centerLeft
            : pw.Alignment.centerRight,
    };
    return pw.TableHelper.fromTextArray(
      headers: headers,
      data: <List<String>>[...rows, ?footer],
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _line, width: 0.5),
        bottom: pw.BorderSide(color: _line, width: 0.5),
      ),
      headerStyle: pw.TextStyle(
        fontSize: 8.5,
        fontWeight: pw.FontWeight.bold,
        color: PdfColors.white,
      ),
      headerDecoration: const pw.BoxDecoration(color: _ink),
      cellStyle: const pw.TextStyle(fontSize: 8.5, color: _ink),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3.5),
      headerAlignments: align,
      cellAlignments: align,
      rowDecoration: const pw.BoxDecoration(),
      oddRowDecoration: const pw.BoxDecoration(color: _band),
    );
  }

  pw.Widget _summaryTable(FleetReportData d, String Function(String) plate) {
    return _table(
      headers: const <String>[
        'Plaka',
        'Araç',
        'Dolum',
        'Mesafe',
        'Litre',
        'L/100 km',
        'Yakıt Gideri',
        'Diğer Masraf',
        'Toplam',
        'TL / km',
      ],
      leftAligned: const <int>{0, 1},
      rows: d.rows
          .map(
            (VehicleReportRow r) => <String>[
              plate(r.vehicle.plate),
              r.vehicle.name,
              '${r.fillCount}',
              TrFormatters.km(r.distanceKm),
              TrFormatters.liters(r.liters),
              r.consumptionPer100Km == null
                  ? '—'
                  : TrFormatters.decimal(r.consumptionPer100Km!),
              tl(r.fuelCost),
              tl(r.expenseCost),
              tl(r.totalCost),
              r.costPerKm == null ? '—' : TrFormatters.decimal(r.costPerKm!),
            ],
          )
          .toList(),
      footer: <String>[
        'TOPLAM',
        '',
        '${d.lines.length}',
        TrFormatters.km(d.totalDistanceKm),
        TrFormatters.liters(d.totalLiters),
        '',
        tl(d.totalFuelCost),
        tl(d.totalExpenseCost),
        tl(d.grandTotal),
        d.costPerKm == null ? '—' : TrFormatters.decimal(d.costPerKm!),
      ],
    );
  }

  pw.Widget _vatTable(FleetReportData d, String Function(String) plate) {
    final List<VehicleReportRow> withUtts = d.rows
        .where((VehicleReportRow r) => r.uttsCost > 0)
        .toList();
    if (withUtts.isEmpty) {
      return pw.Text(
        'Bu dönemde UTTS işaretli fiş bulunmuyor.',
        style: const pw.TextStyle(fontSize: 9, color: _sub),
      );
    }
    return _table(
      headers: const <String>[
        'Plaka',
        'UTTS Fiş Tutarı (KDV dahil)',
        'KDV Hariç Matrah',
        'İndirilebilir KDV (%20)',
      ],
      rows: withUtts
          .map(
            (VehicleReportRow r) => <String>[
              plate(r.vehicle.plate),
              tl(r.uttsCost),
              tl(r.uttsNetBase),
              tl(r.uttsVat),
            ],
          )
          .toList(),
      footer: <String>[
        'TOPLAM',
        tl(d.totalUttsCost),
        tl(d.totalUttsNetBase),
        tl(d.totalUttsVat),
      ],
    );
  }

  pw.Widget _linesTable(FleetReportData d, String Function(String) plate) {
    return _table(
      headers: const <String>[
        'Tarih',
        'Plaka',
        'Kadran',
        'Mesafe',
        'Litre',
        'Birim',
        'Tutar',
        'İstasyon',
        'UTTS',
      ],
      leftAligned: const <int>{0, 1, 7},
      rows: d.lines.map((FuelReportLine l) {
        final e = l.analyzed.entry;
        return <String>[
          TrFormatters.dateTime(e.recordedAt),
          plate(l.plate),
          TrFormatters.km(e.odometerKm),
          l.analyzed.distanceDeltaKm == null || l.analyzed.isBaseline
              ? '—'
              : TrFormatters.km(l.analyzed.distanceDeltaKm!),
          TrFormatters.liters(e.liters),
          TrFormatters.decimal(e.pricePerLiter),
          tl(e.totalCost),
          (e.stationName ?? '').trim().isEmpty ? '—' : e.stationName!.trim(),
          e.isUttsVerified ? 'Evet' : '',
        ];
      }).toList(),
    );
  }

  /// PDF'i uygulamanın özel geçici dizinine yazar (galeriye/dış belleğe değil).
  Future<File> writeToTemp(
    Uint8List bytes, {
    required ReportPeriod period,
  }) async {
    final Directory dir = await getTemporaryDirectory();
    final Directory reports = Directory(p.join(dir.path, 'reports'));
    // Önceki raporlar (plaka ve tutar içerir) birikmesin: her üretimde temizlenir
    if (reports.existsSync()) reports.deleteSync(recursive: true);
    reports.createSync(recursive: true);
    String two(int v) => v.toString().padLeft(2, '0');
    final DateTime f = period.from;
    final DateTime t = period.to;
    final String name =
        'kontak_rapor_${f.year}${two(f.month)}${two(f.day)}-${t.year}${two(t.month)}${two(t.day)}.pdf';
    final File file = File(p.join(reports.path, name));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }
}
