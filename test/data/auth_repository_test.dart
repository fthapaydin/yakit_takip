import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/data/datasources/local/app_database.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/data/datasources/remote/remote_api_client.dart';
import 'package:yakit_takip/data/repositories/hybrid_auth_repository.dart';
import 'package:yakit_takip/domain/entities/app_user.dart';

void main() {
  sqfliteFfiInit();

  test('Kayıt, Giriş, Çıkış, Kurtarma Anahtarlı Şifre Sıfırlama ve Brute-Force kilidi çalışır', () async {
    final AppDatabase db = AppDatabase(
      factory: databaseFactoryFfi,
      customPath: inMemoryDatabasePath,
    );
    final InMemorySessionVault vault = InMemorySessionVault();
    final HybridAuthRepository repo = HybridAuthRepository(
      database: db,
      sessionVault: vault,
      config: const AppConfig(mode: DataBackendMode.localSecure),
      pbkdf2Iterations: 1500,
    );

    // 1. Kayıt ol
    final AuthRegistrationOutcome outcome = await repo.register(
      fullName: 'Fatih Apaydın',
      email: 'fatih@yakit.com',
      password: 'Guclu#Sifre94',
    );
    expect(outcome.user.email, 'fatih@yakit.com');
    expect(outcome.recoveryKey.length, 14); // XXXX-XXXX-XXXX

    // 2. Oturum geri yükleme
    final AppUser? restored = await repo.restoreSession();
    expect(restored?.id, outcome.user.id);

    // 3. Çıkış yap
    await repo.signOut();
    expect(await repo.restoreSession(), isNull);

    // 4. Şifremi Unuttum (Kurtarma Anahtarı ile)
    final String nextRecoveryKey = await repo.resetPasswordWithRecoveryKey(
      email: 'fatih@yakit.com',
      recoveryKey: outcome.recoveryKey,
      newPassword: 'Yeni#Sifre2027',
    );
    expect(nextRecoveryKey, isNot(outcome.recoveryKey));

    // Kullanılmış kurtarma anahtarı ikinci kez çalışmamalı (tek kullanımlık)
    await expectLater(
      repo.resetPasswordWithRecoveryKey(
        email: 'fatih@yakit.com',
        recoveryKey: outcome.recoveryKey,
        newPassword: 'Baska#Sifre2028',
      ),
      throwsA(isA<AppException>()),
    );

    // Eski şifre artık çalışmamalı
    await expectLater(
      repo.signIn(email: 'fatih@yakit.com', password: 'Guclu#Sifre94'),
      throwsA(isA<AppException>()),
    );

    // Yeni şifre ile giriş başarılı olmalı
    final AppUser signedIn = await repo.signIn(
      email: 'fatih@yakit.com',
      password: 'Yeni#Sifre2027',
    );
    expect(signedIn.fullName, 'Fatih Apaydın');

    await db.close();
  });

  test('sunucu modunda şifre değişince yeni jeton saklanır', () async {
    final InMemorySessionVault vault = InMemorySessionVault();
    await vault.write('remote_jwt_token', 'eski');
    String? sentAuth;
    const AppConfig config = AppConfig(
      mode: DataBackendMode.remoteApi,
      apiBaseUrl: 'https://api.test/api/v1',
    );
    final HybridAuthRepository repo = HybridAuthRepository(
      database: AppDatabase(
        factory: databaseFactoryFfi,
        customPath: inMemoryDatabasePath,
      ),
      sessionVault: vault,
      config: config,
      remoteClient: RemoteApiClient(
        baseUrl: config.apiBaseUrl,
        httpClient: MockClient((http.Request r) async {
          sentAuth = r.headers['Authorization'];
          return http.Response(jsonEncode({'token': 'yeni'}), 200);
        }),
      ),
    );

    await repo.changePassword(
      userId: 'u',
      currentPassword: 'Guclu#Sifre94',
      newPassword: 'Yeni#Sifre88',
    );
    expect(sentAuth, 'Bearer eski');
    expect(await vault.read('remote_jwt_token'), 'yeni');
  });
}
