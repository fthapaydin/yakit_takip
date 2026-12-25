import 'dart:typed_data';

import '../entities/expense_and_reminder.dart';
import '../entities/fleet_overview.dart';
import '../entities/fuel_entry.dart';
import '../entities/glovebox_profile.dart';
import '../entities/photo_ref.dart';
import '../entities/vehicle.dart';

abstract class FleetRepository {
  Future<List<Vehicle>> listVehicles(String ownerId);

  Future<FleetOverviewSummary> getFleetOverview(String ownerId);

  Future<Vehicle> createVehicle({
    required String ownerId,
    required String name,
    required String plate,
    required FuelType fuelType,
    required int initialKm,
    VehicleKind kind = VehicleKind.car,
    double? tankCapacityLiters,
    double? monthlyBudget,
  });

  /// [kind] verilmezse kayıtlı tür korunur.
  Future<void> updateVehicle({
    required String ownerId,
    required String vehicleId,
    required String name,
    required String plate,
    required FuelType fuelType,
    required int initialKm,
    VehicleKind? kind,
    double? tankCapacityLiters,
    double? monthlyBudget,
  });

  Future<void> deleteVehicle({
    required String ownerId,
    required String vehicleId,
  });

  Future<List<Driver>> listDrivers(String ownerId);

  Future<Driver> createDriver({
    required String ownerId,
    required String fullName,
    String? phone,
    String? note,
  });

  Future<void> deleteDriver({
    required String ownerId,
    required String driverId,
  });

  Future<List<FuelEntry>> listFuelEntries({
    required String ownerId,
    required String vehicleId,
    String? driverId,
  });

  Future<FuelEntry> addFuelEntry({
    required String ownerId,
    required String vehicleId,
    required int odometerKm,
    required double liters,
    required double pricePerLiter,
    required double totalCost,
    required bool isFullTank,
    required DateTime recordedAt,
    bool isReserveLightOn = false,
    bool isUttsVerified = false,
    DrivingCondition drivingCondition = DrivingCondition.mixed,
    DateTime? imageCapturedAt,
    String? fuelSubType,
    String? driverId,
    String? stationName,
    String? notes,
    String? odometerImagePath,
  });

  Future<void> updateFuelEntry({
    required String ownerId,
    required String entryId,
    required String vehicleId,
    required int odometerKm,
    required double liters,
    required double pricePerLiter,
    required double totalCost,
    required bool isFullTank,
    required DateTime recordedAt,
    bool isReserveLightOn = false,
    bool isUttsVerified = false,
    DrivingCondition drivingCondition = DrivingCondition.mixed,
    DateTime? imageCapturedAt,
    String? fuelSubType,
    String? driverId,
    String? stationName,
    String? notes,
    String? odometerImagePath,
  });

  Future<void> deleteFuelEntry({
    required String ownerId,
    required String entryId,
  });

  Future<List<VehicleExpense>> listExpenses({
    required String ownerId,
    required String vehicleId,
  });

  Future<VehicleExpense> addExpense({
    required String ownerId,
    required String vehicleId,
    required ExpenseCategory category,
    required String title,
    required double amount,
    required DateTime recordedAt,
    int? odometerKm,
    String? notes,
    String? receiptImagePath,
  });

  Future<void> updateExpense({
    required String ownerId,
    required String expenseId,
    required ExpenseCategory category,
    required String title,
    required double amount,
    required DateTime recordedAt,
    int? odometerKm,
    String? notes,
  });

  Future<void> deleteExpense({
    required String ownerId,
    required String expenseId,
  });

  Future<List<ServiceReminder>> listReminders({
    required String ownerId,
    required String vehicleId,
  });

  Future<ServiceReminder> addReminder({
    required String ownerId,
    required String vehicleId,
    required ReminderType type,
    required String title,
    int? targetKm,
    DateTime? targetDate,
    int? intervalKm,
    int? intervalMonths,
    String? notes,
  });

  Future<void> completeOrAdvanceReminder({
    required String ownerId,
    required ServiceReminder reminder,
    required int currentOdometerKm,
  });

  Future<void> deleteReminder({
    required String ownerId,
    required String reminderId,
  });

  /// Kayıttaki fotoğraf ([PhotoRef]); bulunamazsa null.
  Future<Uint8List?> loadPhoto(String ref);

  Future<VehicleGloveboxProfile?> getGloveboxProfile({
    required String ownerId,
    required String vehicleId,
  });

  Future<void> saveGloveboxProfile(VehicleGloveboxProfile profile);
}
