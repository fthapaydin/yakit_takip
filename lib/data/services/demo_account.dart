import '../../core/l10n/l10n.dart';
import '../../domain/entities/expense_and_reminder.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/repositories/fleet_repository.dart';

/// Mağaza incelemesi için hazır hesap (magaza/formlar.md). Hesaplar telefonda
/// durduğundan Google'a verilecek hesap ilk girişte cihazda oluşturulur.
/// Bilgiler gizli değildir: yalnızca örnek kayıtları açar.
abstract final class DemoAccount {
  static const String email = 'review@example.com';
  static const String password = 'Kontak#2026';

  static bool matches(String cleanEmail, String enteredPassword) =>
      cleanEmail == email && enteredPassword == password;

  static Future<void> addRecords(FleetRepository fleet, String ownerId) async {
    final DateTime now = DateTime.now();
    DateTime ago(int days) => now.subtract(Duration(days: days, hours: 1));
    double money(double v) => (v * 100).round() / 100;

    final Vehicle car = await fleet.createVehicle(
      ownerId: ownerId,
      name: tr('Aile arabası'),
      plate: '34ABC123',
      fuelType: FuelType.gasoline,
      initialKm: 38000,
      tankCapacityLiters: 45,
      monthlyBudget: 9000,
    );
    final Vehicle van = await fleet.createVehicle(
      ownerId: ownerId,
      name: tr('Kamyonet'),
      plate: '06KN4521',
      fuelType: FuelType.diesel,
      initialKm: 114000,
      tankCapacityLiters: 70,
      monthlyBudget: 20000,
    );
    final Driver driver = await fleet.createDriver(
      ownerId: ownerId,
      fullName: 'Ayşe Demir',
    );
    final List<String> stations = <String>[
      tr('Çevre yolu'),
      tr('Sahil yolu'),
      tr('Merkez'),
    ];

    Future<void> fill(Vehicle v, int i, int days, int km, double l, double p) =>
        fleet.addFuelEntry(
          ownerId: ownerId,
          vehicleId: v.id,
          odometerKm: km,
          liters: l,
          pricePerLiter: p,
          totalCost: money(l * p),
          isFullTank: true,
          recordedAt: ago(days),
          stationName: stations[i % 3],
          driverId: v == van ? driver.id : null,
        );
    for (int i = 0; i < 14; i++) {
      await fill(
        car,
        i,
        (13 - i) * 13 + 1,
        38516 + i * 610 + (i % 3) * 25,
        money(32 + (i * 7 % 5) * 1.3),
        money(49.8 + i * 0.35),
      );
    }
    for (int i = 0; i < 9; i++) {
      await fill(
        van,
        i,
        (8 - i) * 18 + 3,
        114620 + i * 640,
        money(56 + (i * 3 % 4) * 1.6),
        money(51.2 + i * 0.4),
      );
    }

    Future<void> cost(Vehicle v, ExpenseCategory c, double amount, int days) =>
        fleet.addExpense(
          ownerId: ownerId,
          vehicleId: v.id,
          category: c,
          title: c.storedTitle(''),
          amount: amount,
          recordedAt: ago(days),
        );
    await cost(car, ExpenseCategory.washParking, 450, 2);
    await cost(car, ExpenseCategory.maintenance, 6850, 36);
    await cost(car, ExpenseCategory.tire, 14800, 70);
    await cost(car, ExpenseCategory.trafficInsurance, 7900, 110);
    await cost(van, ExpenseCategory.maintenance, 11200, 48);

    Future<void> job(Vehicle v, ReminderType type, int days, {int? km}) =>
        fleet.addReminder(
          ownerId: ownerId,
          vehicleId: v.id,
          type: type,
          title: type.storedTitle(''),
          targetDate: now.add(Duration(days: days)),
          targetKm: km,
          intervalMonths: 12,
          intervalKm: km == null ? null : 10000,
        );
    await job(car, ReminderType.tuvturkInspection, 12);
    await job(car, ReminderType.periodicService, 80, km: 48000);
    await job(car, ReminderType.kasko, 41);
    await job(van, ReminderType.tuvturkInspection, 63);
  }
}
