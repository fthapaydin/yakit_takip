import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/core/validators/record_rules.dart';
import 'package:yakit_takip/data/datasources/local/app_database.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/data/datasources/remote/remote_api_client.dart';
import 'package:yakit_takip/data/repositories/hybrid_auth_repository.dart';
import 'package:yakit_takip/data/repositories/hybrid_fleet_repository.dart';
import 'package:yakit_takip/domain/entities/app_user.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';

const String _password = 'Guclu#Sifre94';

void main() {
  sqfliteFfiInit();
  late AppDatabase db;
  late HybridAuthRepository auth;
  late HybridFleetRepository fleet;
  late AuthRegistrationOutcome account;

  setUp(() async {
    db = AppDatabase(
      factory: databaseFactoryFfi,
      customPath: inMemoryDatabasePath,
    );
    const AppConfig config = AppConfig(mode: DataBackendMode.localSecure);
    final InMemorySessionVault vault = InMemorySessionVault();
    auth = HybridAuthRepository(
      database: db,
      sessionVault: vault,
      config: config,
      pbkdf2Iterations: 1000,
    );
    fleet = HybridFleetRepository(
      database: db,
      sessionVault: vault,
      config: config,
    );
    account = await auth.register(
      fullName: 'Deneme Hesap',
      email: 'a@ornek.com',
      password: _password,
    );
  });
  tearDown(() => db.close());

  Future<Vehicle> addVehicle({double? tank, int km = 1000}) =>
      fleet.createVehicle(
        ownerId: account.user.id,
        name: 'Clio',
        plate: '34 abc 123',
        fuelType: FuelType.diesel,
        initialKm: km,
        tankCapacityLiters: tank,
      );

  test('araç eklerken ve düzenlerken aynı sınırlar geçerli', () async {
    await expectLater(addVehicle(tank: 1600), throwsA(isA<AppException>()));
    final Vehicle v = await addVehicle(tank: 50);
    expect(v.plate, '34 ABC 123');
    Future<void> edit({int km = 1000, double? tank, String plate = '34ABC1'}) =>
        fleet.updateVehicle(
          ownerId: account.user.id,
          vehicleId: v.id,
          name: 'Clio',
          plate: plate,
          fuelType: FuelType.diesel,
          initialKm: km,
          tankCapacityLiters: tank,
        );
    await edit();
    await expectLater(edit(km: -5), throwsA(isA<AppException>()));
    await expectLater(edit(tank: 1600), throwsA(isA<AppException>()));
    await expectLater(edit(plate: '../34'), throwsA(isA<AppException>()));
  });

  test('gelecekteki ve çok eski gider eklenemez', () async {
    final Vehicle v = await addVehicle();
    Future<void> add(Duration offset) => fleet.addExpense(
      ownerId: account.user.id,
      vehicleId: v.id,
      category: ExpenseCategory.tire,
      title: '',
      amount: 100,
      recordedAt: DateTime.now().add(offset),
    );
    await add(Duration.zero);
    await expectLater(
      add(const Duration(days: 3)),
      throwsA(isA<AppException>()),
    );
    await expectLater(
      add(const Duration(days: -4000)),
      throwsA(isA<AppException>()),
    );
  });

  test('hesap sınırı telefonda da geçerli', () async {
    final Database raw = await db.database;
    final Batch batch = raw.batch();
    for (int i = 0; i < 200; i++) {
      batch.insert('vehicles', <String, Object?>{
        'id': 'v$i',
        'owner_id': account.user.id,
        'name': 'Clio',
        'plate': '34ABC123',
        'fuel_type': 'diesel',
        'initial_km': 0,
        'created_at': DateTime.now().toIso8601String(),
      });
    }
    await batch.commit(noResult: true);
    await expectLater(addVehicle(), throwsA(isA<RecordLimitException>()));
    await fleet.deleteVehicle(ownerId: account.user.id, vehicleId: 'v0');
    await addVehicle();
  });

  test('şifre değiştirme, silme ve kurtarma aynı kilide bağlı', () async {
    Future<void> change(String current) => auth.changePassword(
      userId: account.user.id,
      currentPassword: current,
      newPassword: 'Yeni#Sifre88',
    );
    for (int i = 0; i < 3; i++) {
      await expectLater(change('Yanlis#1a'), throwsA(isA<AppException>()));
    }
    for (int i = 0; i < 2; i++) {
      await expectLater(
        auth.deleteAccount(userId: account.user.id, password: 'Yanlis#1a'),
        throwsA(isA<AppException>()),
      );
    }
    final Matcher locked = throwsA(
      isA<AppException>().having(
        (AppException e) => e.message,
        'ileti',
        contains('dakika'),
      ),
    );
    // Doğru bilgilerle bile süre dolmadan geçilmez
    await expectLater(change(_password), locked);
    await expectLater(
      auth.deleteAccount(userId: account.user.id, password: _password),
      locked,
    );
    await expectLater(
      auth.resetPasswordWithRecoveryKey(
        email: 'a@ornek.com',
        recoveryKey: account.recoveryKey,
        newPassword: 'Yeni#Sifre88',
      ),
      locked,
    );

    final Database raw = await db.database;
    await raw.update('users', <String, Object?>{
      'locked_until': DateTime.now()
          .subtract(const Duration(seconds: 1))
          .toIso8601String(),
    });
    await change(_password);
    expect((await raw.query('users')).first['failed_attempts'], 0);
  });

  test('sunucuya tarih UTC gider, hesap sınırı yanıtı ayrı hatadır', () async {
    const AppConfig config = AppConfig(
      mode: DataBackendMode.remoteApi,
      apiBaseUrl: 'https://api.test/api/v1',
    );
    Map<String, Object?>? sent;
    final HybridFleetRepository remote = HybridFleetRepository(
      database: db,
      sessionVault: InMemorySessionVault(),
      config: config,
      remoteClient: RemoteApiClient(
        baseUrl: config.apiBaseUrl,
        httpClient: MockClient((http.Request r) async {
          sent = jsonDecode(r.body) as Map<String, Object?>;
          return http.Response.bytes(
            utf8.encode('{"error":"En fazla 20000 gider tutulabilir."}'),
            403,
          );
        }),
      ),
    );
    final DateTime at = DateTime(2026, 12, 1, 10, 30);
    await expectLater(
      remote.addExpense(
        ownerId: 'u',
        vehicleId: 'v',
        category: ExpenseCategory.tire,
        title: '',
        amount: 100,
        recordedAt: at,
      ),
      throwsA(isA<RecordLimitException>()),
    );
    expect(sent!['recordedAt'], at.toUtc().toIso8601String());
    expect(sent!['recordedAt'], endsWith('Z'));
  });
}
