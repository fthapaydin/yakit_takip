import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/fleet_overview.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/analytics_and_export_service.dart';
import 'package:yakit_takip/domain/services/fleet_report_builder.dart';
import 'package:yakit_takip/domain/services/fuel_analysis_engine.dart';
import 'package:yakit_takip/domain/services/trip_calculator.dart';
import 'package:yakit_takip/domain/services/year_summary.dart';

/// Beklenen sayılar `specs/cases/calculation_cases.json` içinde, elle
/// hesaplanmış hâlleriyle durur. Web aynı dosyayı derlenmiş kuralla sınar.
Vehicle car([FuelType fuel = FuelType.diesel]) => Vehicle(
  id: 'v',
  ownerId: 'o',
  name: 'Clio',
  plate: '34 ABC 123',
  fuelType: fuel,
  initialKm: 0,
  createdAt: DateTime(2025),
);

FuelEntry entry(Map<String, Object?> f, int i) =>
    FuelEntry.fromMap(<String, Object?>{
      'id': 'f$i',
      'vehicle_id': 'v',
      'owner_id': 'o',
      'odometer_km': f['km'],
      'liters': f['l'],
      'price_per_liter': (f['tl']! as num) / (f['l']! as num),
      'total_cost': f['tl'],
      'is_full_tank': f['partial'] == true ? 0 : 1,
      'is_reserve_light': f['light'] == true ? 1 : 0,
      'driving_condition': f['road'] ?? 'mixed',
      'fuel_sub_type': f['fuel'],
      'station_name': f['station'],
      'driver_name': f['driver'],
      'recorded_at': '${f['day']}T09:00:00',
      'created_at': '${f['day']}T09:00:00',
    });

VehicleExpense expense(Map<String, Object?> e, int i) =>
    VehicleExpense.fromMap(<String, Object?>{
      'id': 'e$i',
      'vehicle_id': 'v',
      'owner_id': 'o',
      'category': 'repair',
      'title': 'x',
      'amount': e['tl'],
      'recorded_at': '${e['day']}T00:00:00',
      'created_at': '${e['day']}T00:00:00',
    });

List<T> build<T>(Object? raw, T Function(Map<String, Object?>, int) f) {
  final List<Object?> rows = (raw as List<Object?>?) ?? const <Object?>[];
  return <T>[
    for (int i = 0; i < rows.length; i++)
      f(rows[i]! as Map<String, Object?>, i),
  ];
}

Matcher near(Object? v) =>
    v == null ? isNull : closeTo((v as num).toDouble(), 0.005);

