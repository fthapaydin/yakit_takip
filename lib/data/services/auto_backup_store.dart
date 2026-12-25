import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/entities/app_user.dart';

/// Uygulama yeniden kurulunca telefonda bulunan yedek.
class FoundBackup {
  const FoundBackup({
    required this.json,
    required this.vehicles,
    required this.records,
    required this.savedAt,
  });

  final String json;
  final int vehicles;
  final int records;
  final DateTime? savedAt;
}

/// Telefonun kendi yedeğine giren tek klasör (spec 25 §2). Dosya, onu yazan
/// kullanıcının kimliğini taşır: yeniden kurulumda kimlik değişir ve dosyanın
/// önceki kurulumdan kaldığı anlaşılır.
class AutoBackupStore {
  AutoBackupStore({Future<Directory> Function()? base})
    : _base = base ?? getApplicationSupportDirectory;

  static const String folder = 'auto_backup';

  final Future<Directory> Function() _base;

  /// E-posta dosya adında açık yazılmaz.
  static String keyOf(String email) => email.isEmpty
      ? 'hesapsiz'
      : sha256
            .convert(utf8.encode('kontak:${email.trim().toLowerCase()}'))
            .toString()
            .substring(0, 24);

  Future<Directory> _dir() async =>
      Directory(p.join((await _base()).path, folder));

  static Future<Map<String, Object?>?> _read(File f) async {
    try {
      if (!f.existsSync()) return null;
      final Object? root = jsonDecode(await f.readAsString());
      return root is Map<String, Object?> ? root : null;
    } catch (_) {
      return null;
    }
  }

  static (int, int) _count(Map<String, Object?> root) {
    final Object? list = root['vehicles'];
    if (list is! List) return (0, 0);
    int records = 0;
    for (final Object? v in list) {
      if (v is! Map<String, Object?>) continue;
      for (final String key in const <String>[
        'fuelEntries',
        'expenses',
        'reminders',
      ]) {
        final Object? items = v[key];
        if (items is List) records += items.length;
      }
    }
    return (list.length, records);
  }

  static File _current(Directory dir, AppUser user) =>
      File(p.join(dir.path, '${keyOf(user.email)}.json'));

  static File _previous(Directory dir, AppUser user) =>
      File(p.join(dir.path, '${keyOf(user.email)}.onceki.json'));

  /// [json] sahibinin kimliğini `owner` alanında taşır. Önceki kurulumdan
  /// kalan dosyanın üstüne yazılmaz; iki eski yedekten kaydı çok olan kalır.
  Future<void> save(AppUser user, String json) async {
    final Directory dir = await _dir();
    if (!dir.existsSync()) await dir.create(recursive: true);
    final File current = _current(dir, user);
    final File previous = _previous(dir, user);

    final Map<String, Object?>? old = await _read(current);
    if (old != null && old['owner'] != user.id) {
      final Map<String, Object?>? older = await _read(previous);
      if (older == null || _count(older).$2 <= _count(old).$2) {
        if (previous.existsSync()) await previous.delete();
        await current.rename(previous.path);
      }
    }
    // Yarım yazılmış dosya yedeğin yerini almasın
    final File draft = File('${current.path}.tmp');
    await draft.writeAsString(json, flush: true);
    await draft.rename(current.path);
    // Hesapsız kullanıcı hesap oluşturduysa eski adlı dosyası kalmasın
    await _deleteOwned(dir, user.id, except: current.path);
  }

  Future<void> _deleteOwned(
    Directory dir,
    String userId, {
    String? except,
  }) async {
    for (final File f in dir.listSync().whereType<File>()) {
      if (except != null && p.equals(f.path, except)) continue;
      if ((await _read(f))?['owner'] == userId) await f.delete();
    }
  }

  /// Önceki kurulumdan kalan, bu kullanıcıya ait yedek. İki tane varsa kaydı
  /// çok olan önerilir.
  Future<FoundBackup?> find(AppUser user) async {
    final Directory dir = await _dir();
    if (!dir.existsSync()) return null;
    FoundBackup? best;
    for (final File f in <File>[_current(dir, user), _previous(dir, user)]) {
      final Map<String, Object?>? root = await _read(f);
      if (root == null || root['owner'] == user.id) continue;
      final (int vehicles, int records) = _count(root);
      if (vehicles == 0 || (best != null && records <= best.records)) continue;
      final Object? at = root['exportedAt'];
      best = FoundBackup(
        json: jsonEncode(root),
        vehicles: vehicles,
        records: records,
        savedAt: at is String ? DateTime.tryParse(at) : null,
      );
    }
    return best;
  }

  /// Telefonda hesabı olmayan birinin yedeği var mı? [accounts] bu
  /// telefondaki hesapların e-postalarıdır.
  Future<bool> hasOtherAccount(Iterable<String> accounts) async {
    final Directory dir = await _dir();
    if (!dir.existsSync()) return false;
    final Set<String> known = <String>{
      keyOf(''),
      for (final String email in accounts) keyOf(email),
    };
    return dir.listSync().whereType<File>().any((File f) {
      final String name = p.basename(f.path);
      return name.endsWith('.json') && !known.contains(name.split('.').first);
    });
  }

  /// Geri yüklenen eski yedek kaldırılır; kayıtlar artık [user] hesabındadır.
  Future<void> forgetFound(AppUser user) async {
    final Directory dir = await _dir();
    if (!dir.existsSync()) return;
    for (final File f in <File>[_current(dir, user), _previous(dir, user)]) {
      final Map<String, Object?>? root = await _read(f);
      if (root != null && root['owner'] != user.id) await f.delete();
    }
  }

  /// Bu kullanıcının yazdığı yedeği siler (ayar kapatıldı).
  Future<void> remove(AppUser user) async {
    final Directory dir = await _dir();
    if (dir.existsSync()) await _deleteOwned(dir, user.id);
  }

  /// Hesap silindi: önceki kurulumdan kalanlar da gider.
  Future<void> removeAll(AppUser user) async {
    await remove(user);
    await forgetFound(user);
  }
}

final Provider<AutoBackupStore> autoBackupStoreProvider =
    Provider<AutoBackupStore>((Ref ref) => AutoBackupStore());
