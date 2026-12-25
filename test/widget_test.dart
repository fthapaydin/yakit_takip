import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/data/datasources/local/app_database.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/data/repositories/hybrid_auth_repository.dart';
import 'package:yakit_takip/domain/entities/app_release.dart';
import 'package:yakit_takip/domain/entities/app_user.dart';
import 'package:yakit_takip/domain/services/release_notes.dart';
import 'package:yakit_takip/main.dart';
import 'package:yakit_takip/presentation/providers/auth_provider.dart';
import 'package:yakit_takip/presentation/providers/fleet_provider.dart';
import 'package:yakit_takip/presentation/providers/release_provider.dart';

const List<Locale> _tr = <Locale>[Locale('tr', 'TR')];
const List<Locale> _en = <Locale>[Locale('en', 'US')];

class _RemoteConfig extends AppConfigNotifier {
  @override
  AppConfig build() => const AppConfig(
    mode: DataBackendMode.remoteApi,
    apiBaseUrl: 'https://ornek.test/api/v1',
  );
}

class _SignedIn extends AuthController {
  @override
  AuthState build() => AuthState(
    isInitializing: false,
    user: AppUser(
      id: 'u',
      fullName: 'Test Kullanıcı',
      email: 'test@ornek.com',
      createdAt: DateTime(2026),
    ),
  );
}

class _NoVehicles extends FleetController {
  @override
  FleetState build() => const FleetState();
}

/// Taşma denetimi gerçek harf genişlikleriyle yapılsın.
Future<void> _loadInter() async {
  final FontLoader inter = FontLoader('Inter');
  for (final String w in <String>[
    'Regular',
    'Medium',
    'SemiBold',
    'Bold',
    'ExtraBold',
  ]) {
    inter.addFont(rootBundle.load('assets/fonts/Inter-$w.ttf'));
  }
  await inter.load();
}

