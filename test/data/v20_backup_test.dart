import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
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

  test('aynı durakta iki yakıt: kayıt, yedek ve tablo', () async {
    final (ProviderContainer old, HybridFleetRepository repo, String me) =
        await phone();
    final FleetController f = old.read(fleetControllerProvider.notifier);
    // Denetleyici açılırken cihazın dili (İngilizce) seçilir
    L10n.current = AppLanguage.turkish;
    final Vehicle egea = await repo.createVehicle(
      ownerId: me,
      name: 'Egea',
      plate: '34 LPG 34',
      fuelType: FuelType.lpgGasoline,
      initialKm: 0,
    );
    Future<FuelEntry> add(int km, String? fuel, int minute) =>
        repo.addFuelEntry(
          ownerId: me,
          vehicleId: egea.id,
          odometerKm: km,
          liters: 30,
          pricePerLiter: 25,
          totalCost: 750,
          isFullTank: true,
          fuelSubType: fuel,
          recordedAt: DateTime(2026, 10, 1, 9, minute),
        );
    Matcher refused(String text) => throwsA(
      isA<AppException>().having(
        (AppException e) => e.message,
        'message',
        contains(text),
      ),
    );
    const String taken = 'Bu kilometrede bu yakıtla dolum zaten var.';
    await add(1000, 'lpg', 10);
    await expectLater(add(1000, 'lpg', 12), refused(taken));
    await expectLater(add(1000, null, 12), refused('büyük olmalıdır'));
    final FuelEntry petrol = await add(1000, 'gasoline', 5);
    await expectLater(add(1000, 'gasoline', 20), refused(taken));
    await expectLater(add(999, 'gasoline', 20), refused('büyük olmalıdır'));
    Future<void> edit(String fuel) => repo.updateFuelEntry(
      ownerId: me,
      entryId: petrol.id,
      vehicleId: egea.id,
      odometerKm: 1000,
      liters: 31,
      pricePerLiter: 25,
      totalCost: 775,
      isFullTank: true,
      fuelSubType: fuel,
      recordedAt: DateTime(2026, 10, 1, 9, 6),
    );
    await edit('gasoline');
    await expectLater(edit('lpg'), refused(taken));

    final String backup = await f.buildBackup();
    final ImportReport again = await f.restoreBackupJson(backup);
    expect((again.imported, again.duplicates), (0, 2));

    final (ProviderContainer fresh, HybridFleetRepository repo2, String you) =
        await phone();
    final FleetController g = fresh.read(fleetControllerProvider.notifier);
    final ImportReport moved = await g.restoreBackupJson(backup);
    expect((moved.imported, moved.duplicates, moved.rejected), (2, 0, 0));

    // Tablo: iki yakıt da gelir, ikinci seferde eklenmez
    const String csv =
        'Tarih;Km;Yakıt türü;Litre;Birim fiyat;Tutar\n'
        '05.10.2026;1500;LPG;30;25;750\n'
        '05.10.2026;1500;Benzin;10;50;500';
    final ImportReport table = await g.importFuelCsv(csv);
    expect((table.imported, table.rejected), (2, 0));
    expect((await g.importFuelCsv(csv)).duplicates, 2);
    final List<FuelEntry> all = await repo2.listFuelEntries(
      ownerId: you,
      vehicleId: (await repo2.listVehicles(you)).single.id,
    );
    expect(all.map((FuelEntry e) => (e.odometerKm, e.fuelSubType)).toSet(), {
      (1000, 'lpg'),
      (1000, 'gasoline'),
      (1500, 'lpg'),
      (1500, 'gasoline'),
    });
  });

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
