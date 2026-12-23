import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/data/datasources/local/app_database.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/data/repositories/hybrid_auth_repository.dart';
import 'package:yakit_takip/data/repositories/hybrid_fleet_repository.dart';
import 'package:yakit_takip/data/services/photo_store.dart';
import 'package:yakit_takip/domain/entities/app_user.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/backup_codec.dart';
import 'package:yakit_takip/presentation/providers/auth_provider.dart';
import 'package:yakit_takip/presentation/providers/backup_provider.dart';
import 'package:yakit_takip/presentation/providers/fleet_provider.dart';

class _SignedIn extends AuthController {
  _SignedIn(this.id);
  final String id;
  @override
  AuthState build() => AuthState(
    isInitializing: false,
    user: AppUser(
      id: id,
      fullName: 'Deneme',
      email: 'a@ornek.com',
      createdAt: DateTime(2026),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  /// Boş bir telefon: kendi veritabanı ve hesabı.
  Future<(ProviderContainer, HybridFleetRepository, String)> phone() async {
    final Directory dir = await Directory.systemTemp.createTemp('kontak');
    final AppDatabase db = AppDatabase(
      factory: databaseFactoryFfiNoIsolate,
      customPath: '${dir.path}/kayit.db',
    );
    final InMemorySessionVault vault = InMemorySessionVault();
    const AppConfig config = AppConfig();
    final String owner =
        (await HybridAuthRepository(
              database: db,
              sessionVault: vault,
              config: config,
              pbkdf2Iterations: 1000,
            ).register(
              fullName: 'Deneme Hesap',
              email: 'a@ornek.com',
              password: 'Guclu#Sifre94',
            ))
            .user
            .id;
    final ProviderContainer c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sessionVaultProvider.overrideWithValue(vault),
        authControllerProvider.overrideWith(() => _SignedIn(owner)),
      ],
    );
    addTearDown(() async {
      c.dispose();
      await db.close();
      await dir.delete(recursive: true);
    });
    return (
      c,
      HybridFleetRepository(database: db, sessionVault: vault, config: config),
      owner,
    );
  }

  test('yedek bütün araçları, sürücüyü ve torpidoyu taşır', () async {
    final (ProviderContainer old, HybridFleetRepository repo, String me) =
        await phone();
    final FleetController f = old.read(fleetControllerProvider.notifier);
    final Driver driver = await repo.createDriver(
      ownerId: me,
      fullName: 'Ayşe Yılmaz',
    );
    for (final (String plate, int km) in <(String, int)>[
      ('34 ABC 123', 1000),
      ('06 KN 4521', 5000),
    ]) {
      final Vehicle v = await repo.createVehicle(
        ownerId: me,
        name: 'Araç $plate',
        plate: plate,
        fuelType: FuelType.diesel,
        initialKm: km,
      );
      await repo.addFuelEntry(
        ownerId: me,
        vehicleId: v.id,
        driverId: driver.id,
        odometerKm: km + 500,
        liters: 30,
        pricePerLiter: 45,
        totalCost: 1350,
        isFullTank: true,
        recordedAt: DateTime(2026, 10, 1),
      );
      // Aynı gün iki geçiş: ikisi de gerçek
      for (int i = 0; i < 2; i++) {
        await repo.addExpense(
          ownerId: me,
          vehicleId: v.id,
          category: ExpenseCategory.toll,
          title: 'HGS',
          amount: 50,
          recordedAt: DateTime(2026, 10, 2),
        );
      }
      await repo.addReminder(
        ownerId: me,
        vehicleId: v.id,
        type: ReminderType.values.first,
        title: 'Muayene',
        targetDate: DateTime(2027, 5, 1),
      );
      await f.saveGloveboxProfile(vehicleId: v.id, engineOilSpec: '5W-30');
    }
    final String json = await f.buildBackup();

    final (ProviderContainer fresh, HybridFleetRepository copy, String you) =
        await phone();
    final FleetController g = fresh.read(fleetControllerProvider.notifier);
    final ImportReport first = await g.restoreBackupJson(json);
    // Sürücü + araç başına dolum, 2 gider, hatırlatıcı, torpido
    expect(first.imported, 1 + 2 * 5);
    expect((first.duplicates, first.rejected), (0, 0));

    final List<Vehicle> vehicles = await copy.listVehicles(you);
    expect(vehicles, hasLength(2));
    for (final Vehicle v in vehicles) {
      final FuelEntry fill = (await copy.listFuelEntries(
        ownerId: you,
        vehicleId: v.id,
      )).single;
      expect(fill.driverName, 'Ayşe Yılmaz');
      expect(
        await copy.listExpenses(ownerId: you, vehicleId: v.id),
        hasLength(2),
      );
      expect(
        (await copy.getGloveboxProfile(
          ownerId: you,
          vehicleId: v.id,
        ))?.engineOilSpec,
        '5W-30',
      );
    }

    final ImportReport again = await g.restoreBackupJson(json);
    expect((again.imported, again.rejected), (0, 0));
    expect(again.duplicates, 2 * 4);
  });

  test('son yedek tarihi hesapla hatırlanır', () async {
    final (ProviderContainer c, _, _) = await phone();
    expect(await c.read(lastBackupProvider.future), isNull);
    await c.read(lastBackupProvider.notifier).mark(DateTime(2026, 12, 23));
    c.invalidate(lastBackupProvider);
    expect(await c.read(lastBackupProvider.future), DateTime(2026, 12, 23));
  });

  test('uygulama klasörü taşınınca fotoğraf yine bulunur', () async {
    final Directory root = await Directory.systemTemp.createTemp('kontak');
    addTearDown(() => root.delete(recursive: true));
    String current = 'eski';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall _) async => '${root.path}/$current',
        );
    await PhotoStore.locate();
    final String path = await PhotoStore.save(
      Uint8List.fromList(<int>[1, 2, 3]),
    );
    expect(PhotoStore.exists(path), isTrue);

    await Directory('${root.path}/eski').rename('${root.path}/yeni');
    current = 'yeni';
    await PhotoStore.locate();
    expect(PhotoStore.exists(path), isTrue);
    expect(await PhotoStore.read(path), <int>[1, 2, 3]);
    PhotoStore.delete(path);
    expect(PhotoStore.exists(path), isFalse);
  });
}
