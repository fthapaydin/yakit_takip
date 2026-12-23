import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/core/validators/app_validators.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/analytics_and_export_service.dart';
import 'package:yakit_takip/domain/services/filled_stops.dart';
import 'package:yakit_takip/domain/services/fleet_report_builder.dart';
import 'package:yakit_takip/domain/services/fuel_analysis_engine.dart';
import 'package:yakit_takip/domain/services/verified_vehicle_passport_service.dart';
import 'package:yakit_takip/domain/services/year_summary.dart';

FuelEntry fill(int km, String? fuel, DateTime at) => FuelEntry(
  id: '$km-$fuel-${at.minute}',
  vehicleId: 'v',
  ownerId: 'o',
  odometerKm: km,
  liters: 30,
  pricePerLiter: 25,
  totalCost: 750,
  isFullTank: true,
  fuelSubType: fuel,
  recordedAt: at,
  createdAt: at,
);

void main() {
  setUp(() => L10n.current = AppLanguage.turkish);
  tearDown(() => L10n.current = AppLanguage.turkish);

  final Vehicle egea = Vehicle(
    id: 'v',
    ownerId: 'o',
    name: 'Egea',
    plate: '34 ABC 123',
    fuelType: FuelType.lpgGasoline,
    initialKm: 0,
    createdAt: DateTime(2026),
  );
  final List<FuelEntry> dual = <FuelEntry>[
    fill(1000, 'lpg', DateTime(2026, 10, 1, 9)),
    fill(1000, 'gasoline', DateTime(2026, 10, 1, 9, 5)),
    fill(1500, 'lpg', DateTime(2026, 10, 9, 9)),
    fill(1500, 'gasoline', DateTime(2026, 10, 9, 9, 5)),
  ];

  test('aynı kilometrede yalnızca başka yakıt kabul edilir', () {
    String? form(int km, String? fuel, {int? prev, int? next}) =>
        AppValidators.validateOdometerInput(
          '$km',
          previousKm: prev,
          nextKm: next,
          sameStop: FilledStops(<FuelEntry>[dual.first]).at(km, fuel),
        );
    List<String> save(int km, String? fuel, {int? prev, int? next}) =>
        AppValidators.validateFuelEntry(
          odometerKm: km,
          liters: 30,
          pricePerLiter: 25,
          totalCost: 750,
          previousKm: prev,
          nextKm: next,
          sameStop: FilledStops(<FuelEntry>[dual.first]).at(km, fuel),
        ).hardErrors;

    for (final bool before in <bool>[true, false]) {
      final int? p = before ? 1000 : null;
      final int? n = before ? null : 1000;
      expect(form(1000, 'gasoline', prev: p, next: n), isNull);
      expect(save(1000, 'gasoline', prev: p, next: n), isEmpty);
      const String taken = 'Bu kilometrede bu yakıtla dolum zaten var.';
      expect(form(1000, 'lpg', prev: p, next: n), taken);
      expect(save(1000, 'lpg', prev: p, next: n).first, taken);
      // Tek yakıtlı araçta eski kural sürer
      expect(form(1000, null, prev: p, next: n), contains('eşit olamaz'));
      expect(save(1000, null, prev: p, next: n), hasLength(1));
      final int wrong = before ? 999 : 1001;
      expect(form(wrong, 'gasoline', prev: p, next: n), isNotNull);
      expect(save(wrong, 'gasoline', prev: p, next: n), hasLength(1));
    }
  });

  test('aynı yol raporda, sürücüde ve yılda bir kez sayılır', () {
    final List<AnalyzedFuelEntry> a = FuelAnalysisEngine.analyzeEntries(
      dual.reversed.toList(),
    );
    expect(a.map((AnalyzedFuelEntry x) => x.distanceDeltaKm), <int?>[
      null,
      0,
      500,
      0,
    ]);
    expect(
      FleetReportBuilder.build(
        vehicles: <VehicleReportInput>[
          VehicleReportInput(vehicle: egea, entries: dual),
        ],
        period: ReportPeriod(from: DateTime(2026), to: DateTime(2027)),
        ownerName: '',
      ).totalDistanceKm,
      500,
    );
    expect(
      AnalyticsAndExportService.buildDriverRankings(a).single.totalDistanceKm,
      500,
    );
    expect(
      YearSummary.build(
        vehicle: egea,
        entries: dual,
        expenses: const <VehicleExpense>[],
        year: 2026,
      )!.distanceKm,
      500,
    );
  });

  test('km karnesi iki yakıtı tutarsızlık saymaz, aynı yakıtı sayar', () {
    bool ok(List<FuelEntry> rows) =>
        VerifiedVehiclePassportService.computeMetrics(
          vehicle: egea,
          analyzedEntries: FuelAnalysisEngine.analyzeEntries(rows),
          expenses: const <VehicleExpense>[],
        ).isChronologyIntact;
    expect(ok(dual), isTrue);
    expect(
      ok(<FuelEntry>[...dual, fill(1500, 'lpg', DateTime(2026, 10, 9, 10))]),
      isFalse,
    );
  });

  for (final AppLanguage language in AppLanguage.values) {
    test('${language.name} tablo yakıt türünü geri getirir', () {
      L10n.current = language;
      final String csv = AnalyticsAndExportService.buildCsv(
        vehicle: egea,
        analyzedEntries: FuelAnalysisEngine.analyzeEntries(<FuelEntry>[
          ...dual,
          fill(1900, null, DateTime(2026, 10, 20)),
        ]),
        expenses: const <VehicleExpense>[],
      );
      expect(
        AnalyticsAndExportService.parseExternalCsv(csv)
            .map((ImportedFuelRow r) => (r.odometerKm, r.fuelSubType)),
        <(int, String?)>[
          (1000, 'lpg'),
          (1000, 'gasoline'),
          (1500, 'lpg'),
          (1500, 'gasoline'),
          (1900, null),
        ],
      );
    });
  }

  test('saatsiz tabloda aynı günün dolumları kilometreyle sıralanır', () {
    expect(
      AnalyticsAndExportService.parseExternalCsv(
        'Tarih;Km;Litre;Birim fiyat;Tutar\n'
        '05.07.2026;40300;40;44,10;1764\n'
        '05.07.2026;40000;40;44,10;1764',
      ).map((ImportedFuelRow r) => r.odometerKm),
      <int>[40000, 40300],
    );
  });
}
