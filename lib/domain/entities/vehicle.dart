enum FuelType {
  diesel('diesel', 'Motorin'),
  gasoline('gasoline', 'Benzin'),
  lpg('lpg', 'LPG');

  const FuelType(this.code, this.label);

  final String code;
  final String label;

  static FuelType fromCode(String? raw) {
    for (final FuelType type in FuelType.values) {
      if (type.code == raw) return type;
    }
    return FuelType.diesel;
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
    this.tankCapacityLiters,
  });

  final String id;
  final String ownerId;
  final String name;
  final String plate;
  final FuelType fuelType;
  final int initialKm;
  final double? tankCapacityLiters;
  final DateTime createdAt;

  factory Vehicle.fromMap(Map<String, Object?> map) {
    final Object? capRaw =
        map['tank_capacity_liters'] ?? map['tankCapacityLiters'];
    return Vehicle(
      id: map['id']! as String,
      ownerId: (map['owner_id'] ?? map['ownerId'])! as String,
      name: map['name']! as String,
      plate: map['plate']! as String,
      fuelType: FuelType.fromCode(
        (map['fuel_type'] ?? map['fuelType']) as String?,
      ),
      initialKm: ((map['initial_km'] ?? map['initialKm'])! as num).toInt(),
      tankCapacityLiters: capRaw == null ? null : (capRaw as num).toDouble(),
      createdAt: DateTime.parse(
        (map['created_at'] ?? map['createdAt'])! as String,
      ),
    );
  }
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
      ),
    );
  }
}
