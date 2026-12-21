import 'dart:convert';
import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../domain/services/odometer_ocr_parser.dart';

class OdometerScanOutcome {
  const OdometerScanOutcome({
    required this.savedImagePath,
    required this.rawText,
    required this.candidates,
    this.receiptSuggestion = const ReceiptFuelSuggestion(),
    this.imageCapturedAt,
  });

  final String savedImagePath;
  final String rawText;
  final List<OdometerCandidate> candidates;
  final ReceiptFuelSuggestion receiptSuggestion;

  /// Görselin EXIF çekim tarihi (veya dosya tarihi) — eski kadran fotoğrafı suistimal kontrolü için
  final DateTime? imageCapturedAt;
}

class OdometerOcrService {
  OdometerOcrService({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;
  final Uuid _uuid = const Uuid();

  Future<OdometerScanOutcome?> pickAndScanOdometer({
    required ImageSource source,
    int? minimumExpectedKm,
  }) async {
    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 86,
    );
    if (picked == null) return null;

    final DateTime? capturedAt = await extractImageCaptureTime(picked.path);
    final String savedPath = await _persistOdometerImage(picked.path);
    return scanExistingImage(
      savedPath,
      minimumExpectedKm: minimumExpectedKm,
      capturedAtOverride: capturedAt,
    );
  }

  Future<String?> pickOnlyReceiptImage({required ImageSource source}) async {
    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 85,
    );
    if (picked == null) return null;
    return _persistOdometerImage(picked.path);
  }

  Future<OdometerScanOutcome> scanExistingImage(
    String imagePath, {
    int? minimumExpectedKm,
    DateTime? capturedAtOverride,
  }) async {
    String recognizedRaw = '';
    final TextRecognizer recognizer = TextRecognizer(
      script: TextRecognitionScript.latin,
    );
    try {
      final InputImage inputImage = InputImage.fromFilePath(imagePath);
      final RecognizedText recognized = await recognizer.processImage(
        inputImage,
      );
      recognizedRaw = recognized.text;
    } catch (_) {
      recognizedRaw = '';
    } finally {
      await recognizer.close();
    }

    final List<OdometerCandidate> candidates =
        OdometerOcrParser.extractCandidates(
      recognizedRaw,
      minimumExpectedKm: minimumExpectedKm,
    );
    final ReceiptFuelSuggestion receipt =
        OdometerOcrParser.extractReceiptSuggestion(recognizedRaw);
    final DateTime? capturedAt =
        capturedAtOverride ?? await extractImageCaptureTime(imagePath);

    return OdometerScanOutcome(
      savedImagePath: imagePath,
      rawText: recognizedRaw,
      candidates: candidates,
      receiptSuggestion: receipt,
      imageCapturedAt: capturedAt,
    );
  }

  /// JPEG EXIF başlığındaki "YYYY:MM:DD HH:MM:SS" çekim tarihini harici paket
  /// gerektirmeden ilk 64 KB içinden okur; bulamazsa dosya zaman damgasına döner.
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

  Future<String> _persistOdometerImage(String sourcePath) async {
    final Directory docsDir = await getApplicationDocumentsDirectory();
    final Directory targetDir = Directory(
      p.join(docsDir.path, 'odometer_images'),
    );
    if (!targetDir.existsSync()) {
      await targetDir.create(recursive: true);
    }
    final String ext = p.extension(sourcePath).isNotEmpty
        ? p.extension(sourcePath).toLowerCase()
        : '.jpg';
    final String fileName = '${_uuid.v4()}$ext';
    final String targetPath = p.join(targetDir.path, fileName);
    await File(sourcePath).copy(targetPath);
    return targetPath;
  }
}
