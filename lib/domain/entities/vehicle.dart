import '../../core/l10n/l10n.dart';

enum FuelType {
  diesel('diesel', 'Motorin', 'L'),
  gasoline('gasoline', 'Benzin', 'L'),
  lpg('lpg', 'LPG', 'L'),
  lpgGasoline('lpg_gasoline', 'LPG + Benzin', 'L'),
  hybrid('hybrid', 'Hibrit', 'L'),
  electric('electric', 'Elektrik', 'kWh');

  const FuelType(this.code, this._label, this.unitSymbol);

  final String code;
  final String _label;
  String get label => tr(_label);
  final String unitSymbol;

  bool get isDualFuel => this == FuelType.lpgGasoline;

  static FuelType fromCode(String? raw) {
    for (final FuelType type in FuelType.values) {
      if (type.code == raw) return type;
    }
    return FuelType.diesel;
  }
}

enum VehicleKind {
  car('car', 'Otomobil'),
  motorcycle('motorcycle', 'Motosiklet'),
  commercial('commercial', 'Ticari');

  const VehicleKind(this.code, this._label);

  final String code;
  final String _label;
  String get label => tr(_label);

  static VehicleKind fromCode(String? raw) {
    for (final VehicleKind kind in VehicleKind.values) {
      if (kind.code == raw) return kind;
    }
    return VehicleKind.car;
  }
}

class Vehicle {
  const Vehicle({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.plate,
    required this.fuelType,
    required this.initialKm,
    required this.createdAt,
    this.kind = VehicleKind.car,
    this.tankCapacityLiters,
    this.monthlyBudget,
  });

  final String id;
  final String ownerId;
  final String name;
  final String plate;
  final VehicleKind kind;
  final FuelType fuelType;
  final int initialKm;
  final double? tankCapacityLiters;

  /// Yakıt ve giderler için aylık bütçe (₺); belirlenmediyse boş.
  final double? monthlyBudget;
  final DateTime createdAt;

  factory Vehicle.fromMap(Map<String, Object?> map) {
    final Object? capRaw =
        map['tank_capacity_liters'] ?? map['tankCapacityLiters'];
    final Object? budgetRaw = map['monthly_budget'] ?? map['monthlyBudget'];
    return Vehicle(
      id: map['id']! as String,
      ownerId: (map['owner_id'] ?? map['ownerId'])! as String,
      name: map['name']! as String,
      plate: map['plate']! as String,
      kind: VehicleKind.fromCode(
        (map['vehicle_type'] ?? map['vehicleType']) as String?,
      ),
      fuelType: FuelType.fromCode(
        (map['fuel_type'] ?? map['fuelType']) as String?,
      ),
      initialKm: ((map['initial_km'] ?? map['initialKm'])! as num).toInt(),
      tankCapacityLiters: capRaw == null ? null : (capRaw as num).toDouble(),
      monthlyBudget: (budgetRaw as num?)?.toDouble(),
      createdAt: DateTime.parse(
        (map['created_at'] ?? map['createdAt'])! as String,
      ).toLocal(),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'ownerId': ownerId,
    'name': name,
    'plate': plate,
    'vehicleType': kind.code,
    'fuelType': fuelType.code,
    'initialKm': initialKm,
    'tankCapacityLiters': tankCapacityLiters,
    'monthlyBudget': monthlyBudget,
    'createdAt': createdAt.toIso8601String(),
  };
}

class Driver {
  const Driver({
    required this.id,
    required this.ownerId,
    required this.fullName,
    required this.createdAt,
    this.phone,
    this.note,
  });

  final String id;
  final String ownerId;
  final String fullName;
  final String? phone;
  final String? note;
  final DateTime createdAt;

  factory Driver.fromMap(Map<String, Object?> map) {
    return Driver(
      id: map['id']! as String,
      ownerId: (map['owner_id'] ?? map['ownerId'])! as String,
      fullName: (map['full_name'] ?? map['fullName'])! as String,
      phone: map['phone'] as String?,
      note: map['note'] as String?,
      createdAt: DateTime.parse(
        (map['created_at'] ?? map['createdAt'])! as String,
      ).toLocal(),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'ownerId': ownerId,
    'fullName': fullName,
    'phone': phone,
    'note': note,
    'createdAt': createdAt.toIso8601String(),
  };
}
