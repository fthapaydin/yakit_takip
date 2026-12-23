import '../../core/l10n/l10n.dart';
import 'photo_ref.dart';

enum DrivingCondition {
  mixed('mixed', 'Karma'),
  city('city', 'Şehir İçi'),
  highway('highway', 'Uzun Yol');

  const DrivingCondition(this.code, this._label);

  final String code;
  final String _label;
  String get label => tr(_label);

  static DrivingCondition fromCode(String? raw) {
    for (final DrivingCondition c in DrivingCondition.values) {
      if (c.code == raw) return c;
    }
    return DrivingCondition.mixed;
  }
}

enum AnomalySeverity { warning, critical }

class FuelAnomalyFlag {
  const FuelAnomalyFlag({
    required this.code,
    required this.title,
    required this.detail,
    required this.severity,
  });

  final String code;
  final String title;
  final String detail;
  final AnomalySeverity severity;
}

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
    this.isReserveLightOn = false,
    this.isUttsVerified = false,
    this.drivingCondition = DrivingCondition.mixed,
    this.imageCapturedAt,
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

  /// Depo fullenmeden "Yakıt Işığı Yandığında" alındı mı? (Işık->Işık kesin tüketim referansı)
  final bool isReserveLightOn;

  /// UTTS (Ulusal Taşıt Tanıma Sistemi) doğrulanmış vergi/gider fişi mi?
  final bool isUttsVerified;

  /// Sürüş koşulu: Şehir İçi / Uzun Yol / Karma
  final DrivingCondition drivingCondition;

  /// Yüklenen kadran/fiş fotoğrafının EXIF / dosya çekim zamanı (eski görsel kontrolü için)
  final DateTime? imageCapturedAt;

  final String? fuelSubType;
  final String? stationName;
  final String? notes;
  final String? odometerImagePath;
  final DateTime recordedAt;
  final DateTime createdAt;

  String? get fuelSubTypeLabel => switch (fuelSubType) {
    'lpg' => 'LPG',
    'gasoline' => tr('Benzin'),
    'electric' => tr('Elektrik'),
    _ => null,
  };

  static bool _parseBool(Object? raw, {bool fallback = false}) {
    return switch (raw) {
      final bool b => b,
      final num n => n != 0,
      _ => fallback,
    };
  }

  factory FuelEntry.fromMap(Map<String, Object?> map) {
    final Object? capAtRaw = map['image_captured_at'] ?? map['imageCapturedAt'];
    return FuelEntry(
      id: map['id']! as String,
      vehicleId: (map['vehicle_id'] ?? map['vehicleId'])! as String,
      ownerId: (map['owner_id'] ?? map['ownerId'])! as String,
      driverId: (map['driver_id'] ?? map['driverId']) as String?,
      driverName: (map['driver_name'] ?? map['driverName']) as String?,
      odometerKm: ((map['odometer_km'] ?? map['odometerKm'])! as num).toInt(),
      liters: ((map['liters'])! as num).toDouble(),
      pricePerLiter: ((map['price_per_liter'] ?? map['pricePerLiter'])! as num)
          .toDouble(),
      totalCost: ((map['total_cost'] ?? map['totalCost'])! as num).toDouble(),
      isFullTank: _parseBool(
        map['is_full_tank'] ?? map['isFullTank'],
        fallback: true,
      ),
      isReserveLightOn: _parseBool(
        map['is_reserve_light'] ?? map['isReserveLightOn'],
      ),
      isUttsVerified: _parseBool(
        map['is_utts_verified'] ?? map['isUttsVerified'],
      ),
      drivingCondition: DrivingCondition.fromCode(
        (map['driving_condition'] ?? map['drivingCondition']) as String?,
      ),
      imageCapturedAt: (capAtRaw is String && capAtRaw.isNotEmpty)
          ? DateTime.tryParse(capAtRaw)?.toLocal()
          : null,
      fuelSubType: (map['fuel_sub_type'] ?? map['fuelSubType']) as String?,
      stationName: (map['station_name'] ?? map['stationName']) as String?,
      notes: map['notes'] as String?,
      odometerImagePath: _parseBool(map['has_image'])
          ? PhotoRef.fuelEntry(map['id']! as String)
          : (map['odometer_image_path'] ?? map['odometerImagePath']) as String?,
      recordedAt: DateTime.parse(
        (map['recorded_at'] ?? map['recordedAt'])! as String,
      ).toLocal(),
      createdAt: DateTime.parse(
        (map['created_at'] ?? map['createdAt'])! as String,
      ).toLocal(),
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
    'isReserveLightOn': isReserveLightOn,
    'isUttsVerified': isUttsVerified,
    'drivingCondition': drivingCondition.code,
    'imageCapturedAt': imageCapturedAt?.toIso8601String(),
    'fuelSubType': fuelSubType,
    'stationName': stationName,
    'notes': notes,
    'odometerImagePath': odometerImagePath,
    'recordedAt': recordedAt.toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
  };
}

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
    this.isReserveToReserveCalc = false,
    this.spanKm,
    this.spanLiters,
    this.spanCost,
    this.anomalies = const <FuelAnomalyFlag>[],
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

  /// Depoyu fullemeden iki "Yakıt Işığı Yandı" noktası arasındaki kesin hesap mı?
  final bool isReserveToReserveCalc;

  /// Tüketimin ölçüldüğü yol, yakıt ve tutar. Ortalamalar satırların
  /// ortalaması değil, bunların toplamı üzerinden alınır.
  final int? spanKm;
  final double? spanLiters;
  final double? spanCost;

  /// Suistimal, eski fotoğraf veya mekanik anomali uyarıları
  final List<FuelAnomalyFlag> anomalies;
}

class VehicleFuelSummary {
  const VehicleFuelSummary({
    required this.totalEntries,
    required this.latestOdometerKm,
    required this.totalTrackedDistanceKm,
    required this.totalLiters,
    required this.totalCost,
    this.totalExpensesCost = 0,
    this.uttsVerifiedCost = 0,
    this.anomalyCount = 0,
    this.averageConsumptionPer100Km,
    this.isAverageEstimated = false,
    this.cityConsumptionPer100Km,
    this.highwayConsumptionPer100Km,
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
  final double uttsVerifiedCost;
  final int anomalyCount;
  final double? averageConsumptionPer100Km;

  /// Hiç ölçüm yokken uzun yoldan yaklaşık bulunduysa doğru.
  final bool isAverageEstimated;
  final double? cityConsumptionPer100Km;
  final double? highwayConsumptionPer100Km;
  final double? averageCostPerKm;
  final double? totalOwnershipCostPerKm;
  final AnalyzedFuelEntry? latestAnalyzed;

  double get grandTotalCost => totalCost + totalExpensesCost;

  /// Türkiye akaryakıt %20 KDV içinden KDV Hariç Net Matrah (UTTS onaylı fişler)
  double get uttsNetTaxBase => uttsVerifiedCost / 1.20;

  /// İndirilebilir %20 KDV tutarı
  double get uttsDeductibleVat => uttsVerifiedCost - uttsNetTaxBase;
}
