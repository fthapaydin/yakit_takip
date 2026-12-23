import '../../core/l10n/l10n.dart';

enum TireSeasonType {
  summer('summer', 'Yazlık Lastik'),
  winter('winter', 'Kışlık Lastik'),
  allSeason('all_season', '4 Mevsim Lastik');

  const TireSeasonType(this.code, this._label);

  final String code;
  final String _label;
  String get label => tr(_label);

  static TireSeasonType fromCode(String? raw) {
    for (final TireSeasonType t in TireSeasonType.values) {
      if (t.code == raw) return t;
    }
    return TireSeasonType.summer;
  }
}

class VehicleGloveboxProfile {
  const VehicleGloveboxProfile({
    required this.vehicleId,
    required this.ownerId,
    this.engineOilSpec,
    this.oilCapacityLiters,
    this.tireSizeAndPressure,
    this.activeTireSeason = TireSeasonType.summer,
    this.tireMountedAtKm,
    this.batteryInstallDate,
    this.insuranceCompanyAndPolicyNo,
    this.kaskoCompanyAndPolicyNo,
    this.roadsideAssistancePhone,
    this.partCodesAndNotes,
    this.updatedAt,
  });

  final String vehicleId;
  final String ownerId;
  final String? engineOilSpec;
  final String? oilCapacityLiters;
  final String? tireSizeAndPressure;
  final TireSeasonType activeTireSeason;
  final int? tireMountedAtKm;
  final String? batteryInstallDate;
  final String? insuranceCompanyAndPolicyNo;
  final String? kaskoCompanyAndPolicyNo;
  final String? roadsideAssistancePhone;
  final String? partCodesAndNotes;
  final DateTime? updatedAt;

  /// Güncel kadrana göre mevcut lastik setiyle yapılan toplam kilometre
  int? drivenKmOnCurrentTires(int currentOdometerKm) {
    if (tireMountedAtKm == null) return null;
    final int diff = currentOdometerKm - tireMountedAtKm!;
    return diff >= 0 ? diff : 0;
  }

  factory VehicleGloveboxProfile.fromMap(Map<String, Object?> map) {
    final Object? mountedRaw = map['tire_mounted_at_km'];
    final Object? updatedRaw = map['updated_at'];
    return VehicleGloveboxProfile(
      vehicleId: map['vehicle_id']! as String,
      ownerId: map['owner_id']! as String,
      engineOilSpec: map['engine_oil_spec'] as String?,
      oilCapacityLiters: map['oil_capacity_liters'] as String?,
      tireSizeAndPressure: map['tire_size_pressure'] as String?,
      activeTireSeason: TireSeasonType.fromCode(
        map['active_tire_season'] as String?,
      ),
      tireMountedAtKm: mountedRaw == null ? null : (mountedRaw as num).toInt(),
      batteryInstallDate: map['battery_install_date'] as String?,
      insuranceCompanyAndPolicyNo: map['insurance_policy_no'] as String?,
      kaskoCompanyAndPolicyNo: map['kasko_policy_no'] as String?,
      roadsideAssistancePhone: map['roadside_phone'] as String?,
      partCodesAndNotes: map['part_codes_notes'] as String?,
      updatedAt: (updatedRaw is String && updatedRaw.isNotEmpty)
          ? DateTime.tryParse(updatedRaw)?.toLocal()
          : null,
    );
  }

  VehicleGloveboxProfile copyFor({
    required String vehicleId,
    required String ownerId,
  }) => VehicleGloveboxProfile.fromMap(<String, Object?>{
    ...toDbMap(),
    'vehicle_id': vehicleId,
    'owner_id': ownerId,
  });

  Map<String, Object?> toDbMap() => <String, Object?>{
    'vehicle_id': vehicleId,
    'owner_id': ownerId,
    'engine_oil_spec': _clean(engineOilSpec),
    'oil_capacity_liters': _clean(oilCapacityLiters),
    'tire_size_pressure': _clean(tireSizeAndPressure),
    'active_tire_season': activeTireSeason.code,
    'tire_mounted_at_km': tireMountedAtKm,
    'battery_install_date': _clean(batteryInstallDate),
    'insurance_policy_no': _clean(insuranceCompanyAndPolicyNo),
    'kasko_policy_no': _clean(kaskoCompanyAndPolicyNo),
    'roadside_phone': _clean(roadsideAssistancePhone),
    'part_codes_notes': _clean(partCodesAndNotes),
    'updated_at': (updatedAt ?? DateTime.now()).toIso8601String(),
  };

  static String? _clean(String? raw) {
    if (raw == null) return null;
    final String t = raw.trim();
    return t.isEmpty ? null : t;
  }
}
