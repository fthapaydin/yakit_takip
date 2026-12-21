class FuelEntry {
  const FuelEntry({
    required this.id,
    required this.vehicleId,
    required this.ownerId,
    required this.odometerKm,
    required this.liters,
    required this.pricePerLiter,
    required this.totalCost,
    required this.isFullTank,
    required this.recordedAt,
    required this.createdAt,
    this.fuelSubType,
    this.driverId,
    this.driverName,
    this.stationName,
    this.notes,
    this.odometerImagePath,
  });

  final String id;
  final String vehicleId;
  final String ownerId;
  final String? driverId;
  final String? driverName;
  final int odometerKm;
  final double liters;
  final double pricePerLiter;
  final double totalCost;
  final bool isFullTank;

  /// Çift yakıtlı (LPG + Benzin) araçlarda o an alınan yakıt ('lpg' veya 'gasoline')
  final String? fuelSubType;
  final String? stationName;
  final String? notes;
  final String? odometerImagePath;
  final DateTime recordedAt;
  final DateTime createdAt;

  String? get fuelSubTypeLabel => switch (fuelSubType) {
        'lpg' => 'LPG',
        'gasoline' => 'Benzin',
        'electric' => 'Elektrik',
        _ => null,
      };

  factory FuelEntry.fromMap(Map<String, Object?> map) {
    final Object? fullRaw = map['is_full_tank'] ?? map['isFullTank'];
    final bool fullTank = switch (fullRaw) {
      final bool b => b,
      final num n => n != 0,
      _ => true,
    };
    return FuelEntry(
      id: map['id']! as String,
      vehicleId: (map['vehicle_id'] ?? map['vehicleId'])! as String,
      ownerId: (map['owner_id'] ?? map['ownerId'])! as String,
      driverId: (map['driver_id'] ?? map['driverId']) as String?,
      driverName: (map['driver_name'] ?? map['driverName']) as String?,
      odometerKm: ((map['odometer_km'] ?? map['odometerKm'])! as num).toInt(),
      liters: ((map['liters'])! as num).toDouble(),
      pricePerLiter:
          ((map['price_per_liter'] ?? map['pricePerLiter'])! as num).toDouble(),
      totalCost: ((map['total_cost'] ?? map['totalCost'])! as num).toDouble(),
      isFullTank: fullTank,
      fuelSubType: (map['fuel_sub_type'] ?? map['fuelSubType']) as String?,
      stationName: (map['station_name'] ?? map['stationName']) as String?,
      notes: map['notes'] as String?,
      odometerImagePath:
          (map['odometer_image_path'] ?? map['odometerImagePath']) as String?,
      recordedAt: DateTime.parse(
        (map['recorded_at'] ?? map['recordedAt'])! as String,
      ),
      createdAt: DateTime.parse(
        (map['created_at'] ?? map['createdAt'])! as String,
      ),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'vehicleId': vehicleId,
        'ownerId': ownerId,
        'driverId': driverId,
        'driverName': driverName,
        'odometerKm': odometerKm,
        'liters': liters,
        'pricePerLiter': pricePerLiter,
        'totalCost': totalCost,
        'isFullTank': isFullTank,
        'fuelSubType': fuelSubType,
        'stationName': stationName,
        'notes': notes,
        'odometerImagePath': odometerImagePath,
        'recordedAt': recordedAt.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
      };
}

/// İki yakıt alımı arasındaki tüm fark ve verimlilik hesaplamalarını taşıyan model.
class AnalyzedFuelEntry {
  const AnalyzedFuelEntry({
    required this.entry,
    required this.isBaseline,
    this.previousOdometerKm,
    this.distanceDeltaKm,
    this.previousLiters,
    this.litersDelta,
    this.previousCost,
    this.costDelta,
    this.consumptionPer100Km,
    this.previousConsumptionPer100Km,
    this.consumptionDeltaPer100Km,
    this.costPerKm,
    this.isAccumulatedPartialSpan = false,
  });

  final FuelEntry entry;
  final bool isBaseline;
  final int? previousOdometerKm;
  final int? distanceDeltaKm;
  final double? previousLiters;
  final double? litersDelta;
  final double? previousCost;
  final double? costDelta;
  final double? consumptionPer100Km;
  final double? previousConsumptionPer100Km;
  final double? consumptionDeltaPer100Km;
  final double? costPerKm;
  final bool isAccumulatedPartialSpan;
}

class VehicleFuelSummary {
  const VehicleFuelSummary({
    required this.totalEntries,
    required this.latestOdometerKm,
    required this.totalTrackedDistanceKm,
    required this.totalLiters,
    required this.totalCost,
    this.totalExpensesCost = 0,
    this.averageConsumptionPer100Km,
    this.averageCostPerKm,
    this.totalOwnershipCostPerKm,
    this.latestAnalyzed,
  });

  final int totalEntries;
  final int? latestOdometerKm;
  final int totalTrackedDistanceKm;
  final double totalLiters;
  final double totalCost;
  final double totalExpensesCost;
  final double? averageConsumptionPer100Km;
  final double? averageCostPerKm;

  /// Yakıt + Bakım/Sigorta/MTV dahil gerçek toplam km maliyeti (TCO)
  final double? totalOwnershipCostPerKm;
  final AnalyzedFuelEntry? latestAnalyzed;

  double get grandTotalCost => totalCost + totalExpensesCost;
}
