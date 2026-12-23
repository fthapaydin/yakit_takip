import 'dart:convert';
import 'dart:js_interop';
import 'dart:math' show atan2, max, sqrt;
import 'dart:typed_data';

import 'package:yakit_takip/data/services/pdf_report_service.dart';
import 'package:yakit_takip/data/services/secure_receipt_image_processor.dart';
import 'package:yakit_takip/domain/services/fleet_report_builder.dart';
import 'package:yakit_takip/domain/services/odometer_ocr_parser.dart';

import 'bridge.dart';

/// Fotoğraf okuma/gizleme ve PDF. Yalnızca gerektiğinde yüklenir.
void main() {
  expose('kontakMedia', <String, JSFunction>{
    'readLines': _readLines.toJS,
    'maskPhoto': _maskPhoto.toJS,
    'buildPdf': ((JSUint8Array r, JSUint8Array b, String p) => _buildPdf(
      r,
      b,
      p,
    ).toJS).toJS,
  });
}

/// Okunan satırlardan önerilen değerler.
String _readLines(String linesJson, int minimumKm) => encodeResult(() {
  final String text = OdometerOcrParser.joinRows(_lines(linesJson));
  final ReceiptFuelSuggestion r = OdometerOcrParser.extractReceiptSuggestion(
    text,
  );
  return <String, Object?>{
    'candidates': <Map<String, Object?>>[
      for (final OdometerCandidate c in OdometerOcrParser.extractCandidates(
        text,
        minimumExpectedKm: minimumKm < 0 ? null : minimumKm,
      ))
        <String, Object?>{'km': c.kilometer, 'reliable': c.isReliable},
    ],
    'liters': r.liters,
    'unitPrice': r.unitPrice,
    'totalCost': r.totalCost,
    'station': r.stationBrand,
    'computedTotal': r.wasTotalComputedByMultiplication,
    'isInvoice': r.isInvoice,
    'inconsistent': r.isInconsistent,
    'currency': r.foreignCurrency?.symbol,
    'gallons': r.gallons,
  };
});

/// Kişisel satırları gizler. Zararsız satır yoksa null: neyin gizleneceği
/// bilinmediğinden fotoğraf saklanmaz.
JSUint8Array? _maskPhoto(
  JSUint8Array jpeg,
  int width,
  int height,
  String linesJson,
) {
  final List<OcrLine> lines = _lines(linesJson);
  final ReceiptMaskPlan? plan = OdometerOcrParser.privacyMaskFor(
    lines,
    width: width,
    height: height,
  );
  if (plan == null) return null;
  return SecureReceiptImageProcessor.processSync(
    sourceBytes: jpeg.toDart,
    plan: plan,
  ).jpegBytes.toJS;
}

Future<JSObject> _buildPdf(
  JSUint8Array regular,
  JSUint8Array bold,
  String payload,
) async {
  final Json p = parseJson(payload);
  useLanguage(p['language']! as String);
  final FleetReportData data = reportOf(p);
  final Uint8List bytes =
      await PdfReportService(
        fontLoader: () async => (
          ByteData.sublistView(regular.toDart),
          ByteData.sublistView(bold.toDart),
        ),
      ).buildPdf(
        data,
        maskPlates: p['maskPlates']! as bool,
        includeEntryLines: p['includeLines']! as bool,
      );
  return <String, Object?>{
        'bytes': bytes.toJS,
        'fileName': PdfReportService.fileName(data.period),
      }.jsify()!
      as JSObject;
}

List<OcrLine> _lines(String raw) => <OcrLine>[
  for (final Object? l in jsonDecode(raw) as List<Object?>) _line(l! as Json),
];

OcrLine _line(Json m) {
  List<double> four(String key) => <double>[
    for (final Object? n in m[key]! as List<Object?>) (n! as num).toDouble(),
  ];
  final List<double> box = four('box');
  final List<double> base = four('baseline');
  final double run = base[2] - base[0];
  final double drop = base[3] - base[1];
  final double tall = box[3] - box[1];
  return OcrLine(
    text: m['text']! as String,
    left: box[0],
    top: box[1],
    right: box[2],
    bottom: box[3],
    angle: atan2(drop, run),
    length: sqrt(run * run + drop * drop),
    thickness: max(tall - drop.abs(), tall * 0.25),
  );
}
