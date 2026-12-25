import 'dart:io';

import 'package:pdf/widgets.dart' show Barcode, BarcodeBar;

/// Web sayfasındaki mağaza QR kodu: `dart run tool/build_store_qr.dart`
void main() {
  const String url =
      'https://play.google.com/store/apps/details?id=fatalsoft.yakittakip'
      '&referrer=utm_source%3Dqr';
  final List<BarcodeBar> bars = Barcode.qrCode()
      .make(url, width: 1000, height: 1000)
      .whereType<BarcodeBar>()
      .where((BarcodeBar b) => b.black)
      .toList();
  // Çizgiler tam sayı kareye oturur, tarayıcı aralarında ince boşluk bırakmaz
  final double unit = bars
      .map((BarcodeBar b) => b.height)
      .reduce((double a, double b) => a < b ? a : b);
  final int size = (1000 / unit).round();
  int cell(double v) => (v / unit).round();
  final String path = <String>[
    for (final BarcodeBar b in bars)
      'M${cell(b.left)} ${cell(b.top)}h${cell(b.width)}v${cell(b.height)}h-${cell(b.width)}z',
  ].join();
  File('webapp/public/web/qr.svg').writeAsStringSync(
    '<svg xmlns="http://www.w3.org/2000/svg" width="$size" height="$size" '
    'viewBox="0 0 $size $size" shape-rendering="crispEdges">'
    '<path d="$path"/></svg>\n',
  );
}
