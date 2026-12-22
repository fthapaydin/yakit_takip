import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/data/datasources/local/app_database.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/data/repositories/hybrid_auth_repository.dart';
import 'package:yakit_takip/data/repositories/hybrid_fleet_repository.dart';
import 'package:yakit_takip/domain/entities/app_user.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/entities/glovebox_profile.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/fuel_analysis_engine.dart';
import 'package:yakit_takip/domain/services/verified_vehicle_passport_service.dart';

void main() {
  sqfliteFfiInit();

  test('Dijital Torpido Lastik KM Sayacı ve Fiyat/Plaka Gizlemeli Ekspertiz Karnesi doğru çalışır', () async {
    final AppDatabase db = AppDatabase(
      factory: databaseFactoryFfi,
      customPath: inMemoryDatabasePath,
    );
    final InMemorySessionVault vault = InMemorySessionVault();
    const AppConfig cfg = AppConfig(mode: DataBackendMode.localSecure);

    final HybridAuthRepository authRepo = HybridAuthRepository(
      database: db,
      sessionVault: vault,
      config: cfg,
      pbkdf2Iterations: 600,
    );
    final HybridFleetRepository fleetRepo = HybridFleetRepository(
      database: db,
      sessionVault: vault,
      config: cfg,
    );

    final AuthRegistrationOutcome auth = await authRepo.register(
      fullName: 'Fatih Test',
      email: 'v4@yakit.com',
      password: 'Guclu#Sifre94',
    );

    final Vehicle vehicle = await fleetRepo.createVehicle(
      ownerId: auth.user.id,
      name: 'VW Passat 2.0 TDI',
      plate: '34 ABC 123',
      fuelType: FuelType.diesel,
      initialKm: 120000,
      tankCapacityLiters: 66,
    );

    // Dijital torpido ve kışlık lastik kaydı (125.000 km'de takıldı)
    await fleetRepo.saveGloveboxProfile(
      VehicleGloveboxProfile(
        vehicleId: vehicle.id,
        ownerId: auth.user.id,
        engineOilSpec: '5W-30 Castrol LL',
        oilCapacityLiters: '4,7 L',
        tireSizeAndPressure: '215/55 R17 • 34 PSI',
        activeTireSeason: TireSeasonType.winter,
        tireMountedAtKm: 125000,
        roadsideAssistancePhone: '0850 222 00 00',
      ),
    );

    final VehicleGloveboxProfile? savedProfile = await fleetRepo
        .getGloveboxProfile(ownerId: auth.user.id, vehicleId: vehicle.id);
    expect(savedProfile, isNotNull);
    expect(savedProfile!.drivenKmOnCurrentTires(139250), 14250);

    // İki yakıt kaydı + bir periyodik bakım ekle
    await fleetRepo.addFuelEntry(
      ownerId: auth.user.id,
      vehicleId: vehicle.id,
      odometerKm: 138500,
      liters: 44.0,
      pricePerLiter: 46.0,
      totalCost: 2024.0,
      isFullTank: true,
      odometerImagePath: '/mock/kadran1.jpg',
      recordedAt: DateTime(2026, 12, 1),
    );
    await fleetRepo.addFuelEntry(
      ownerId: auth.user.id,
      vehicleId: vehicle.id,
      odometerKm: 139250,
      liters: 48.0,
      pricePerLiter: 46.5,
      totalCost: 2232.0,
      isFullTank: true,
      odometerImagePath: '/mock/kadran2.jpg',
      recordedAt: DateTime(2026, 12, 15),
    );
    await fleetRepo.addExpense(
      ownerId: auth.user.id,
      vehicleId: vehicle.id,
      category: ExpenseCategory.maintenance,
      title: '135.000 Yağ & Filtre Bakımı',
      amount: 6500.0,
      odometerKm: 135000,
      recordedAt: DateTime(2026, 11, 20),
    );

    final List<FuelEntry> entries = await fleetRepo.listFuelEntries(
      ownerId: auth.user.id,
      vehicleId: vehicle.id,
    );
    final List<VehicleExpense> expenses = await fleetRepo.listExpenses(
      ownerId: auth.user.id,
      vehicleId: vehicle.id,
    );
    final List<AnalyzedFuelEntry> analyzed = FuelAnalysisEngine.analyzeEntries(
      entries,
    );
    final VehicleFuelSummary summary = FuelAnalysisEngine.summarize(
      entries,
      expenses: expenses,
    );

    final String report =
        VerifiedVehiclePassportService.generateShareableReport(
          vehicle: vehicle,
          summary: summary,
          analyzedEntries: analyzed,
          expenses: expenses,
          glovebox: savedProfile,
          hidePlate: true,
          hideFinancialAmounts: true,
        );

    expect(report, contains('34 *** 23'));
    expect(report, isNot(contains('34 ABC 123')));
    expect(report, isNot(contains('6.500,00 ₺')));
    expect(report, contains('14.250 km'));
    expect(report, contains('%100 kadran/fiş görselli'));

    await db.close();
  });
}
