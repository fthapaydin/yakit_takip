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
  });

  final String savedImagePath;
  final String rawText;
  final List<OdometerCandidate> candidates;
  final ReceiptFuelSuggestion receiptSuggestion;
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

    final String savedPath = await _persistOdometerImage(picked.path);
    return scanExistingImage(
      savedPath,
      minimumExpectedKm: minimumExpectedKm,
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

    return OdometerScanOutcome(
      savedImagePath: imagePath,
      rawText: recognizedRaw,
      candidates: candidates,
      receiptSuggestion: receipt,
    );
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
