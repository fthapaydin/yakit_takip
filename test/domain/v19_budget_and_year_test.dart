import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/core/validators/record_rules.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/vehicle_insights.dart';
import 'package:yakit_takip/domain/services/year_summary.dart';

FuelEntry fill(DateTime at, int km, double liters, double total, [String? s]) =>
    FuelEntry.fromMap(<String, Object?>{
      'id': 'f$at',
      'vehicle_id': 'v',
      'owner_id': 'o',
      'odometer_km': km,
      'liters': liters,
      'price_per_liter': total / liters,
      'total_cost': total,
      'is_full_tank': 1,
      'station_name': s,
      'recorded_at': at.toIso8601String(),
      'created_at': at.toIso8601String(),
    });

VehicleExpense spend(DateTime at, double amount) =>
    VehicleExpense.fromMap(<String, Object?>{
      'id': 'e$at',
      'vehicle_id': 'v',
      'owner_id': 'o',
      'category': 'repair',
      'title': 'x',
      'amount': amount,
      'recorded_at': at.toIso8601String(),
      'created_at': at.toIso8601String(),
    });

Vehicle car({FuelType fuel = FuelType.diesel, double? budget}) => Vehicle(
  id: 'v',
  ownerId: 'o',
  name: 'Clio',
  plate: '34 ABC 123',
  fuelType: fuel,
  initialKm: 0,
  createdAt: DateTime(2025),
  monthlyBudget: budget,
);

void main() {
  setUp(() => L10n.current = AppLanguage.turkish);

  test('bütçe yalnızca bu ayı sayar, basamak atlayınca uyarır', () {
    final DateTime now = DateTime(2026, 3, 10, 12);
    BudgetStatus status(double spent) => VehicleInsights.budgetStatus(
      budget: 5000,
      now: now,
      entries: <FuelEntry>[
        fill(DateTime(2026, 2, 28), 1, 1, 9999),
        if (spent > 0) fill(DateTime(2026, 3, 2), 2, 1, spent),
      ],
      expenses: const <VehicleExpense>[],
    )!;
    expect(status(0).spent, 0);
    expect(status(3999).level, BudgetLevel.calm);
    expect(status(4000).level, BudgetLevel.near);
    expect(status(5000).level, BudgetLevel.near);
    expect(status(5000.01).level, BudgetLevel.over);
    expect(status(3800).headline, '1.200,00 ₺ kaldı');
    expect(status(5300).headline, '300,00 ₺ aşıldı');
    expect(
      status(4100).warningAfter(BudgetLevel.calm),
      'Aylık bütçenin %82 kadarı harcandı, 900,00 ₺ kaldı.',
    );
    expect(
      status(5300).warningAfter(BudgetLevel.near),
      'Aylık bütçe aşıldı: 300,00 ₺ fazla.',
    );
    // Aynı basamakta veya kayıt silinince yeniden uyarmaz
    expect(status(4900).warningAfter(BudgetLevel.near), isNull);
    expect(status(100).warningAfter(BudgetLevel.over), isNull);
    expect(
      VehicleInsights.budgetStatus(
        budget: null,
        entries: const <FuelEntry>[],
        expenses: const <VehicleExpense>[],
      ),
      isNull,
    );
  });

  test('bütçe araçla birlikte saklanır, gönderilmeyen alan eklenmez', () {
    expect(Vehicle.fromMap(car(budget: 5000).toJson()).monthlyBudget, 5000);
    expect(
      RecordRules.check('vehicle', <String, Object?>{
        'name': 'Clio',
        'plate': '34 ABC 123',
        'fuelType': 'diesel',
        'initialKm': 0,
      }).containsKey('monthlyBudget'),
      isFalse,
    );
  });

  final List<FuelEntry> entries = <FuelEntry>[
    fill(DateTime(2025, 12, 20), 10000, 40, 2000, 'Opet'),
    fill(DateTime(2026, 1, 5), 10500, 30, 1500, 'Shell Merkez'),
    fill(DateTime(2026, 4, 5), 11000, 25, 1300, 'shell merkez '),
    fill(DateTime(2026, 4, 25), 11600, 35, 1900, 'BP'),
  ];
  final List<VehicleExpense> expenses = <VehicleExpense>[
    spend(DateTime(2026, 1, 9), 4000),
    spend(DateTime(2024, 6), 700),
  ];

  test('yıl özeti önceki yılın son sayacından başlar', () {
    expect(YearSummary.years(entries: entries, expenses: expenses), <int>[
      2026,
      2025,
      2024,
    ]);
    final YearSummary y = YearSummary.build(
      vehicle: car(),
      entries: entries,
      expenses: expenses,
      year: 2026,
    )!;
    expect(y.distanceKm, 1600);
    expect(y.fills, 3);
    expect(y.totalCost, 8700);
    expect(y.topMonth, 1);
    expect(y.topMonthCost, 5500);
    expect(y.consumption, closeTo(90 / 1600 * 100, 0.001));
    expect(y.topStation, 'shell merkez');
    expect(y.topStationFills, 2);
    final String text = y.lines.join('\n');
    expect(text, contains('(En pahalı ay, Ocak, 5.500,00 ₺)'));
    expect(text, isNot(contains('34')));
  });

  test('ilk yıl, yalnızca giderli yıl, boş yıl ve çift yakıt', () {
    YearSummary? of(int year, [FuelType fuel = FuelType.diesel]) =>
        YearSummary.build(
          vehicle: car(fuel: fuel),
          entries: entries,
          expenses: expenses,
          year: year,
        );
    expect(of(2025)!.distanceKm, 0);
    expect(of(2025)!.costPerKm, isNull);
    expect(of(2024)!.fills, 0);
    expect(of(2024)!.lines.length, 2);
    expect(of(2023), isNull);
    expect(of(2026, FuelType.lpgGasoline)!.consumption, isNull);
    L10n.current = AppLanguage.english;
    expect(of(2026)!.lines.join(), contains('January, ₺5,500.00'));
  });
}
