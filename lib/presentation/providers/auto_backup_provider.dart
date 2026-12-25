import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart' show Database;

import '../../core/config/app_config.dart';
import '../../data/datasources/local/secure_session_vault.dart';
import '../../data/services/auto_backup_store.dart';
import '../../data/services/demo_account.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/services/backup_codec.dart';
import 'auth_provider.dart';
import 'fleet_provider.dart';

class AutoBackupState {
  const AutoBackupState({
    this.available = false,
    this.enabled = false,
    this.found,
    this.otherAccount = false,
  });

  /// Kayıtlar Android telefonundaysa ayar görünür (spec 25 §2).
  final bool available;
  final bool enabled;

  /// Önceki kurulumdan kalan yedek.
  final FoundBackup? found;

  /// Hesapsız kullanıcıya: telefonda bir hesabın yedeği duruyor.
  final bool otherAccount;
}

class AutoBackupController extends AsyncNotifier<AutoBackupState> {
  static String _offKey(String userId) => 'auto_backup_off_$userId';

  Future<void>? _running;

  @override
  Future<AutoBackupState> build() async {
    final AppUser? user = ref.watch(
      authControllerProvider.select((AuthState s) => s.user),
    );
    final bool local = ref.watch(
      appConfigProvider.select(
        (AppConfig c) => c.mode == DataBackendMode.localSecure,
      ),
    );
    if (user == null ||
        !local ||
        user.email == DemoAccount.email ||
        defaultTargetPlatform != TargetPlatform.android) {
      return const AutoBackupState();
    }
    final SessionVault vault = ref.watch(sessionVaultProvider);
    final AutoBackupStore store = ref.watch(autoBackupStoreProvider);
    final bool enabled = await vault.read(_offKey(user.id)) == null;
    try {
      final FoundBackup? found = await store.find(user);
      return AutoBackupState(
        available: true,
        enabled: enabled,
        found: found,
        otherAccount:
            found == null &&
            user.isGuest &&
            await store.hasOtherAccount(await _accounts()),
      );
    } catch (_) {
      // Klasör okunamazsa öneri çıkmaz, ayar yine çalışır
      return AutoBackupState(available: true, enabled: enabled);
    }
  }

  Future<List<String>> _accounts() async {
    final Database db = await ref.read(appDatabaseProvider).database;
    return <String>[
      for (final Map<String, Object?> r in await db.query(
        'users',
        columns: <String>['email'],
      ))
        r['email']! as String,
    ];
  }

  /// Uygulama arka plana geçerken ve çıkış yapmadan önce çağrılır.
  Future<void> run() => _running ??= _write().whenComplete(() {
    _running = null;
  });

  Future<void> _write() async {
    final AppUser? user = ref.read(authControllerProvider).user;
    if (user == null) return;
    try {
      final AutoBackupState now = await future;
      if (!now.available || !now.enabled) return;
      final AutoBackupStore store = ref.read(autoBackupStoreProvider);
      final String json = await ref
          .read(fleetControllerProvider.notifier)
          .buildBackup(owner: user.id);
      if (ref.read(authControllerProvider).user?.id != user.id) return;
      // Boş hesap eski yedeğe dokunmaz; son aracını silenin dosyası kalkar
      if (BackupFile.isEmpty(json)) {
        await store.remove(user);
      } else {
        await store.save(user, json);
      }
    } catch (_) {
      // Yazılamazsa önceki yedek durur, bir sonraki geçişte yeniden denenir
    }
  }

  Future<void> setEnabled(bool on) async {
    final AppUser? user = ref.read(authControllerProvider).user;
    if (user == null) return;
    final SessionVault vault = ref.read(sessionVaultProvider);
    await _running;
    if (on) {
      await vault.delete(_offKey(user.id));
    } else {
      await vault.write(_offKey(user.id), '1');
      await ref.read(autoBackupStoreProvider).remove(user);
    }
    ref.invalidateSelf();
    await future;
    if (on) await run();
  }

  /// Bulunan yedeği bu hesaba ekler.
  Future<ImportReport> restore() async {
    final AppUser user = ref.read(authControllerProvider).user!;
    final FoundBackup found = (await future).found!;
    final ImportReport report = await ref
        .read(fleetControllerProvider.notifier)
        .restoreBackupJson(found.json);
    // Alınamayan kayıt varsa eski yedek durur
    if (report.rejected == 0) {
      await run();
      await ref.read(autoBackupStoreProvider).forgetFound(user);
    }
    ref.invalidateSelf();
    return report;
  }
}

final AsyncNotifierProvider<AutoBackupController, AutoBackupState>
autoBackupProvider =
    AsyncNotifierProvider<AutoBackupController, AutoBackupState>(
      AutoBackupController.new,
    );
