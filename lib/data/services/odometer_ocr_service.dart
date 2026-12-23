import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' show Point, atan2;
import 'dart:typed_data';

import 'package:flutter/services.dart' show PlatformException;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import '../../core/l10n/l10n.dart';
import '../../domain/entities/app_user.dart' show AppException;
import '../../domain/services/odometer_ocr_parser.dart';
import 'photo_store.dart';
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

  /// Galeri izni istenmez: Android ve iOS'un kendi seçicisi açılır, uygulama
  /// yalnızca seçilen fotoğrafı görür. Kamera izni ilk çekimde sorulur.
  Future<XFile?> _pick(ImageSource source) async {
    final ImagePickerPlatform platform = ImagePickerPlatform.instance;
    if (platform is ImagePickerAndroid) platform.useAndroidPhotoPicker = true;
    try {
      return await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 88,
        requestFullMetadata: false,
      );
    } on PlatformException catch (e) {
      if (e.code == 'camera_access_denied' ||
          e.code == 'camera_access_restricted') {
        throw AppException(
          tr(
            'Kamera izni kapalı. Telefon ayarlarından açın veya galeriden seçin.',
          ),
        );
      }
      rethrow;
    }
  }

  Future<OdometerScanOutcome?> pickAndScanOdometer({
    required ImageSource source,
    int? minimumExpectedKm,
  }) async {
    final XFile? picked = await _pick(source);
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
  /// Seçimden vazgeçilirse null; fotoğraf gizlenemezse hata verir.
  Future<String?> pickOnlyReceiptImage({required ImageSource source}) async {
    final XFile? picked = await _pick(source);
    if (picked == null) return null;
    final OdometerScanOutcome masked = await scanAndMaskSourceImage(
      picked.path,
    );
    _tryDeleteTempPickerFile(picked.path, keepPath: masked.savedImagePath);
    return _requireSaved(masked);
  }

  static String _requireSaved(OdometerScanOutcome scan) =>
      scan.savedImagePath ??
      (throw const FormatException('Fotoğraf gizlenemedi.'));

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

    List<OcrLine> lines = const <OcrLine>[];
    final TextRecognizer recognizer = TextRecognizer(
      script: TextRecognitionScript.latin,
    );
    try {
      final RecognizedText recognized = await recognizer.processImage(
        InputImage.fromFilePath(sourceImagePath),
      );
      lines = <OcrLine>[
        for (final TextBlock b in recognized.blocks)
          for (final TextLine l in b.lines) _toOcrLine(l),
      ];
    } catch (_) {
      // Okunamazsa değerler elle girilir
    } finally {
      await recognizer.close();
    }

    final String recognizedRaw = OdometerOcrParser.joinRows(lines);
    // Satır satır gizlenir; okunamayan fotoğraf saklanmaz (spec 19)
    final ReceiptMaskPlan? plan = OdometerOcrParser.privacyMaskFor(
      lines,
      width: imgW,
      height: imgH,
    );
    int redactedCount = 0;
    String? savedPath;
    if (plan != null) {
      try {
        final MaskedImageOutput output =
            await SecureReceiptImageProcessor.process(
              sourceBytes: rawBytes,
              plan: plan,
            );
        redactedCount = output.redactedBlockCount;
        savedPath = await PhotoStore.save(output.jpegBytes);
      } catch (_) {
        // Ham görsel saklanmaz; OCR önerileri yine de kullanılabilir.
      }
    }

    return OdometerScanOutcome(
      savedImagePath: savedPath,
      rawText: recognizedRaw,
      candidates: OdometerOcrParser.extractCandidates(
        recognizedRaw,
        minimumExpectedKm: minimumExpectedKm,
      ),
      receiptSuggestion: OdometerOcrParser.extractReceiptSuggestion(
        recognizedRaw,
      ),
      imageCapturedAt: capturedAt,
      redactedSensitiveBlocks: redactedCount,
      isPrivacyMasked: savedPath != null,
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

  /// Fotoğrafın çekildiği an, dosya başındaki EXIF bilgisinden.
  static DateTime? _exifTime(List<int> bytes) {
    final String header = latin1.decode(
      bytes.length > 65536 ? bytes.sublist(0, 65536) : bytes,
      allowInvalid: true,
    );
    final RegExpMatch? m = RegExp(
      r'(20\d{2}):(0[1-9]|1[0-2]):([0-2]\d|3[01]) ([01]\d|2[0-3]):([0-5]\d):([0-5]\d)',
    ).firstMatch(header);
    if (m == null) return null;
    int part(int i) => int.parse(m.group(i)!);
    return DateTime(part(1), part(2), part(3), part(4), part(5), part(6));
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
        final DateTime? taken = _exifTime(headerBytes);
        if (taken != null) return taken;
      } finally {
        await raf.close();
      }
      return await f.lastModified();
    } catch (_) {
      return null;
    }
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
