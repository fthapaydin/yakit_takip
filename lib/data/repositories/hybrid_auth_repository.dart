import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/l10n/l10n.dart';
import '../../core/config/app_config.dart';
import '../../core/security/password_hasher.dart';
import '../../core/validators/app_validators.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/local/app_database.dart';
import '../datasources/local/secure_session_vault.dart';
import '../datasources/remote/remote_api_client.dart';

class HybridAuthRepository implements AuthRepository {
  HybridAuthRepository({
    required this.database,
    required this.sessionVault,
    required this.config,
    RemoteApiClient? remoteClient,
    this.pbkdf2Iterations = PasswordHasher.defaultIterations,
  }) : _remote = remoteClient ?? RemoteApiClient(baseUrl: config.apiBaseUrl);

  static const String _keyActiveUserId = 'active_user_id';
  static const String _keyRemoteJwt = 'remote_jwt_token';
  static const String _legacyCollectApiKey = 'collect_api_fuel_key';
  static const String _keyRemoteUserJson = 'remote_user_cache';

  final AppDatabase database;
  final SessionVault sessionVault;
  final AppConfig config;
  final RemoteApiClient _remote;
  final int pbkdf2Iterations;
  final Uuid _uuid = const Uuid();

  /// İmza doğrulaması sunucudadır; burada yalnızca `exp` okunur ki süresi
  /// dolmuş jetonla açılıp her ekranda hata görülmesin.
  static bool _isJwtExpired(String jwt) {
    try {
      final List<String> parts = jwt.split('.');
      if (parts.length != 3) return true;
      final Object? payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is! Map<String, Object?>) return true;
      final Object? exp = payload['exp'];
      if (exp is! num) return false;
      final int nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      return exp.toInt() <= nowSec + 30;
    } catch (_) {
      return true;
    }
  }

  @override
  Future<AppUser?> restoreSession() async {
    // Fiyat özelliği kaldırıldı: eski sürümde saklanmış CollectAPI anahtarı
    // kasada sahipsiz kalmasın.
    try {
      await sessionVault.delete(_legacyCollectApiKey);
    } catch (_) {}
    if (config.mode == DataBackendMode.remoteApi) {
      final String? jwt = await sessionVault.read(_keyRemoteJwt);
      final String? cachedUser = await sessionVault.read(_keyRemoteUserJson);
      if (jwt == null || cachedUser == null) return null;
      if (_isJwtExpired(jwt)) {
        await sessionVault.delete(_keyRemoteJwt);
        await sessionVault.delete(_keyRemoteUserJson);
        return null;
      }
      try {
        final Map<String, Object?> decoded =
            jsonDecode(cachedUser) as Map<String, Object?>;
        return AppUser.fromMap(decoded);
      } catch (_) {
        return null;
      }
    }

    final String? userId = await sessionVault.read(_keyActiveUserId);
    if (userId == null || userId.isEmpty) return null;

    final Database db = await database.database;
    final List<Map<String, Object?>> rows = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: <Object?>[userId],
      limit: 1,
    );
    if (rows.isEmpty) {
      await sessionVault.delete(_keyActiveUserId);
      return null;
    }
    return AppUser.fromMap(rows.first);
  }

  @override
  Future<AuthRegistrationOutcome> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final String cleanName = fullName.trim();
    final String cleanEmail = email.trim().toLowerCase();

    final String? nameErr = AppValidators.validateFullName(cleanName);
    if (nameErr != null) throw AppException(nameErr);

    final String? emailErr = AppValidators.validateEmail(cleanEmail);
    if (emailErr != null) throw AppException(emailErr);

    final String? pwErr = AppValidators.validatePassword(
      password,
      email: cleanEmail,
    );
    if (pwErr != null) throw AppException(pwErr);

    if (config.mode == DataBackendMode.remoteApi) {
      final Map<String, Object?> res = await _remote.postJson(
        '/auth/register',
        body: <String, Object?>{
          'fullName': cleanName,
          'email': cleanEmail,
          'password': password,
        },
      );
      final Map<String, Object?> userMap = res['user']! as Map<String, Object?>;
      final String token = res['token']! as String;
      final String recoveryKey = res['recoveryKey']! as String;
      final AppUser user = AppUser.fromMap(userMap);

      await sessionVault.write(_keyRemoteJwt, token);
      await sessionVault.write(_keyRemoteUserJson, jsonEncode(userMap));
      return AuthRegistrationOutcome(user: user, recoveryKey: recoveryKey);
    }

    final Database db = await database.database;
    final List<Map<String, Object?>> existing = await db.query(
      'users',
      columns: <String>['id'],
      where: 'email = ?',
      whereArgs: <Object?>[cleanEmail],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      throw AppException(
        tr('Bu e-posta adresi ile kayıtlı bir hesap zaten bulunuyor.'),
      );
    }

    final String id = _uuid.v4();
    final String recoveryKey = PasswordHasher.generateRecoveryKey();
    final String passwordHash = PasswordHasher.hashSecret(
      password,
      salt: PasswordHasher.generateSalt(),
      iterations: pbkdf2Iterations,
    );
    final String recoveryHash = PasswordHasher.hashSecret(
      PasswordHasher.normalizeRecoveryKey(recoveryKey),
      salt: PasswordHasher.generateSalt(),
      iterations: pbkdf2Iterations,
    );
    final DateTime now = DateTime.now();

    await db.insert('users', <String, Object?>{
      'id': id,
      'full_name': cleanName,
      'email': cleanEmail,
      'password_hash': passwordHash,
      'recovery_hash': recoveryHash,
      'failed_attempts': 0,
      'locked_until': null,
      'created_at': now.toIso8601String(),
    });

    await sessionVault.write(_keyActiveUserId, id);

    final AppUser user = AppUser(
      id: id,
      fullName: cleanName,
      email: cleanEmail,
      createdAt: now,
    );
    return AuthRegistrationOutcome(user: user, recoveryKey: recoveryKey);
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    final String cleanEmail = email.trim().toLowerCase();
    final String? emailErr = AppValidators.validateEmail(cleanEmail);
    if (emailErr != null) throw AppException(emailErr);
    if (password.isEmpty) {
      throw AppException(tr('Şifrenizi giriniz.'));
    }

    if (config.mode == DataBackendMode.remoteApi) {
      final Map<String, Object?> res = await _remote.postJson(
        '/auth/login',
        body: <String, Object?>{'email': cleanEmail, 'password': password},
      );
      final Map<String, Object?> userMap = res['user']! as Map<String, Object?>;
      final String token = res['token']! as String;
      await sessionVault.write(_keyRemoteJwt, token);
      await sessionVault.write(_keyRemoteUserJson, jsonEncode(userMap));
      return AppUser.fromMap(userMap);
    }

    final Database db = await database.database;
    final List<Map<String, Object?>> rows = await db.query(
      'users',
      where: 'email = ?',
      whereArgs: <Object?>[cleanEmail],
      limit: 1,
    );

    if (rows.isEmpty) {
      throw AppException(tr('E-posta adresi veya şifre hatalı.'));
    }

    final Map<String, Object?> row = rows.first;
    final String? lockedUntilRaw = row['locked_until'] as String?;
    if (lockedUntilRaw != null) {
      final DateTime lockedUntil = DateTime.parse(lockedUntilRaw);
      if (lockedUntil.isAfter(DateTime.now())) {
        final int remainingSec = lockedUntil
            .difference(DateTime.now())
            .inSeconds;
        final int mins = (remainingSec / 60).ceil();
        throw AppException(
          tr(
            'Çok sayıda hatalı giriş denemesi yapıldı. Lütfen {0} dakika sonra tekrar deneyiniz.',
            <Object?>[mins],
          ),
        );
      }
    }

    final String storedHash = row['password_hash']! as String;
    final bool verified = PasswordHasher.verifySecret(password, storedHash);
    if (!verified) {
      final int attempts = ((row['failed_attempts'] as int?) ?? 0) + 1;
      String? nextLock;
      if (attempts >= AppConfig.maxFailedLoginAttempts) {
        nextLock = DateTime.now()
            .add(AppConfig.lockoutDuration)
            .toIso8601String();
      }
      await db.update(
        'users',
        <String, Object?>{
          'failed_attempts': attempts,
          'locked_until': nextLock,
        },
        where: 'id = ?',
        whereArgs: <Object?>[row['id']],
      );
      throw AppException(tr('E-posta adresi veya şifre hatalı.'));
    }

    await db.update(
      'users',
      <String, Object?>{'failed_attempts': 0, 'locked_until': null},
      where: 'id = ?',
      whereArgs: <Object?>[row['id']],
    );

    final AppUser user = AppUser.fromMap(row);
    await sessionVault.write(_keyActiveUserId, user.id);
    return user;
  }

  @override
  Future<String> resetPasswordWithRecoveryKey({
    required String email,
    required String recoveryKey,
    required String newPassword,
  }) async {
    final String cleanEmail = email.trim().toLowerCase();
    final String? emailErr = AppValidators.validateEmail(cleanEmail);
    if (emailErr != null) throw AppException(emailErr);

    final String normalizedKey = PasswordHasher.normalizeRecoveryKey(
      recoveryKey,
    );
    if (normalizedKey.length < 10) {
      throw AppException(
        tr(
          'Kayıt sırasında verilen 12 haneli kurtarma anahtarını eksiksiz giriniz.',
        ),
      );
    }

    final String? pwErr = AppValidators.validatePassword(
      newPassword,
      email: cleanEmail,
    );
    if (pwErr != null) throw AppException(pwErr);

    if (config.mode == DataBackendMode.remoteApi) {
      final Map<String, Object?> res = await _remote.postJson(
        '/auth/forgot-password',
        body: <String, Object?>{
          'email': cleanEmail,
          'recoveryKey': normalizedKey,
          'newPassword': newPassword,
        },
      );
      final String? nextKey = res['recoveryKey'] as String?;
      if (nextKey == null || nextKey.isEmpty) {
        throw AppException(
          tr(
            'Sunucu yeni kurtarma anahtarı döndürmedi. Lütfen yöneticinize başvurunuz.',
          ),
        );
      }
      return nextKey;
    }

    final Database db = await database.database;
    final List<Map<String, Object?>> rows = await db.query(
      'users',
      where: 'email = ?',
      whereArgs: <Object?>[cleanEmail],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw AppException(
        tr('E-posta adresi veya kurtarma anahtarı doğrulanamadı.'),
      );
    }

    final Map<String, Object?> row = rows.first;
    final String storedRecoveryHash = row['recovery_hash']! as String;
    if (!PasswordHasher.verifySecret(normalizedKey, storedRecoveryHash)) {
      throw AppException(
        tr('E-posta adresi veya kurtarma anahtarı doğrulanamadı.'),
      );
    }

    final String nextPasswordHash = PasswordHasher.hashSecret(
      newPassword,
      salt: PasswordHasher.generateSalt(),
      iterations: pbkdf2Iterations,
    );
    // Kurtarma anahtarı tek kullanımlıktır: yenisi üretilip özetlenir
    final String nextRecoveryKey = PasswordHasher.generateRecoveryKey();
    final String nextRecoveryHash = PasswordHasher.hashSecret(
      PasswordHasher.normalizeRecoveryKey(nextRecoveryKey),
      salt: PasswordHasher.generateSalt(),
      iterations: pbkdf2Iterations,
    );

    await db.update(
      'users',
      <String, Object?>{
        'password_hash': nextPasswordHash,
        'recovery_hash': nextRecoveryHash,
        'failed_attempts': 0,
        'locked_until': null,
      },
      where: 'id = ?',
      whereArgs: <Object?>[row['id']],
    );
    return nextRecoveryKey;
  }

  @override
  Future<void> changePassword({
    required String userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    if (config.mode == DataBackendMode.remoteApi) {
      final String? token = await sessionVault.read(_keyRemoteJwt);
      final Map<String, Object?> res = await _remote.postJson(
        '/auth/change-password',
        token: token,
        body: <String, Object?>{
          'currentPassword': currentPassword,
          'newPassword': newPassword,
        },
      );
      // Sunucu eski jetonları iptal eder; yenisi saklanmazsa oturum düşer
      final Object? nextToken = res['token'];
      if (nextToken is String && nextToken.isNotEmpty) {
        await sessionVault.write(_keyRemoteJwt, nextToken);
      }
      return;
    }

    final Database db = await database.database;
    final List<Map<String, Object?>> rows = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: <Object?>[userId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw AppException(tr('Kullanıcı hesabı bulunamadı.'));
    }

    final Map<String, Object?> row = rows.first;
    final String email = row['email']! as String;
    final String storedHash = row['password_hash']! as String;

    if (!PasswordHasher.verifySecret(currentPassword, storedHash)) {
      throw AppException(tr('Mevcut şifreniz hatalı.'));
    }

    final String? pwErr = AppValidators.validatePassword(
      newPassword,
      email: email,
    );
    if (pwErr != null) throw AppException(pwErr);

    if (currentPassword == newPassword) {
      throw AppException(tr('Yeni şifreniz mevcut şifrenizle aynı olamaz.'));
    }

    final String nextHash = PasswordHasher.hashSecret(
      newPassword,
      salt: PasswordHasher.generateSalt(),
      iterations: pbkdf2Iterations,
    );
    await db.update(
      'users',
      <String, Object?>{'password_hash': nextHash},
      where: 'id = ?',
      whereArgs: <Object?>[userId],
    );
  }

  @override
  Future<void> signOut() async {
    if (config.mode == DataBackendMode.remoteApi) {
      final String? token = await sessionVault.read(_keyRemoteJwt);
      if (token != null) {
        try {
          await _remote.postJson(
            '/auth/logout',
            token: token,
            body: const <String, Object?>{},
          );
        } catch (_) {
          // Ağ çevrimdışı olsa bile cihaz üzerindeki jetonu temizle
        }
      }
      await sessionVault.delete(_keyRemoteJwt);
      await sessionVault.delete(_keyRemoteUserJson);
      return;
    }

    await sessionVault.delete(_keyActiveUserId);
  }
}
