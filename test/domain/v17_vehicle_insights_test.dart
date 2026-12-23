import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/services/vehicle_insights.dart';

FuelEntry fill(DateTime at, double total) =>
    FuelEntry.fromMap(<String, Object?>{
      'id': 'f$at',
      'vehicle_id': 'v',
      'owner_id': 'o',
      'odometer_km': 1000,
      'liters': 10,
      'price_per_liter': total / 10,
      'total_cost': total,
      'is_full_tank': 1,
      'recorded_at': at.toIso8601String(),
      'created_at': at.toIso8601String(),
    });

VehicleExpense spend(DateTime at, double amount, String category) =>
    VehicleExpense.fromMap(<String, Object?>{
      'id': 'e$at$category',
      'vehicle_id': 'v',
      'owner_id': 'o',
      'category': category,
      'title': 'x',
      'amount': amount,
      'recorded_at': at.toIso8601String(),
      'created_at': at.toIso8601String(),
    });

ServiceReminder reminder({
  int? km,
  int? everyKm,
  DateTime? date,
  int? everyMonths,
  bool done = false,
}) => ServiceReminder(
  id: 'r',
  vehicleId: 'v',
  ownerId: 'o',
  type: ReminderType.custom,
  title: 'x',
  isCompleted: done,
  createdAt: DateTime(2026, 1, 1),
  targetKm: km,
  intervalKm: everyKm,
  targetDate: date,
  intervalMonths: everyMonths,
);

void main() {
  final DateTime now = DateTime(2026, 3, 10, 12);

  test('bu ay, geçen ayın aynı gününe kadar olan kısmıyla karşılaştırılır', () {
    final MonthPace p = VehicleInsights.monthPace(
      now: now,
      entries: <FuelEntry>[
        fill(DateTime(2026, 3, 2), 500),
        fill(DateTime(2026, 2, 10), 300),
        fill(DateTime(2026, 2, 11), 900),
        fill(DateTime(2025, 3, 2), 999),
      ],
      expenses: <VehicleExpense>[spend(DateTime(2026, 3, 9), 100, 'tire')],
    )!;
    expect((p.current, p.previous, p.difference), (600.0, 300.0, 300.0));
  });

  test(
    'ocakta geçen ay önceki yılın aralığıdır, iki dönem boşsa sonuç yok',
    () {
      final MonthPace p = VehicleInsights.monthPace(
        now: DateTime(2026, 1, 31),
        entries: <FuelEntry>[fill(DateTime(2025, 12, 31), 80)],
        expenses: const <VehicleExpense>[],
      )!;
      expect((p.current, p.previous), (0.0, 80.0));
      expect(
        VehicleInsights.monthPace(
          now: now,
          entries: <FuelEntry>[fill(DateTime(2025, 6, 1), 80)],
          expenses: const <VehicleExpense>[],
        ),
        isNull,
      );
    },
  );

  test('dağılım büyükten küçüğe ve toplamı 1', () {
    final List<CostShare> s = VehicleInsights.costShares(
      entries: <FuelEntry>[fill(now, 300)],
      expenses: <VehicleExpense>[
        spend(now, 500, 'tire'),
        spend(now.subtract(const Duration(days: 1)), 100, 'tire'),
        spend(now, 100, 'kasko'),
      ],
    );
    expect(s.map((CostShare x) => x.category), <ExpenseCategory?>[
      ExpenseCategory.tire,
      null,
      ExpenseCategory.kasko,
    ]);
    expect(s.first.share, closeTo(0.6, 1e-9));
    expect(
      s.fold<double>(0, (double a, CostShare x) => a + x.share),
      closeTo(1, 1e-9),
    );
    expect(
      VehicleInsights.costShares(
        entries: const <FuelEntry>[],
        expenses: const <VehicleExpense>[],
      ),
      isEmpty,
    );
  });

  test('hatırlatıcı ilerlemesi: km ve tarihten ileride olan', () {
    double? p(ServiceReminder r, [int km = 47000]) =>
        VehicleInsights.reminderProgress(r, currentKm: km, now: now);
    expect(p(reminder(km: 50000, everyKm: 10000)), closeTo(0.7, 1e-9));
    expect(p(reminder(km: 50000, everyKm: 10000), 51000), 1);
    expect(p(reminder(km: 90000, everyKm: 10000)), 0);
    expect(
      p(
        reminder(
          km: 50000,
          everyKm: 10000,
          date: DateTime(2026, 4, 10),
          everyMonths: 12,
        ),
      ),
      greaterThan(0.9),
    );
    expect(
      p(reminder(date: DateTime(2026, 5, 31), everyMonths: 3)),
      closeTo(0.11, 0.02),
    );
    expect(p(reminder(date: DateTime(2026, 3, 11))), closeTo(0.99, 0.01));
    expect(p(reminder(km: 50000)), isNull);
    expect(p(reminder(km: 50000, everyKm: 10000, done: true)), isNull);
  });

  test('dolu depo menzili', () {
    expect(VehicleInsights.fullTankRangeKm(tankLiters: 45, per100Km: 5), 900);
    expect(
      VehicleInsights.fullTankRangeKm(tankLiters: null, per100Km: 5),
      isNull,
    );
    expect(
      VehicleInsights.fullTankRangeKm(tankLiters: 45, per100Km: 0),
      isNull,
    );
  });
}
