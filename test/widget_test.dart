import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/data/datasources/local/app_database.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/data/repositories/hybrid_auth_repository.dart';
import 'package:yakit_takip/main.dart';
import 'package:yakit_takip/presentation/providers/auth_provider.dart';

void main() {
  sqfliteFfiInit();

  Future<InMemorySessionVault> start(
    WidgetTester tester, {
    required Locale device,
    InMemorySessionVault? vault,
  }) async {
    tester.platformDispatcher.localeTestValue = device;
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    addTearDown(() => L10n.current = AppLanguage.turkish);
    final AppDatabase testDb = AppDatabase(
      factory: databaseFactoryFfi,
      customPath: inMemoryDatabasePath,
    );
    addTearDown(testDb.close);
    final InMemorySessionVault testVault = vault ?? InMemorySessionVault();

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
    return testVault;
  }

  testWidgets('karşılama sayfasından kayıt ve giriş formlarına gidilir', (
    WidgetTester tester,
  ) async {
    await start(tester, device: const Locale('tr', 'TR'));

    expect(find.text('Fişi çekin,\nyakıtı yazsın.'), findsOneWidget);
    await tester.tap(find.text('Hesap oluştur'));
    await tester.pumpAndSettle();
    expect(find.text('8+ karakter'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Giriş yap'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();
    expect(find.text('Şifremi unuttum'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Fişi çekin,\nyakıtı yazsın.'), findsOneWidget);
  });

  testWidgets('dil telefondan alınır, seçilince değişir ve hatırlanır', (
    WidgetTester tester,
  ) async {
    final InMemorySessionVault vault = await start(
      tester,
      device: const Locale('de', 'DE'),
    );
    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('₺1,993.25'), findsOneWidget);

    await tester.tap(find.text('TR'));
    await tester.pumpAndSettle();
    expect(find.text('Hesap oluştur'), findsOneWidget);
    expect(find.text('1.993,25 ₺'), findsOneWidget);

    // Yeniden açılışta telefonun dili değil, seçilen dil gelir
    await tester.pumpWidget(const SizedBox());
    await start(tester, device: const Locale('de', 'DE'), vault: vault);
    expect(find.text('Hesap oluştur'), findsOneWidget);
  });

  testWidgets('küçük ekran ve büyük yazıda karşılama taşmaz', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester, device: const Locale('en', 'US'));
    await tester.scrollUntilVisible(find.text('Sign in'), 100);
    expect(tester.takeException(), isNull);
  });
}
