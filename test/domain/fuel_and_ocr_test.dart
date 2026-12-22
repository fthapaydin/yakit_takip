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
import 'package:yakit_takip/domain/services/odometer_ocr_parser.dart';

void main() {
  sqfliteFfiInit();

  group('Kadran OCR Ayrıştırıcı (OdometerOcrParser)', () {
    test('Saat, sıcaklık ve trip değerlerini eleyip gerçek kadran kilometresini bulur', () {
      const String rawClusterText = '''
        09:42
        21.5°C
        TRIP A 642.8
        ODO 143.050 km
      ''';

      final List<OdometerCandidate> candidates =
          OdometerOcrParser.extractCandidates(
            rawClusterText,
            minimumExpectedKm: 142300,
          );

      expect(candidates, isNotEmpty);
      expect(candidates.first.kilometer, 143050);
    });
  });

  group('Yakıt & KM Farkı Analiz Motoru + FleetRepository', () {
    test('İki yakıt alımı arasındaki yapılan KM, litre/tutar farkı ve L/100km tüketimi doğru hesaplar', () async {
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
        pbkdf2Iterations: 1000,
      );
      final HybridFleetRepository fleetRepo = HybridFleetRepository(
        database: db,
        sessionVault: vault,
        config: cfg,
      );

      final AuthRegistrationOutcome auth = await authRepo.register(
        fullName: 'Fatih Test',
        email: 'fatih@filo.com',
        password: 'Guclu#Sifre94',
      );

      final Vehicle vehicle = await fleetRepo.createVehicle(
        ownerId: auth.user.id,
        name: 'Passat 2.0 TDI',
        plate: '34 YKT 100',
        fuelType: FuelType.diesel,
        initialKm: 140000,
        tankCapacityLiters: 66,
      );

      final Driver driver = await fleetRepo.createDriver(
        ownerId: auth.user.id,
        fullName: 'Ahmet Şoför',
        phone: '0555 000 00 00',
      );

      // 1. Alış (Başlangıç referansı: 142.300 km, 45,00 L, 46,00 TL/L -> 2.070,00 TL)
      await fleetRepo.addFuelEntry(
        ownerId: auth.user.id,
        vehicleId: vehicle.id,
        driverId: driver.id,
        odometerKm: 142300,
        liters: 45.0,
        pricePerLiter: 46.0,
        totalCost: 2070.0,
        isFullTank: true,
        recordedAt: DateTime(2026, 12, 1, 9, 0),
      );

      // Hatalı düşük KM (142.200 km) reddedilmeli
      await expectLater(
        fleetRepo.addFuelEntry(
          ownerId: auth.user.id,
          vehicleId: vehicle.id,
          driverId: driver.id,
          odometerKm: 142200,
          liters: 40.0,
          pricePerLiter: 46.0,
          totalCost: 1840.0,
          isFullTank: true,
          recordedAt: DateTime(2026, 12, 10, 9, 0),
        ),
        throwsA(isA<AppException>()),
      );

      // 2. Alış (143.050 km -> +750 km yol! 48,75 L, 47,00 TL/L -> 2.291,25 TL)
      await fleetRepo.addFuelEntry(
        ownerId: auth.user.id,
        vehicleId: vehicle.id,
        driverId: driver.id,
        odometerKm: 143050,
        liters: 48.75,
        pricePerLiter: 47.0,
        totalCost: 2291.25,
        isFullTank: true,
        recordedAt: DateTime(2026, 12, 15, 18, 30),
      );

      final List<FuelEntry> entries = await fleetRepo.listFuelEntries(
        ownerId: auth.user.id,
        vehicleId: vehicle.id,
      );
      expect(entries.length, 2);
      expect(entries.last.driverName, 'Ahmet Şoför');

      final List<AnalyzedFuelEntry> analyzed =
          FuelAnalysisEngine.analyzeEntries(entries);
      expect(analyzed.first.isBaseline, isTrue);

      final AnalyzedFuelEntry second = analyzed.last;
      expect(second.isBaseline, isFalse);
      expect(second.distanceDeltaKm, 750); // 143.050 - 142.300 = 750 km
      expect(
        second.litersDelta,
        closeTo(3.75, 0.001),
      ); // 48,75 - 45,00 = +3,75 L
      expect(second.costDelta, closeTo(221.25, 0.001)); // 2.291,25 - 2.070,00
      expect(
        second.consumptionPer100Km,
        closeTo(6.50, 0.001),
      ); // (48,75 / 750) * 100
      expect(second.costPerKm, closeTo(3.055, 0.001)); // 2.291,25 / 750

      final VehicleFuelSummary summary = FuelAnalysisEngine.summarize(entries);
      expect(summary.totalTrackedDistanceKm, 750);
      expect(summary.latestOdometerKm, 143050);

      await db.close();
    });
  });
}