void main() {
  sqfliteFfiInit();
  setUpAll(_loadInter);

  Future<InMemorySessionVault> start(
    WidgetTester tester, {
    required List<Locale> device,
    InMemorySessionVault? vault,
    bool firstRun = false,
    AppVersion? lastSeen = kAppVersion,
    Map<String, Object?>? versions,
    bool signedIn = false,
  }) async {
    tester.platformDispatcher.localesTestValue = device;
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    addTearDown(() => L10n.current = AppLanguage.turkish);
    final AppDatabase testDb = AppDatabase(
      factory: databaseFactoryFfi,
      customPath: inMemoryDatabasePath,
    );
    addTearDown(testDb.close);
    final InMemorySessionVault testVault = vault ?? InMemorySessionVault();
    if (!firstRun) {
      await testVault.write(ReleaseMemoryNotifier.lastSeenKey, '$lastSeen');
    }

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
          if (signedIn) ...[
            authControllerProvider.overrideWith(_SignedIn.new),
            fleetControllerProvider.overrideWith(_NoVehicles.new),
          ],
          if (versions != null) ...[
            appConfigProvider.overrideWith(_RemoteConfig.new),
            versionFetcherProvider.overrideWithValue((String url) async {
              expect(url, 'https://ornek.test/api/v1/app-version');
              return versions;
            }),
          ],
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
    await start(tester, device: _tr);

    expect(find.text('Fişi çekin,\nyakıtı yazsın.'), findsOneWidget);
    await tester.ensureVisible(find.text('Hesap oluştur'));
    await tester.pumpAndSettle();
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

  testWidgets('hesapsız başlanır, Garaj hesap açmayı önerir', (
    WidgetTester tester,
  ) async {
    await start(tester, device: _tr);
    await tester.tap(find.text('Hesapsız başla'));
    // Veritabanı gerçek zamanda çalışır
    for (int i = 0; i < 40 && find.text('Garaj').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 250));
    }
    await tester.tap(find.text('Garaj'));
    await tester.pump(const Duration(seconds: 1));
    await tester.scrollUntilVisible(
      find.text('Kayıtlarımı sil'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Hesap oluştur'), findsOneWidget);
    expect(find.text('Şifre değiştir'), findsNothing);
    expect(find.text('Hesabı sil'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dil telefondan alınır, seçilince değişir ve hatırlanır', (
    WidgetTester tester,
  ) async {
    final InMemorySessionVault vault = await start(
      tester,
      device: const <Locale>[Locale('de', 'DE')],
    );
    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('₺1,993.25'), findsOneWidget);

    await tester.tap(find.text('TR'));
    await tester.pumpAndSettle();
    expect(find.text('Hesap oluştur'), findsOneWidget);
    expect(find.text('1.993,25 ₺'), findsOneWidget);

    // Yeniden açılışta telefonun dili değil, seçilen dil gelir
    await tester.pumpWidget(const SizedBox());
    await start(
      tester,
      device: const <Locale>[Locale('de', 'DE')],
      vault: vault,
    );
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
    await start(tester, device: _en);
    await tester.scrollUntilVisible(find.text('Sign in'), 100);
    expect(tester.takeException(), isNull);
  });

  testWidgets('listede Türkçe varsa Türkçe açılır, telefon değişince uyar', (
    WidgetTester tester,
  ) async {
    await start(
      tester,
      device: const <Locale>[Locale('de', 'DE'), Locale('tr', 'DE')],
    );
    expect(find.text('Hesap oluştur'), findsOneWidget);

    tester.platformDispatcher.localesTestValue = _en;
    await tester.pumpAndSettle();
    expect(find.text('Create account'), findsOneWidget);

    // Elle seçilen dil artık telefonu izlemez
    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();
    tester.platformDispatcher.localesTestValue = _tr;
    await tester.pumpAndSettle();
    expect(find.text('Create account'), findsOneWidget);
  });

  testWidgets('tanıtım yalnızca ilk açılışta gelir', (
    WidgetTester tester,
  ) async {
    final InMemorySessionVault vault = await start(
      tester,
      device: _tr,
      firstRun: true,
    );
    expect(find.text('Fişi okur,\nformu doldurur.'), findsOneWidget);
    expect(find.text('1.993,25 ₺'), findsOneWidget);

    await tester.tap(find.text('Devam'));
    await tester.pumpAndSettle();
    expect(find.text('Ne yaktığını\nhesaplar.'), findsOneWidget);

    // Geri tuşu uygulamadan çıkarmaz, önceki sayfaya döner
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Fişi okur,\nformu doldurur.'), findsOneWidget);

    for (int i = 0; i < 3; i++) {
      await tester.tap(find.text('Devam'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Başla'));
    await tester.pumpAndSettle();
    expect(find.text('Hesap oluştur'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await start(tester, device: _tr, vault: vault, firstRun: true);
    expect(find.text('Hesap oluştur'), findsOneWidget);
  });

  testWidgets('tanıtım geçilebilir', (WidgetTester tester) async {
    await start(tester, device: _en, firstRun: true);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Create account'), findsOneWidget);
  });

  testWidgets('güncellemeden sonra yenilikler bir kez gösterilir', (
    WidgetTester tester,
  ) async {
    final InMemorySessionVault vault = await start(
      tester,
      device: _tr,
      lastSeen: const AppVersion(1, 0, 0),
    );
    expect(find.text('Sürüm $kAppVersion'), findsOneWidget);
    await tester.tap(find.text('Devam'));
    await tester.pumpAndSettle();
    expect(find.text('Hesap oluştur'), findsOneWidget);
    expect(await vault.read(ReleaseMemoryNotifier.lastSeenKey), '$kAppVersion');
  });

  testWidgets('desteklenmeyen sürüm güncelleme ekranında durur', (
    WidgetTester tester,
  ) async {
    await start(
      tester,
      device: _tr,
      versions: <String, Object?>{'latest': '99.0.0', 'minimum': '98.0.0'},
    );
    expect(find.text('Güncelleme gerekli'), findsOneWidget);
    expect(find.text('99.0.0'), findsOneWidget);
    expect(find.text('Sonra'), findsNothing);
    expect(find.text('Hesap oluştur'), findsNothing);
  });

  testWidgets('isteğe bağlı güncelleme veya bozuk yanıt açılışı engellemez', (
    WidgetTester tester,
  ) async {
    await start(
      tester,
      device: _tr,
      versions: <String, Object?>{'latest': '99.0.0', 'minimum': 'x'},
    );
    expect(find.text('Hesap oluştur'), findsOneWidget);
  });

  testWidgets('ana sayfada güncelleme satırı; "Sonra" denince yalnız Garajda', (
    WidgetTester tester,
  ) async {
    await start(
      tester,
      device: _tr,
      signedIn: true,
      versions: <String, Object?>{'latest': '99.0.0', 'minimum': null},
    );
    await tester.tap(find.text('99.0.0 sürümü hazır'));
    await tester.pumpAndSettle();
    expect(find.text('Yeni sürüm hazır'), findsOneWidget);
    await tester.tap(find.text('Sonra'));
    await tester.pumpAndSettle();
    expect(find.text('99.0.0 sürümü hazır'), findsNothing);

    await tester.tap(find.text('Garaj'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Tanıtım'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('99.0.0 hazır'), findsOneWidget);
    await tester.ensureVisible(find.text('Yenilikler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yenilikler'));
    await tester.pumpAndSettle();
    expect(find.text('Sürüm $kAppVersion'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tanıtım'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Geç'));
    await tester.pumpAndSettle();
    expect(find.text('Tanıtım'), findsOneWidget);
  });

  testWidgets('geniş ekranda kenar menüsü, dar ekranda alt menü çıkar', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    for (final (Size size, bool wide) in <(Size, bool)>[
      (const Size(1280, 800), true),
      (const Size(900, 600), true),
      (const Size(899, 800), false),
      (const Size(320, 640), false),
    ]) {
      tester.view.physicalSize = size;
      await start(tester, device: _tr, signedIn: true);
      // Marka adı yalnızca kenar menüsündeyken iki yerde yazar
      expect(
        find.text('Kontak'),
        wide ? findsNWidgets(2) : findsOneWidget,
        reason: '$size',
      );
      for (final String tab in <String>['Geçmiş', 'Bakım', 'Rapor', 'Garaj']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size $tab');
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });

  testWidgets('gizlilik politikası kayıt sayfasından açılır', (
    WidgetTester tester,
  ) async {
    await start(tester, device: _tr);
    await tester.ensureVisible(find.text('Hesap oluştur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hesap oluştur'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Gizlilik politikası'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gizlilik politikası'));
    await tester.pumpAndSettle();
    expect(find.text('Kısaca'), findsOneWidget);
  });

  testWidgets('oturumu açık eski kullanıcı tanıtım değil yenilik görür', (
    WidgetTester tester,
  ) async {
    await start(tester, device: _tr, signedIn: true, firstRun: true);
    expect(find.text('Sürüm $kAppVersion'), findsOneWidget);
    await tester.tap(find.text('Devam'));
    await tester.pumpAndSettle();
    expect(find.text('Garaj'), findsOneWidget);
  });

  for (final List<Locale> device in <List<Locale>>[_tr, _en]) {
    testWidgets('küçük ekran ve büyük yazıda yeni ekranlar taşmaz $device', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await start(tester, device: device, firstRun: true);
      for (int i = 0; i < 4; i++) {
        expect(tester.takeException(), isNull);
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(const SizedBox());
      await start(tester, device: device, lastSeen: const AppVersion(1, 0, 0));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await start(
        tester,
        device: device,
        versions: <String, Object?>{'latest': '99.0.0', 'minimum': '98.0.0'},
      );
      expect(tester.takeException(), isNull);
    });
  }
}
