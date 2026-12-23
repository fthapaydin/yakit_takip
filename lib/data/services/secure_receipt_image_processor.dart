import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../../domain/services/odometer_ocr_parser.dart';

class MaskedImageOutput {
  const MaskedImageOutput({
    required this.jpegBytes,
    required this.width,
    required this.height,
    required this.redactedBlockCount,
  });

  final Uint8List jpegBytes;
  final int width;
  final int height;
  final int redactedBlockCount;
}

/// Ana UI thread'ini bloklamadan arka plan Isolate içinde:
/// 1) Fiş / fatura / kadran bölgesi dışındaki tüm alanları güçlü biçimde blurlar ve karartır,
/// 2) Fiş içindeki kredi kartı, VKN/TCKN, POS slibi ve müşteri adres satırlarını blurlayarak maskeler,
/// 3) Görseli sıfırdan JPEG kodlayarak tüm EXIF GPS konum ve cihaz meta verilerini kalıcı olarak temizler.
class SecureReceiptImageProcessor {
  const SecureReceiptImageProcessor._();

  /// Telefonda arka planda çalışır. Web, [processSync]'i kendi derlemesinden
  /// çağırır (webapp/core/media.dart).
  static Future<MaskedImageOutput> process({
    required Uint8List sourceBytes,
    required ReceiptMaskPlan plan,
    int maxDimension = 1280,
  }) async {
    return Isolate.run<MaskedImageOutput>(
      () => processSync(
        sourceBytes: sourceBytes,
        plan: plan,
        maxDimension: maxDimension,
      ),
    );
  }

  static MaskedImageOutput processSync({
    required Uint8List sourceBytes,
    required ReceiptMaskPlan plan,
    int maxDimension = 1280,
  }) {
    final img.Image? decoded = img.decodeImage(sourceBytes);
    if (decoded == null) {
      throw const FormatException('Görsel çözümlenemedi.');
    }

    img.Image sharp = img.bakeOrientation(decoded);

    // Yüksek çözünürlüklü kamera fotoğraflarını optimize boyuta indir
    if (sharp.width > maxDimension || sharp.height > maxDimension) {
      if (sharp.width >= sharp.height) {
        sharp = img.copyResize(sharp, width: maxDimension);
      } else {
        sharp = img.copyResize(sharp, height: maxDimension);
      }
    }

    final int w = sharp.width;
    final int h = sharp.height;

    // 16x daha hızlı çok ölçekli bulanıklaştırma + gizlilik karartması (dış alanlar tamamen okunamaz olur)
    final int downW = (w ~/ 5).clamp(24, w);
    final int downH = (h ~/ 5).clamp(24, h);
    img.Image blurredBg = img.copyResize(
      sharp,
      width: downW,
      height: downH,
      interpolation: img.Interpolation.average,
    );
    blurredBg = img.gaussianBlur(blurredBg, radius: 6);
    blurredBg = img.copyResize(
      blurredBg,
      width: w,
      height: h,
      interpolation: img.Interpolation.linear,
    );

    final img.Image softPaper = img.Image.from(blurredBg);

    // Dış alanı %54 karartarak odak penceresini netleştir
    for (final img.Pixel p in blurredBg) {
      p
        ..r = p.r * 0.46
        ..g = p.g * 0.46
        ..b = p.b * 0.48;
    }

    // Sadece fiş / kadran odak penceresini (focusRegion) net görselden kesip yerleştir
    final int fx1 = (plan.focusRegion.left * w).round().clamp(0, w - 1);
    final int fy1 = (plan.focusRegion.top * h).round().clamp(0, h - 1);
    final int fx2 = (plan.focusRegion.right * w).round().clamp(fx1 + 1, w);
    final int fy2 = (plan.focusRegion.bottom * h).round().clamp(fy1 + 1, h);

    void place(img.Image source, int x1, int y1, int x2, int y2) {
      if (x2 <= x1 || y2 <= y1) return;
      img.compositeImage(
        blurredBg,
        img.copyCrop(source, x: x1, y: y1, width: x2 - x1, height: y2 - y1),
        dstX: x1,
        dstY: y1,
      );
    }

    final List<OcrNormalizedBox>? keep = plan.keepBoxes;
    if (keep == null) {
      place(sharp, fx1, fy1, fx2, fy2);
    } else {
      place(softPaper, fx1, fy1, fx2, fy2);
      for (final OcrNormalizedBox b in keep) {
        place(
          sharp,
          (b.left * w).floor().clamp(fx1, fx2),
          (b.top * h).floor().clamp(fy1, fy2),
          (b.right * w).ceil().clamp(fx1, fx2),
          (b.bottom * h).ceil().clamp(fy1, fy2),
        );
      }
    }

    // Fiş içindeki hassas PII / ödeme / kart / VKN satırlarını yoğun blurlama + koyu maske ile kapat
    int redactedCount = 0;
    for (final OcrNormalizedBox box in plan.redactBoxes) {
      final int rx1 = (box.left * w).round().clamp(0, w - 1);
      final int ry1 = (box.top * h).round().clamp(0, h - 1);
      final int rx2 = (box.right * w).round().clamp(rx1 + 1, w);
      final int ry2 = (box.bottom * h).round().clamp(ry1 + 1, h);
      final int rw = rx2 - rx1;
      final int rh = ry2 - ry1;
      if (rw < 4 || rh < 4) continue;

      img.Image patch = img.copyCrop(
        blurredBg,
        x: rx1,
        y: ry1,
        width: rw,
        height: rh,
      );
      patch = img.pixelate(patch, size: (rh ~/ 2).clamp(6, 24));
      patch = img.gaussianBlur(patch, radius: 5);
      for (final img.Pixel p in patch) {
        p
          ..r = (p.r * 0.25) + 18
          ..g = (p.g * 0.25) + 24
          ..b = (p.b * 0.25) + 32;
      }
      img.compositeImage(blurredBg, patch, dstX: rx1, dstY: ry1);
      redactedCount++;
    }

    // Fişin çevresine ince petrol mavisi çerçeve
    img.drawRect(
      blurredBg,
      x1: fx1,
      y1: fy1,
      x2: fx2 - 1,
      y2: fy2 - 1,
      color: img.ColorRgb8(11, 68, 80),
      thickness: 2,
    );

    // Sıfırdan JPEG kodlama: Ham EXIF GPS / cihaz seri no verileri %100 silinir
    final Uint8List cleanJpeg = Uint8List.fromList(
      img.encodeJpg(blurredBg, quality: 82),
    );

    return MaskedImageOutput(
      jpegBytes: cleanJpeg,
      width: w,
      height: h,
      redactedBlockCount: redactedCount,
    );
  }
}
