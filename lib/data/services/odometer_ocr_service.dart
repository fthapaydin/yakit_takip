import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' show Point, atan2;
import 'dart:typed_data';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../domain/services/odometer_ocr_parser.dart';
import 'secure_receipt_image_processor.dart';

class OdometerScanOutcome {
  const OdometerScanOutcome({
    required this.savedImagePath,
    required this.rawText,
    required this.candidates,
    this.receiptSuggestion = const ReceiptFuelSuggestion(),
    this.imageCapturedAt,
    this.redactedSensitiveBlocks = 0,
    this.isPrivacyMasked = true,
  });

  /// Maskeleme başarısız olursa null: maskelenmemiş (EXIF/GPS, kart/VKN
  /// satırları içeren) ham görsel hiçbir zaman kalıcı olarak saklanmaz.
  final String? savedImagePath;
  final String rawText;
  final List<OdometerCandidate> candidates;
  final ReceiptFuelSuggestion receiptSuggestion;
  final DateTime? imageCapturedAt;
  final int redactedSensitiveBlocks;
  final bool isPrivacyMasked;
}

class OdometerOcrService {
  OdometerOcrService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;
  final Uuid _uuid = const Uuid();

  Future<OdometerScanOutcome?> pickAndScanOdometer({
    required ImageSource source,
    int? minimumExpectedKm,
  }) async {
    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 88,
    );
    if (picked == null) return null;

    final DateTime? capturedAt = await extractImageCaptureTime(picked.path);
    final OdometerScanOutcome outcome = await scanAndMaskSourceImage(
      picked.path,
      minimumExpectedKm: minimumExpectedKm,
      capturedAtOverride: capturedAt,
    );

