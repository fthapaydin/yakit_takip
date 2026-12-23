import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/analytics_and_export_service.dart';
import 'package:yakit_takip/domain/services/fuel_analysis_engine.dart';

void main() {
  tearDown(() => L10n.current = AppLanguage.turkish);

  final Vehicle vehicle = Vehicle(
    id: 'v',
    ownerId: 'o',
    name: 'Test',
    plate: '34 ABC 123',
    fuelType: FuelType.diesel,
    initialKm: 140000,
    createdAt: DateTime(2026),
  );
  final DateTime at = DateTime(2026, 11, 3, 8, 15);
  final List<FuelEntry> entries = <FuelEntry>[
    FuelEntry(
      id: 'f',
      vehicleId: 'v',
      ownerId: 'o',
      odometerKm: 142300,
      liters: 1042.5,
      pricePerLiter: 46.9,
      totalCost: 48893.25,
      isFullTank: true,
      stationName: 'Opet, Kadıköy',
      recordedAt: at,
      createdAt: at,
    ),
  ];

  for (final AppLanguage exported in AppLanguage.values) {
    for (final AppLanguage opened in AppLanguage.values) {
      test('${exported.name} CSV, ${opened.name} uygulamada geri alınır', () {
        L10n.current = exported;
        final String csv = AnalyticsAndExportService.buildCsv(
          vehicle: vehicle,
          analyzedEntries: FuelAnalysisEngine.analyzeEntries(entries),
          expenses: const <VehicleExpense>[],
        );
        L10n.current = opened;
        final CsvImportParseResult r =
            AnalyticsAndExportService.parseExternalCsvDetailed(csv);
        expect(r.skippedLines, 0, reason: csv);
        final ImportedFuelRow row = r.rows.single;
        expect(row.recordedAt, at);
        expect(row.odometerKm, 142300);
        expect(row.liters, 1042.5);
        expect(row.pricePerLiter, 46.9);
        expect(row.totalCost, 48893.25);
        expect(row.stationName, 'Opet, Kadıköy');
      });
    }
  }

  test('büyük İ ile başlayan sütun adı tanınır', () {
    final CsvImportParseResult r =
        AnalyticsAndExportService.parseExternalCsvDetailed(
          'Tarih;Km;Litre;Birim fiyat;Tutar;İstasyon\n'
          '05.07.2026;40000;40;44,10;1764;Shell',
        );
    expect(r.rows.single.stationName, 'Shell');
  });
}
