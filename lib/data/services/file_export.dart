import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Üretilen dosyayı paylaşım menüsüyle verir. Kullanıcı vazgeçerse false.
abstract final class FileExport {
  static Future<bool> deliver(
    BuildContext context, {
    required String fileName,
    required List<int> bytes,
    required String mimeType,
    String? subject,
    String? text,
  }) async {
    // Önceki dosyalar (plaka ve tutar içerir) cihazda birikmesin
    final Directory dir = Directory(
      p.join((await getTemporaryDirectory()).path, 'exports'),
    );
    if (dir.existsSync()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    final File file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    if (!context.mounted) return false;
    // iPad paylaşım penceresinin konumu
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    final ShareResult result = await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(file.path, mimeType: mimeType)],
        subject: subject,
        text: text,
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
    return result.status != ShareResultStatus.dismissed;
  }
}
