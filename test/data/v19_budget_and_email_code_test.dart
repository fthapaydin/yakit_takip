import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/data/datasources/local/app_database.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/data/datasources/remote/remote_api_client.dart';
import 'package:yakit_takip/data/repositories/hybrid_auth_repository.dart';
import 'package:yakit_takip/data/repositories/hybrid_fleet_repository.dart';
import 'package:yakit_takip/domain/entities/app_user.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/presentation/providers/auth_provider.dart';
import 'package:yakit_takip/presentation/providers/fleet_provider.dart';

class _SignedIn extends AuthController {
  _SignedIn(this.id);
  final String id;
  @override
  AuthState build() => AuthState(
    isInitializing: false,
    user: AppUser(
      id: id,
      fullName: 'Örnek',
      email: 'ornek@kontak.test',
      createdAt: DateTime(2026),
    ),
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    L10n.current = AppLanguage.turkish;
  });

  Future<String> account(AppDatabase db) async =>
      (await HybridAuthRepository(
            database: db,
            sessionVault: InMemorySessionVault(),
            config: const AppConfig(),
            pbkdf2Iterations: 10,
          ).register(
            fullName: 'Örnek Kullanıcı',
            email: 'ornek@kontak.test',
            password: 'Guclu#Sifre94',
          ))
          .user
          .id;

  HybridFleetRepository fleet(AppDatabase db) => HybridFleetRepository(
    database: db,
    sessionVault: InMemorySessionVault(),
    config: const AppConfig(),
  );

  test('eski veritabanına bütçe alanı eklenir, araç kaybolmaz', () async {
    final Directory dir = Directory.systemTemp.createTempSync('kontak_v5');
    addTearDown(() => dir.deleteSync(recursive: true));
    AppDatabase open() => AppDatabase(
      factory: databaseFactoryFfi,
      customPath: '${dir.path}/eski.db',
    );
    AppDatabase db = open();
    final String owner = await account(db);
    final Vehicle v = await fleet(db).createVehicle(
      ownerId: owner,
      name: 'Clio',
      plate: '34 ABC 123',
      fuelType: FuelType.diesel,
      initialKm: 1000,
    );
    final Database raw = await db.database;
    await raw.execute('ALTER TABLE vehicles DROP COLUMN monthly_budget');
    await raw.execute('ALTER TABLE vehicles DROP COLUMN vehicle_type');
    await raw.execute('PRAGMA user_version = 4');
    await db.close();

    db = open();
    expect((await fleet(db).listVehicles(owner)).single.monthlyBudget, isNull);
    Future<double?> save(double? budget) async {
      await fleet(db).updateVehicle(
        ownerId: owner,
        vehicleId: v.id,
        name: 'Clio',
        plate: '34 ABC 123',
        fuelType: FuelType.diesel,
        initialKm: 1000,
        monthlyBudget: budget,
      );
      return (await fleet(db).listVehicles(owner)).single.monthlyBudget;
    }

    expect(await save(5000), 5000);
    expect(await save(null), isNull);
    await expectLater(save(0.5), throwsA(isA<AppException>()));
    await db.close();
  });

  test('gider bütçeyi aşırınca bir kez uyarılır', () async {
    final AppDatabase db = AppDatabase(
      factory: databaseFactoryFfi,
      customPath: inMemoryDatabasePath,
    );
    final String owner = await account(db);
    final Vehicle v = await fleet(db).createVehicle(
      ownerId: owner,
      name: 'Clio',
      plate: '34 ABC 123',
      fuelType: FuelType.diesel,
      initialKm: 1000,
      monthlyBudget: 1000,
    );
    final ProviderContainer c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sessionVaultProvider.overrideWithValue(InMemorySessionVault()),
        authControllerProvider.overrideWith(() => _SignedIn(owner)),
      ],
    );
    addTearDown(c.dispose);
    final FleetController f = c.read(fleetControllerProvider.notifier);
    await f.refreshAll();
    Future<String?> spend(double amount) async {
      c.read(budgetNoticeProvider.notifier).show(null);
      await f.addExpense(
        vehicleId: v.id,
        category: ExpenseCategory.toll,
        title: 'HGS',
        amount: amount,
        recordedAt: DateTime.now(),
      );
      return c.read(budgetNoticeProvider);
    }

    expect(await spend(500), isNull);
    expect(
      await spend(350),
      'Aylık bütçenin %85 kadarı harcandı, 150,00 ₺ kaldı.',
    );
    expect(await spend(50), isNull);
    expect(await spend(200), 'Aylık bütçe aşıldı: 100,00 ₺ fazla.');
    expect(await spend(10), isNull);
    await db.close();
  });

  test('sunucu kod isterse oturum ancak doğru kodla açılır', () async {
    final InMemorySessionVault vault = InMemorySessionVault();
    final List<(String, Object?)> sent = <(String, Object?)>[];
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
          final Map<String, Object?> body =
              jsonDecode(r.body) as Map<String, Object?>;
          sent.add((r.url.pathSegments.last, body));
          http.Response reply(int status, Object o) => http.Response(
            jsonEncode(o),
            status,
            headers: <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
          return switch (r.url.pathSegments.last) {
            'register' => reply(202, <String, Object?>{
              'verificationRequired': true,
              'ticket': 'bilet',
              'email': body['email'],
              'minutes': 15,
            }),
            'verify-email' when body['code'] == '123456' => reply(
              201,
              <String, Object?>{
                'user': <String, Object?>{
                  'id': 'u',
                  'fullName': 'Örnek Kullanıcı',
                  'email': 'ornek@kontak.test',
                  'createdAt': '2026-01-01T00:00:00Z',
                },
                'token': 'jeton',
                'recoveryKey': 'ANAHTAR',
              },
            ),
            'verify-email' => reply(400, <String, Object?>{
              'error': 'Kod hatalı. E-postanızdaki 6 haneyi yazın.',
            }),
            _ => reply(200, <String, Object?>{'sent': true, 'minutes': 15}),
          };
        }),
      ),
    );
    final ProviderContainer c = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(c.dispose);
    final AuthController auth = c.read(authControllerProvider.notifier);
    await auth.register(
      fullName: 'Örnek Kullanıcı',
      email: 'ornek@kontak.test',
      password: 'Guclu#Sifre94',
    );
    final EmailCodeRequired pending = c.read(authControllerProvider).emailCode!;
    expect(pending.ticket, 'bilet');
    expect(c.read(authControllerProvider).user, isNull);
    expect(await vault.read('remote_jwt_token'), isNull);
    expect((sent.first.$2! as Map<String, Object?>)['language'], 'tr');

    expect(await auth.verifyEmail(ticket: 'bilet', code: '000000'), isFalse);
    expect(
      c.read(authControllerProvider).errorMessage,
      'Kod hatalı. E-postanızdaki 6 haneyi yazın.',
    );
    expect(await auth.resendCode('bilet'), isTrue);
    expect(await auth.verifyEmail(ticket: 'bilet', code: '123456'), isTrue);
    expect(c.read(authControllerProvider).user!.id, 'u');
    expect(c.read(authControllerProvider).pendingRecoveryKey, 'ANAHTAR');
    expect(await vault.read('remote_jwt_token'), 'jeton');
  });
}
