import '../entities/fuel_entry.dart';
import '../entities/vehicle.dart';

abstract class FleetRepository {
  Future<List<Vehicle>> listVehicles(String ownerId);

  Future<Vehicle> createVehicle({
    required String ownerId,
    required String name,
    required String plate,
    required FuelType fuelType,
    required int initialKm,
    double? tankCapacityLiters,
  });

  Future<void> updateVehicle({
    required String ownerId,
    required String vehicleId,
    required String name,
    required String plate,
    required FuelType fuelType,
    required int initialKm,
    double? tankCapacityLiters,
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
    String? driverId,
    String? stationName,
    String? notes,
    String? odometerImagePath,
  });

  Future<void> deleteFuelEntry({
    required String ownerId,
    required String entryId,
  });
}
