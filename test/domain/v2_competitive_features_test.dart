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
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/analytics_and_export_service.dart';
import 'package:yakit_takip/domain/services/fuel_analysis_engine.dart';
import 'package:yakit_takip/domain/services/odometer_ocr_parser.dart';

void main() {
  sqfliteFfiInit();

  test(
    'Yakıt fişi OCR okuma: Litre, Birim Fiyat ve Toplam Tutarı doğru yakalar',
    () {
      const String receiptText = '''
      OPET PETROLCÜLÜK A.Ş.
      MOTORİN ULTRA FORCE
      MİKTAR: 42,50 LT
      BİRİM FİYAT: 46,90 TL/L
      TOPLAM *1.993,25
    ''';

      final ReceiptFuelSuggestion rec =
          OdometerOcrParser.extractReceiptSuggestion(receiptText);
      expect(rec.liters, closeTo(42.50, 0.01));
      expect(rec.unitPrice, closeTo(46.90, 0.01));
      expect(rec.totalCost, closeTo(1993.25, 0.01));
    },
  );

  test('Çift Yakıt (LPG+Benzin), Kayıt Düzenleme, TÜVTÜRK/Bakım Hatırlatıcı, TCO Maliyet ve CSV Dışa/İçe Aktarım', () async {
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
      pbkdf2Iterations: 800,
    );
    final HybridFleetRepository fleetRepo = HybridFleetRepository(
      database: db,
      sessionVault: vault,
      config: cfg,
    );

    final AuthRegistrationOutcome auth = await authRepo.register(
      fullName: 'Fatih Test',
      email: 'v2@yakit.com',
      password: 'Guclu#Sifre94',
    );

    // 1. Çift yakıtlı araç oluştur
    final Vehicle vehicle = await fleetRepo.createVehicle(
      ownerId: auth.user.id,
      name: 'Fiat Egea 1.4 Fire',
      plate: '34 EGA 034',
      fuelType: FuelType.lpgGasoline,
      initialKm: 80000,
      tankCapacityLiters: 45,
    );
    expect(vehicle.fuelType.isDualFuel, isTrue);

    // 2. İlk LPG kaydı ve düzenleme (Edit) testi
    final FuelEntry first = await fleetRepo.addFuelEntry(
      ownerId: auth.user.id,
      vehicleId: vehicle.id,
      odometerKm: 81000,
      liters: 34.0,
      pricePerLiter: 25.0,
      totalCost: 850.0,
      isFullTank: true,
      fuelSubType: 'lpg',
      stationName: 'Opet',
      recordedAt: DateTime(2026, 11, 1, 10),
    );

    await fleetRepo.updateFuelEntry(
      ownerId: auth.user.id,
      entryId: first.id,
      vehicleId: vehicle.id,
      odometerKm: 81050,
      liters: 35.0,
      pricePerLiter: 25.0,
      totalCost: 875.0,
      isFullTank: true,
      fuelSubType: 'lpg',
      stationName: 'Opet',
      recordedAt: DateTime(2026, 11, 1, 10),
    );

    // 3. İkinci kayıt (+450 km yol)
    await fleetRepo.addFuelEntry(
      ownerId: auth.user.id,
      vehicleId: vehicle.id,
      odometerKm: 81500,
      liters: 36.0,
      pricePerLiter: 26.0,
      totalCost: 936.0,
      isFullTank: true,
      fuelSubType: 'lpg',
      stationName: 'Shell',
      recordedAt: DateTime(2026, 11, 15, 10),
    );

    // 4. MTV ve Bakım masrafı ekle -> Gerçek TCO (Yakıt + Masraf TL/km) doğrula
    await fleetRepo.addExpense(
      ownerId: auth.user.id,
      vehicleId: vehicle.id,
      category: ExpenseCategory.mtv,
      title: 'MTV Taksiti',
      amount: 1800.0,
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

    final VehicleFuelSummary summary = FuelAnalysisEngine.summarize(
      entries,
      expenses: expenses,
    );
    expect(summary.totalTrackedDistanceKm, 450); // 81.500 - 81.050
    expect(summary.totalExpensesCost, 1800.0);
    // TCO = (936 + 1800) / 450 = 6.08 TL/km
    expect(summary.totalOwnershipCostPerKm, closeTo(6.08, 0.01));

    // 5. Periyodik bakım hatırlatıcısı kalan KM ve tamamlama sonrası otomatik +10.000 km ilerleme
    final ServiceReminder rem = await fleetRepo.addReminder(
      ownerId: auth.user.id,
      vehicleId: vehicle.id,
      type: ReminderType.periodicService,
      title: '90.000 Bakımı',
      targetKm: 82500,
      intervalKm: 10000,
    );
    final ReminderStatus st = rem.evaluate(currentOdometerKm: 81500);
    expect(st.remainingKm, 1000);
    expect(st.isDueSoon, isTrue);

    await fleetRepo.completeOrAdvanceReminder(
      ownerId: auth.user.id,
      reminder: rem,
      currentOdometerKm: 81500,
    );
    final List<ServiceReminder> updatedReminders = await fleetRepo
        .listReminders(ownerId: auth.user.id, vehicleId: vehicle.id);
    expect(updatedReminders.first.targetKm, 91500);

    // 6. Türkçe Excel CSV dışa aktarma ve dış CSV ayrıştırma
    final List<AnalyzedFuelEntry> analyzed = FuelAnalysisEngine.analyzeEntries(
      entries,
    );
    final String csv = AnalyticsAndExportService.buildTurkishCsv(
      vehicle: vehicle,
      analyzedEntries: analyzed,
      expenses: expenses,
    );
    expect(csv, contains('34 EGA 034'));
    expect(csv, contains('1.800,00'));

    final List<ImportedFuelRow> imported =
        AnalyticsAndExportService.parseExternalCsv(
          '2026-12-01;82100;38,50;26,50;1020,25;Opet',
        );
    expect(imported.length, 1);
    expect(imported.first.odometerKm, 82100);
    expect(imported.first.liters, closeTo(38.50, 0.01));

    await db.close();
  });
}
