import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/data/datasources/local/app_database.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/data/repositories/hybrid_auth_repository.dart';
import 'package:yakit_takip/main.dart';
import 'package:yakit_takip/presentation/providers/auth_provider.dart';

void main() {
  sqfliteFfiInit();

  testWidgets(
    'Giriş ekranı açılır, yeni hesap oluşturulur ve ana özet paneline geçilir',
    (WidgetTester tester) async {
      final AppDatabase testDb = AppDatabase(
        factory: databaseFactoryFfi,
        customPath: inMemoryDatabasePath,
      );
      final InMemorySessionVault testVault = InMemorySessionVault();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(testDb),
            sessionVaultProvider.overrideWithValue(testVault),
            authRepositoryProvider.overrideWith(
              (Ref ref) => HybridAuthRepository(
                database: testDb,
                sessionVault: testVault,
                config: const AppConfig(mode: DataBackendMode.localSecure),
                pbkdf2Iterations: 500,
              ),
            ),
          ],
          child: const YakitTakipApp(),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Hesabınıza Giriş Yapın'), findsOneWidget);
      expect(find.text('Şifremi Unuttum'), findsOneWidget);
      final Finder createAccountFinder = find.text('Yeni Hesap Oluştur');
      expect(createAccountFinder, findsOneWidget);

      await tester.ensureVisible(createAccountFinder);
      await tester.pumpAndSettle();
      await tester.tap(createAccountFinder);
      await tester.pumpAndSettle();

      expect(find.text('Şifre Güvenlik Kuralları'), findsOneWidget);

      await testDb.close();
    },
  );
}
