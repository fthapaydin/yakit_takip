import 'dart:io';

import 'package:flutter/services.dart' show Uint8List;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/photo_ref.dart';

/// Kişisel satırları gizlenmiş fotoğrafların bu cihazdaki yeri.
abstract final class PhotoStore {
  static const String _folder = 'masked_evidence';
  static String? _dir;

  /// Açılışta bir kez çağrılır. iPhone her güncellemede uygulamanın klasörünü
  /// taşır: kayıttaki tam yol eskir, fotoğraf bugünkü klasörde aranır.
  static Future<void> locate() async {
    try {
      _dir = (await _directory()).path;
    } catch (_) {
      // Klasör bulunamazsa kayıttaki yol kullanılır
    }
  }

  static Future<Directory> _directory() async {
    Directory base;
    try {
      base = await getApplicationSupportDirectory();
    } catch (_) {
      base = await getApplicationDocumentsDirectory();
    }
    return Directory(p.join(base.path, _folder));
  }

  static File _file(String ref) {
    final String path = ref.replaceAll(r'\', '/');
    return _dir != null && path.contains('/$_folder/')
        ? File(p.join(_dir!, path.split('/').last))
        : File(ref);
  }

  static Future<String> save(Uint8List jpeg) async {
    final String id = const Uuid().v4();
    final Directory dir = await _directory();
    if (!dir.existsSync()) await dir.create(recursive: true);
    final File nomedia = File(p.join(dir.path, '.nomedia'));
    if (!nomedia.existsSync()) {
      await nomedia.writeAsBytes(const <int>[], flush: true);
    }
    final File file = File(p.join(dir.path, '$id.jpg'));
    await file.writeAsBytes(jpeg, flush: true);
    return file.path;
  }

  /// Gösterilebilir mi? Sunucudaki fotoğraf için yalnızca kayda bakılır.
  static bool exists(String? ref) {
    if (ref == null || ref.isEmpty) return false;
    if (PhotoRef.serverPath(ref) != null) return true;
    return _file(ref).existsSync();
  }

  /// Bu cihazdaki fotoğrafın içeriği; yoksa null.
  static Future<Uint8List?> read(String? ref) async {
    if (ref == null || !exists(ref) || PhotoRef.serverPath(ref) != null) {
      return null;
    }
    return _file(ref).readAsBytes();
  }

  /// Yalnızca uygulamanın kendi klasöründeki dosyayı siler.
  static void delete(Object? ref) {
    if (ref is! String || ref.isEmpty) return;
    final String path = ref.replaceAll(r'\', '/');
    if (!path.contains('/$_folder/') || path.contains('..')) return;
    try {
      final File f = _file(ref);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {
      // Silinemeyen dosya akışı bozmaz
    }
  }
}