void main() {
  setUp(() => L10n.current = AppLanguage.turkish);

  final List<Object?> cases = jsonDecode(
    File('specs/cases/calculation_cases.json').readAsStringSync(),
  ) as List<Object?>;

  group('elle hesaplanmış örnekler', () {
    for (final Object? raw in cases) {
      final Map<String, Object?> c = raw! as Map<String, Object?>;
      test(c['name']! as String, () {
        final List<FuelEntry> fills = build(c['fills'], entry);
        final List<VehicleExpense> spent = build(c['expenses'], expense);
        final Map<String, Object?> want = c['expect']! as Map<String, Object?>;
        // Kayıtların sırası sonucu değiştirmemeli
        for (final List<FuelEntry> rows in <List<FuelEntry>>[
          fills,
          fills.reversed.toList(),
        ]) {
          final VehicleFuelSummary s = FuelAnalysisEngine.summarize(
            rows,
            expenses: spent,
          );
          expect(<Object?>[
            for (final AnalyzedFuelEntry a in FuelAnalysisEngine.analyzeEntries(
              rows,
            ))
              a.consumptionPer100Km,
          ], (want['rows']! as List<Object?>).map(near).toList());
          expect(s.averageConsumptionPer100Km, near(want['average']));
          expect(s.isAverageEstimated, want['estimated'] ?? false);
          expect(s.totalTrackedDistanceKm, want['km']);
          expect(s.averageCostPerKm, near(want['fuelPerKm']));
          expect(s.totalOwnershipCostPerKm, near(want['totalPerKm']));
          expect(s.cityConsumptionPer100Km, near(want['city']));
        }
      });
    }
  });

  final List<FuelEntry> dual = <FuelEntry>[
    entry(<String, Object?>{
      'km': 1000,
      'l': 40,
      'tl': 1000,
      'fuel': 'lpg',
      'day': '2026-01-01',
      'station': 'Opet',
      'driver': 'Ali',
    }, 0),
    entry(<String, Object?>{
      'km': 1100,
      'l': 20,
      'tl': 1000,
      'fuel': 'gasoline',
      'day': '2026-01-02',
      'station': 'Opet',
      'driver': 'Ali',
    }, 1),
    entry(<String, Object?>{
      'km': 1500,
      'l': 40,
      'tl': 1000,
      'fuel': 'lpg',
      'day': '2026-01-05',
      'station': 'OPET ',
      'driver': 'Ali',
    }, 2),
    entry(<String, Object?>{
      'km': 2100,
      'l': 10,
      'tl': 500,
      'fuel': 'gasoline',
      'day': '2026-01-20',
      'station': 'Opet',
      'driver': 'Ali',
    }, 3),
  ];

  test('çift yakıtta aynı yol iki kez sayılmaz: rapor, sürücü, yıl', () {
    final FleetReportData r = FleetReportBuilder.build(
      vehicles: <VehicleReportInput>[
        VehicleReportInput(vehicle: car(FuelType.lpgGasoline), entries: dual),
      ],
      period: ReportPeriod(from: DateTime(2026), to: DateTime(2027)),
      ownerName: '',
    );
    expect(r.totalDistanceKm, 1100);
    expect(r.rows.single.consumptionPer100Km, isNull);
    final List<AnalyzedFuelEntry> a = FuelAnalysisEngine.analyzeEntries(dual);
    expect(
      AnalyticsAndExportService.buildDriverRankings(a).single.totalDistanceKm,
      1100,
    );
    expect(
      YearSummary.build(
        vehicle: car(FuelType.lpgGasoline),
        entries: dual,
        expenses: const <VehicleExpense>[],
        year: 2026,
      )!.distanceKm,
      1100,
    );
    final List<StationPerformanceSummary> st =
        AnalyticsAndExportService.buildStationRankings(a);
    expect(st.length, 2);
    expect(
      st.map((StationPerformanceSummary x) => x.averageUnitPrice).toSet(),
      <double>{25, 50},
    );
  });

  test('istasyon ortalaması yola göre ağırlıklıdır', () {
    // 100 km'de 10 L ile 900 km'de 45 L: (10+45)/1000 = 5,5; düz ortalama 7,5
    final List<AnalyzedFuelEntry> a = FuelAnalysisEngine.analyzeEntries(
      <FuelEntry>[
        entry(<String, Object?>{
          'km': 0,
          'l': 40,
          'tl': 2000,
          'day': '2026-01-01',
        }, 0),
        entry(<String, Object?>{
          'km': 100,
          'l': 10,
          'tl': 500,
          'day': '2026-01-02',
          'station': 'Shell',
        }, 1),
        entry(<String, Object?>{
          'km': 1000,
          'l': 45,
          'tl': 2250,
          'day': '2026-01-20',
          'station': 'SHELL',
        }, 2),
      ],
    );
    final StationPerformanceSummary s =
        AnalyticsAndExportService.buildStationRankings(a).single;
    expect(s.averageConsumptionPer100Km, closeTo(5.5, 1e-9));
    expect(s.stationName, 'SHELL');
  });

  test('aradan uzun süre geçtiyse eski yılların yolu yeni yıla yazılmaz', () {
    FuelEntry f(int i, String day, int km) =>
        entry(<String, Object?>{'km': km, 'l': 30, 'tl': 1500, 'day': day}, i);
    int km(List<FuelEntry> e) => YearSummary.build(
      vehicle: car(),
      entries: e,
      expenses: const <VehicleExpense>[],
      year: 2026,
    )!.distanceKm;
    final List<FuelEntry> year = <FuelEntry>[
      f(1, '2026-01-10', 90000),
      f(2, '2026-12-31', 100000),
      f(3, '2027-01-02', 100300),
    ];
    expect(km(<FuelEntry>[f(0, '2025-12-25', 89500), ...year]), 10500);
    expect(km(<FuelEntry>[f(0, '2023-05-01', 40000), ...year]), 10000);
  });

  test('hesaplayıcı formülleri', () {
    const TripCalculator c = TripCalculator(
      consumption: 6,
      price: 50,
      tank: 50,
      tankPercent: 25,
      distanceKm: 450,
      passengers: 4,
      budget: 1500,
      hike: 2,
      startKm: 1000,
      endKm: 1400,
      revenue: 3000,
      extra: 200,
    );
    // 450 × 6 / 100 = 27 L; × 50 = 1.350; / 4 = 337,50
    expect(c.result(TripMode.trip), (
      '1.350,00 ₺',
      '27,00 L, kişi başı 337,50 ₺',
    ));
    // 1.500 / 50 = 30 L; / 6 × 100 = 500 km
    expect(c.result(TripMode.range), ('500 km', '30,00 L'));
    // 50 L'nin %75'i = 37,5 L
    expect(c.result(TripMode.fill), ('1.875,00 ₺', '37,50 L'));
    expect(c.result(TripMode.hike)!.$1, '75,00 ₺');
    // 3.000 − 400 × 6 / 100 × 50 − 200 = 1.600
    expect(c.result(TripMode.job), ('1.600,00 ₺', '400 km, yakıt 1.200,00 ₺'));
    for (final TripMode m in TripMode.values) {
      expect(const TripCalculator().result(m), isNull);
    }
  });

  test('rastgele 300 araçta sağlamalar tutar', () {
    final Random r = Random(20261223);
    for (int n = 0; n < 300; n++) {
      final double rate = 4 + r.nextDouble() * 8;
      int km = r.nextInt(200000);
      double missing = 0;
      final List<FuelEntry> fills = <FuelEntry>[];
      DateTime day = DateTime(2025, 1, 1, 9);
      final int count = 2 + r.nextInt(25);
      for (int i = 0; i < count; i++) {
        final int d = i == 0 ? 0 : 50 + r.nextInt(500);
        km += d;
        missing += d * rate / 100;
        day = day.add(Duration(hours: 20 + r.nextInt(300)));
        // İlk ve son dolum tam; aradakiler eksik kalanın bir kısmı olabilir
        final bool full = i == 0 || i == count - 1 || r.nextBool();
        final double liters = i == 0
            ? 30
            : full
            ? missing
            : missing * (0.2 + r.nextDouble() * 0.6);
        if (i > 0) missing -= liters;
        fills.add(
          entry(<String, Object?>{
            'km': km,
            'l': liters,
            'tl': liters * 50,
            'partial': !full,
            'day': day.toIso8601String().substring(0, 10),
          }, i),
        );
      }
      final List<VehicleExpense> spent = <VehicleExpense>[
        for (int i = 0; i < 3; i++)
          expense(<String, Object?>{
            'tl': 100.0 * i + 1,
            'day': '2025-0${i + 1}-10',
          }, i),
      ];
      final VehicleFuelSummary s = FuelAnalysisEngine.summarize(
        fills,
        expenses: spent,
      );
      // Sabit hızla yakan araçta ortalama gerçek değere eşit çıkmalı
      expect(s.averageConsumptionPer100Km, closeTo(rate, 1e-6));
      expect(s.averageCostPerKm, closeTo(rate / 100 * 50, 1e-6));
      final double fuel = fills.fold(
        0,
        (double a, FuelEntry e) => a + e.totalCost,
      );
      expect(s.totalCost, closeTo(fuel, 1e-6));

      final List<AnalyzedFuelEntry> a = FuelAnalysisEngine.analyzeEntries(
        fills,
      );
      expect(
        a.fold<int>(
          0,
          (int x, AnalyzedFuelEntry e) => x + (e.distanceDeltaKm ?? 0),
        ),
        s.totalTrackedDistanceKm,
      );

      final FleetReportData all = FleetReportBuilder.build(
        vehicles: <VehicleReportInput>[
          VehicleReportInput(vehicle: car(), entries: fills, expenses: spent),
        ],
        period: ReportPeriod(from: DateTime(2020), to: DateTime(2040)),
        ownerName: '',
      );
      expect(all.totalDistanceKm, s.totalTrackedDistanceKm);
      expect(all.grandTotal, closeTo(s.grandTotalCost, 1e-6));
      expect(all.rows.single.consumptionPer100Km, closeTo(rate, 1e-6));

      final VehicleFleetMetric m = VehicleFleetMetric.from(
        car(),
        entries: fills,
        expenses: spent,
        reminders: const <ServiceReminder>[],
      );
      expect(m.averageConsumptionPer100Km, s.averageConsumptionPer100Km);
      expect(m.totalDistanceKm, s.totalTrackedDistanceKm);

      // Yılların toplamı genel toplamı verir
      double money = 0;
      int road = 0;
      for (final int y in YearSummary.years(entries: fills, expenses: spent)) {
        final YearSummary v = YearSummary.build(
          vehicle: car(),
          entries: fills,
          expenses: spent,
          year: y,
        )!;
        money += v.totalCost;
        road += v.distanceKm;
        expect(v.topMonthCost, lessThanOrEqualTo(v.totalCost + 1e-6));
      }
      expect(money, closeTo(s.grandTotalCost, 1e-6));
      expect(road, s.totalTrackedDistanceKm);
    }
  });
}
