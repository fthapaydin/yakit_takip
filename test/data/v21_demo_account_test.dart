import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/data/datasources/local/app_database.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/data/repositories/hybrid_auth_repository.dart';
import 'package:yakit_takip/data/repositories/hybrid_fleet_repository.dart';
import 'package:yakit_takip/domain/entities/app_user.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/fuel_analysis_engine.dart';

void main() {
  sqfliteFfiInit();
  const AppConfig config = AppConfig(mode: DataBackendMode.localSecure);
  late HybridAuthRepository auth;
  late HybridFleetRepository fleet;

  setUp(() {
    final AppDatabase db = AppDatabase(
      factory: databaseFactoryFfi,
      customPath: inMemoryDatabasePath,
    );
    final InMemorySessionVault vault = InMemorySessionVault();
    auth = HybridAuthRepository(
      database: db,
      sessionVault: vault,
      config: config,
      pbkdf2Iterations: 1500,
    );
    fleet = HybridFleetRepository(
      database: db,
      sessionVault: vault,
      config: config,
    );
  });

  // Google Play formuna yazılan bilgiler (magaza/formlar.md)
  Future<AppUser> demo() =>
      auth.signIn(email: ' Review@Example.com ', password: 'Kontak#2026');

  test('demo hesap kayıt olmadan açılır, örnek kayıtları doludur', () async {
    final AppUser user = await demo();
    expect((await auth.restoreSession())?.id, user.id);

    final List<Vehicle> vehicles = await fleet.listVehicles(user.id);
    expect(vehicles, hasLength(2));
    for (final Vehicle v in vehicles) {
      final List<FuelEntry> fuel = await fleet.listFuelEntries(
        ownerId: user.id,
        vehicleId: v.id,
      );
      expect(fuel.length, greaterThanOrEqualTo(9));
      expect(
        FuelAnalysisEngine.summarize(fuel).averageConsumptionPer100Km,
        inInclusiveRange(4, 12),
      );
      expect(
        await fleet.listExpenses(ownerId: user.id, vehicleId: v.id),
        isNotEmpty,
      );
      expect(
        await fleet.listReminders(ownerId: user.id, vehicleId: v.id),
        isNotEmpty,
      );
    }
  });

  test('çıkıp yeniden girince aynı hesap açılır, kayıtlar ikilenmez', () async {
    final AppUser first = await demo();
    await auth.signOut();
    final AppUser again = await demo();
    expect(again.id, first.id);
    expect(await fleet.listVehicles(first.id), hasLength(2));
  });

  test('yanlış şifre demo hesabı açmaz', () async {
    await expectLater(
      auth.signIn(email: 'review@example.com', password: 'Kontak#2025'),
      throwsA(isA<AppException>()),
    );
    expect(await auth.restoreSession(), isNull);
  });
}
