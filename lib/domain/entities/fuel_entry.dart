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
  final String? stationName;
  final String? notes;
  final String? odometerImagePath;
  final DateTime recordedAt;
  final DateTime createdAt;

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

  /// Aracın ilk yakıt/kadran kaydı mı? (Başlangıç referansı)
  final bool isBaseline;

  final int? previousOdometerKm;

  /// Bir önceki kayıttan bu kayda kadar yapılan kilometre (km[n] - km[n-1])
  final int? distanceDeltaKm;

  final double? previousLiters;

  /// Bir önceki yakıt alımına kıyasla alınan litre farkı (L[n] - L[n-1])
  final double? litersDelta;

  final double? previousCost;

  /// Bir önceki yakıt alımına kıyasla ödenen tutar farkı (TL[n] - TL[n-1])
  final double? costDelta;

  /// 100 km'de ortalama yakıt tüketimi (L/100 km)
  final double? consumptionPer100Km;

  final double? previousConsumptionPer100Km;

  /// Bir önceki periyoda göre tüketim farkı (negatif ise tasarruf, pozitif ise artış)
  final double? consumptionDeltaPer100Km;

  /// 1 km başına yakıt maliyeti (TL/km)
  final double? costPerKm;

  /// Kısmi alımlar sonrası tam depoda birleştirilmiş hesaplama mı?
  final bool isAccumulatedPartialSpan;
}

class VehicleFuelSummary {
  const VehicleFuelSummary({
    required this.totalEntries,
    required this.latestOdometerKm,
    required this.totalTrackedDistanceKm,
    required this.totalLiters,
    required this.totalCost,
    this.averageConsumptionPer100Km,
    this.averageCostPerKm,
    this.latestAnalyzed,
  });

  final int totalEntries;
  final int? latestOdometerKm;
  final int totalTrackedDistanceKm;
  final double totalLiters;
  final double totalCost;
  final double? averageConsumptionPer100Km;
  final double? averageCostPerKm;
  final AnalyzedFuelEntry? latestAnalyzed;
}