    // Ham önbellek kopyasını temizle (yalnızca maskelenmiş/blurlanmış EXIF'siz dosya kalsın)
    _tryDeleteTempPickerFile(picked.path, keepPath: outcome.savedImagePath);
    return outcome;
  }

  /// Bakım/Gider faturası için de dış alanı blurlanmış ve hassas satırları maskelenmiş görsel üretir.
  Future<String?> pickOnlyReceiptImage({required ImageSource source}) async {
    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 86,
    );
    if (picked == null) return null;
    final OdometerScanOutcome masked = await scanAndMaskSourceImage(
      picked.path,
    );
    _tryDeleteTempPickerFile(picked.path, keepPath: masked.savedImagePath);
    return masked.savedImagePath;
  }

  Future<OdometerScanOutcome> scanAndMaskSourceImage(
    String sourceImagePath, {
    int? minimumExpectedKm,
    DateTime? capturedAtOverride,
  }) async {
    final Uint8List rawBytes = await File(sourceImagePath).readAsBytes();
    final DateTime? capturedAt =
        capturedAtOverride ?? await extractImageCaptureTime(sourceImagePath);

    // Görsel boyutunu başlıktan hızlıca öğren (blok koordinatlarını 0..1 normalize etmek için)
    final (int imgW, int imgH) = await Isolate.run(
      () => _probeDimensions(rawBytes),
    );

    String recognizedRaw = '';
    final List<OcrTextBlockInfo> normalizedBlocks = <OcrTextBlockInfo>[];
    final Set<OcrTextBlockInfo> hiddenBlocks = <OcrTextBlockInfo>{};

    final TextRecognizer recognizer = TextRecognizer(
      script: TextRecognitionScript.latin,
    );
    try {
      final InputImage inputImage = InputImage.fromFilePath(sourceImagePath);
      final RecognizedText recognized = await recognizer.processImage(
        inputImage,
      );
      final List<OcrLine> lines = <OcrLine>[
        for (final TextBlock b in recognized.blocks)
          for (final TextLine l in b.lines) _toOcrLine(l),
      ];
      recognizedRaw = OdometerOcrParser.joinRows(lines);

      if (imgW > 0 && imgH > 0) {
        // Satır satır gizlenir; tüm bloğu gizlemek yakıt satırlarını da siliyordu
        final Set<OcrLine> hidden = OdometerOcrParser.sensitiveLines(lines);
        for (final OcrLine l in lines) {
          final OcrTextBlockInfo info = OcrTextBlockInfo(
            text: l.text,
            box: OcrNormalizedBox(
              left: (l.left / imgW).clamp(0.0, 1.0),
              top: (l.top / imgH).clamp(0.0, 1.0),
              right: (l.right / imgW).clamp(0.0, 1.0),
              bottom: (l.bottom / imgH).clamp(0.0, 1.0),
            ),
          );
          normalizedBlocks.add(info);
          if (hidden.contains(l)) hiddenBlocks.add(info);
        }
      }
    } catch (_) {
      recognizedRaw = '';
    } finally {
      await recognizer.close();
    }

    final ReceiptMaskPlan maskPlan = OdometerOcrParser.buildPrivacyMaskPlan(
      normalizedBlocks,
      hidden: hiddenBlocks,
    );

    // Arka plan Isolate içinde fiş dışı alanları ve kart/VKN satırlarını blurla + EXIF temizle
    int redactedCount = 0;
    String? persistedMaskedPath;
    bool masked = false;
    try {
      final MaskedImageOutput output =
          await SecureReceiptImageProcessor.processInIsolate(
            sourceBytes: rawBytes,
            plan: maskPlan,
          );
      redactedCount = output.redactedBlockCount;
      persistedMaskedPath = await _writeMaskedBytes(output.jpegBytes);
      masked = true;
    } catch (_) {
      // Ham görsel saklanmaz; OCR önerileri yine de kullanılabilir.
      persistedMaskedPath = null;
    }

    final List<OdometerCandidate> candidates =
        OdometerOcrParser.extractCandidates(
          recognizedRaw,
          minimumExpectedKm: minimumExpectedKm,
        );
    final ReceiptFuelSuggestion receipt =
        OdometerOcrParser.extractReceiptSuggestion(recognizedRaw);

    return OdometerScanOutcome(
      savedImagePath: persistedMaskedPath,
      rawText: recognizedRaw,
      candidates: candidates,
      receiptSuggestion: receipt,
      imageCapturedAt: capturedAt,
      redactedSensitiveBlocks: redactedCount,
      isPrivacyMasked: masked,
    );
  }

  static OcrLine _toOcrLine(TextLine line) {
    // Köşeler yazının sol üstünden saat yönünde gelir
    final List<Point<int>> c = line.cornerPoints;
    final bool hasCorners = c.length == 4;
    return OcrLine(
      text: line.text,
      left: line.boundingBox.left,
      top: line.boundingBox.top,
      right: line.boundingBox.right,
      bottom: line.boundingBox.bottom,
      angle: hasCorners ? atan2(c[1].y - c[0].y, c[1].x - c[0].x) : 0,
      length: hasCorners ? c[0].distanceTo(c[1]) : null,
      thickness: hasCorners ? c[1].distanceTo(c[2]) : null,
    );
  }

  static (int, int) _probeDimensions(Uint8List bytes) {
    try {
      final img.Image? decoded = img.decodeImage(bytes);
      if (decoded == null) return (0, 0);
      final img.Image oriented = img.bakeOrientation(decoded);
      return (oriented.width, oriented.height);
    } catch (_) {
      return (0, 0);
    }
  }

  static Future<DateTime?> extractImageCaptureTime(String filePath) async {
    try {
      final File f = File(filePath);
      if (!f.existsSync()) return null;

      final RandomAccessFile raf = await f.open();
      try {
        final int len = await raf.length();
        final int readLen = len < 65536 ? len : 65536;
        final List<int> headerBytes = await raf.read(readLen);
        final String latinHeader = latin1.decode(
          headerBytes,
          allowInvalid: true,
        );
        final RegExp exifDateRe = RegExp(
          r'(20\d{2}):(0[1-9]|1[0-2]):([0-2]\d|3[01]) ([01]\d|2[0-3]):([0-5]\d):([0-5]\d)',
        );
        final RegExpMatch? m = exifDateRe.firstMatch(latinHeader);
        if (m != null) {
          return DateTime(
            int.parse(m.group(1)!),
            int.parse(m.group(2)!),
            int.parse(m.group(3)!),
            int.parse(m.group(4)!),
            int.parse(m.group(5)!),
            int.parse(m.group(6)!),
          );
        }
      } finally {
        await raf.close();
      }
      return await f.lastModified();
    } catch (_) {
      return null;
    }
  }

  /// Galeriye sızmayan uygulama özel güvenli dizinine (`ApplicationSupportDirectory/masked_evidence`) yazar.
  Future<String> _writeMaskedBytes(Uint8List cleanBytes) async {
    Directory baseDir;
    try {
      baseDir = await getApplicationSupportDirectory();
    } catch (_) {
      baseDir = await getApplicationDocumentsDirectory();
    }
    final Directory targetDir = Directory(
      p.join(baseDir.path, 'masked_evidence'),
    );
    if (!targetDir.existsSync()) {
      await targetDir.create(recursive: true);
    }
    final File nomedia = File(p.join(targetDir.path, '.nomedia'));
    if (!nomedia.existsSync()) {
      await nomedia.writeAsBytes(const <int>[], flush: true);
    }
    final String targetPath = p.join(targetDir.path, '${_uuid.v4()}.jpg');
    await File(targetPath).writeAsBytes(cleanBytes, flush: true);
    return targetPath;
  }

  void _tryDeleteTempPickerFile(String tempPath, {String? keepPath}) {
    if (tempPath == keepPath) return;
    try {
      final String lower = tempPath.toLowerCase();
      if (lower.contains('cache') || lower.contains('image_picker')) {
        final File f = File(tempPath);
        if (f.existsSync()) {
          f.deleteSync();
        }
      }
    } catch (_) {
      // Yalnızca geçici önbellekteyse silinir
    }
  }
}
