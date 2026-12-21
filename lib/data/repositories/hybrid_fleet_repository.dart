import 'dart:convert';
import 'dart:io';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/config/app_config.dart';
import '../../core/validators/app_validators.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/entities/fuel_entry.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/repositories/fleet_repository.dart';
import '../datasources/local/app_database.dart';
import '../datasources/local/secure_session_vault.dart';
import '../datasources/remote/remote_api_client.dart';

class HybridFleetRepository implements FleetRepository {
  HybridFleetRepository({
    required this.database,
    required this.sessionVault,
    required this.config,
    RemoteApiClient? remoteClient,
  }) : _remote = remoteClient ?? RemoteApiClient(baseUrl: config.apiBaseUrl);

  static const String _keyRemoteJwt = 'remote_jwt_token';

  final AppDatabase database;
  final SessionVault sessionVault;
  final AppConfig config;
  final RemoteApiClient _remote;
  final Uuid _uuid = const Uuid();

  Future<String?> _jwt() => sessionVault.read(_keyRemoteJwt);

  @override
  Future<List<Vehicle>> listVehicles(String ownerId) async {
    if (config.mode == DataBackendMode.remoteApi) {
      final Map<String, Object?> res = await _remote.getJson(
        '/vehicles',
        token: await _jwt(),
      );
      final List<Object?> raw =
          (res['vehicles'] as List<Object?>?) ?? const <Object?>[];
      return raw
          .whereType<Map<String, Object?>>()
          .map(Vehicle.fromMap)
          .toList(growable: false);
    }

    final Database db = await database.database;
    final List<Map<String, Object?>> rows = await db.query(
      'vehicles',
      where: 'owner_id = ?',
      whereArgs: <Object?>[ownerId],
      orderBy: 'created_at ASC',
    );
    return rows.map(Vehicle.fromMap).toList(growable: false);
  }

  @override
  Future<Vehicle> createVehicle({
    required String ownerId,
    required String name,
    required String plate,
    required FuelType fuelType,
    required int initialKm,
    double? tankCapacityLiters,
  }) async {
    final String cleanName = name.trim();
    final String cleanPlate = plate.trim().toUpperCase();

    if (cleanName.length < 2) {
      throw const AppException('Araç adı en az 2 karakter olmalıdır.');
    }
    if (cleanPlate.length < 4) {
      throw const AppException('Geçerli bir plaka giriniz (örn. 34 ABC 123).');
    }
    if (initialKm < 0 || initialKm > 9999999) {
      throw const AppException(
        'Başlangıç kilometresi 0 ile 9.999.999 km arasında olmalıdır.',
      );
    }
    if (tankCapacityLiters != null &&
        (tankCapacityLiters < 5 || tankCapacityLiters > 2000)) {
      throw const AppException(
        'Depo kapasitesi 5,00 L ile 2.000,00 L arasında olmalıdır.',
      );
    }

    if (config.mode == DataBackendMode.remoteApi) {
      final Map<String, Object?> res = await _remote.postJson(
        '/vehicles',
        token: await _jwt(),
        body: <String, Object?>{
          'name': cleanName,
          'plate': cleanPlate,
          'fuelType': fuelType.code,
          'initialKm': initialKm,
          'tankCapacityLiters': tankCapacityLiters,
        },
      );
      return Vehicle.fromMap(res['vehicle']! as Map<String, Object?>);
    }

    final Database db = await database.database;
    final String id = _uuid.v4();
    final DateTime now = DateTime.now();

    await db.insert('vehicles', <String, Object?>{
      'id': id,
      'owner_id': ownerId,
      'name': cleanName,
      'plate': cleanPlate,
      'fuel_type': fuelType.code,
      'initial_km': initialKm,
      'tank_capacity_liters': tankCapacityLiters,
      'created_at': now.toIso8601String(),
    });

    return Vehicle(
      id: id,
      ownerId: ownerId,
      name: cleanName,
      plate: cleanPlate,
      fuelType: fuelType,
      initialKm: initialKm,
      tankCapacityLiters: tankCapacityLiters,
      createdAt: now,
    );
  }

  @override
  Future<void> updateVehicle({
    required String ownerId,
    required String vehicleId,
    required String name,
    required String plate,
    required FuelType fuelType,
    required int initialKm,
    double? tankCapacityLiters,
  }) async {
    final String cleanName = name.trim();
    final String cleanPlate = plate.trim().toUpperCase();
    if (cleanName.length < 2 || cleanPlate.length < 4) {
      throw const AppException('Araç adı ve plaka bilgisi geçerli olmalıdır.');
    }

    final Database db = await database.database;
    await db.update(
      'vehicles',
      <String, Object?>{
        'name': cleanName,
        'plate': cleanPlate,
        'fuel_type': fuelType.code,
        'initial_km': initialKm,
        'tank_capacity_liters': tankCapacityLiters,
      },
      where: 'id = ? AND owner_id = ?',
      whereArgs: <Object?>[vehicleId, ownerId],
    );
  }

  @override
  Future<void> deleteVehicle({
    required String ownerId,
    required String vehicleId,
  }) async {
    final Database db = await database.database;
    await db.delete(
      'vehicles',
      where: 'id = ? AND owner_id = ?',
      whereArgs: <Object?>[vehicleId, ownerId],
    );
  }

  @override
  Future<List<Driver>> listDrivers(String ownerId) async {
    if (config.mode == DataBackendMode.remoteApi) {
      final Map<String, Object?> res = await _remote.getJson(
        '/drivers',
        token: await _jwt(),
      );
      final List<Object?> raw =
          (res['drivers'] as List<Object?>?) ?? const <Object?>[];
      return raw
          .whereType<Map<String, Object?>>()
          .map(Driver.fromMap)
          .toList(growable: false);
    }

    final Database db = await database.database;
    final List<Map<String, Object?>> rows = await db.query(
      'drivers',
      where: 'owner_id = ?',
      whereArgs: <Object?>[ownerId],
      orderBy: 'created_at ASC',
    );
    return rows.map(Driver.fromMap).toList(growable: false);
  }

  @override
  Future<Driver> createDriver({
    required String ownerId,
    required String fullName,
    String? phone,
    String? note,
  }) async {
    final String cleanName = fullName.trim();
    if (cleanName.length < 2 || cleanName.length > 80) {
      throw const AppException('Şoför adı 2 ile 80 karakter arasında olmalıdır.');
    }
    final String? cleanPhone =
        (phone != null && phone.trim().isNotEmpty) ? phone.trim() : null;
    final String? cleanNote =
        (note != null && note.trim().isNotEmpty) ? note.trim() : null;

    if (config.mode == DataBackendMode.remoteApi) {
      final Map<String, Object?> res = await _remote.postJson(
        '/drivers',
        token: await _jwt(),
        body: <String, Object?>{
          'fullName': cleanName,
          'phone': cleanPhone,
          'note': cleanNote,
        },
      );
      return Driver.fromMap(res['driver']! as Map<String, Object?>);
    }

    final Database db = await database.database;
    final String id = _uuid.v4();
    final DateTime now = DateTime.now();

    await db.insert('drivers', <String, Object?>{
      'id': id,
      'owner_id': ownerId,
      'full_name': cleanName,
      'phone': cleanPhone,
      'note': cleanNote,
      'created_at': now.toIso8601String(),
    });

    return Driver(
      id: id,
      ownerId: ownerId,
      fullName: cleanName,
      phone: cleanPhone,
      note: cleanNote,
      createdAt: now,
    );
  }

  @override
  Future<void> deleteDriver({
    required String ownerId,
    required String driverId,
  }) async {
    if (config.mode == DataBackendMode.remoteApi) {
      await _remote.deleteJson('/drivers/$driverId', token: await _jwt());
      return;
    }

    final Database db = await database.database;
    await db.delete(
      'drivers',
      where: 'id = ? AND owner_id = ?',
      whereArgs: <Object?>[driverId, ownerId],
    );
  }

  @override
  Future<List<FuelEntry>> listFuelEntries({
    required String ownerId,
    required String vehicleId,
    String? driverId,
  }) async {
    if (config.mode == DataBackendMode.remoteApi) {
      final Map<String, Object?> res = await _remote.getJson(
        '/fuel-entries',
        token: await _jwt(),
        query: <String, String>{'vehicleId': vehicleId},
      );
      final List<Object?> raw =
          (res['entries'] as List<Object?>?) ?? const <Object?>[];
      List<FuelEntry> list = raw
          .whereType<Map<String, Object?>>()
          .map(FuelEntry.fromMap)
          .toList(growable: false);
      if (driverId != null && driverId.isNotEmpty) {
        list = list
            .where((FuelEntry e) => e.driverId == driverId)
            .toList(growable: false);
      }
      return list;
    }

    final Database db = await database.database;
    final String driverClause =
        (driverId != null && driverId.isNotEmpty) ? 'AND f.driver_id = ?' : '';
    final List<Object?> args = <Object?>[
      ownerId,
      vehicleId,
      if (driverId != null && driverId.isNotEmpty) driverId,
    ];

    final List<Map<String, Object?>> rows = await db.rawQuery(
      '''
      SELECT f.*, d.full_name AS driver_name
      FROM fuel_entries f
      LEFT JOIN drivers d ON d.id = f.driver_id
      WHERE f.owner_id = ? AND f.vehicle_id = ? $driverClause
      ORDER BY f.recorded_at ASC, f.odometer_km ASC
      ''',
      args,
    );
    return rows.map(FuelEntry.fromMap).toList(growable: false);
  }

  @override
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
  }) async {
    final String isoDate = recordedAt.toIso8601String();
    final String? cleanStation =
        (stationName != null && stationName.trim().isNotEmpty)
            ? stationName.trim()
            : null;
    final String? cleanNotes =
        (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null;

    if (config.mode == DataBackendMode.remoteApi) {
      String? imageBase64;
      if (odometerImagePath != null && File(odometerImagePath).existsSync()) {
        final List<int> bytes = await File(odometerImagePath).readAsBytes();
        imageBase64 = base64Encode(bytes);
      }
      final Map<String, Object?> res = await _remote.postJson(
        '/fuel-entries',
        token: await _jwt(),
        body: <String, Object?>{
          'vehicleId': vehicleId,
          'driverId': driverId,
          'odometerKm': odometerKm,
          'liters': liters,
          'pricePerLiter': pricePerLiter,
          'totalCost': totalCost,
          'isFullTank': isFullTank,
          'stationName': cleanStation,
          'notes': cleanNotes,
          'odometerImageBase64': imageBase64,
          'recordedAt': isoDate,
        },
      );
      return FuelEntry(
        id: res['id']! as String,
        vehicleId: vehicleId,
        ownerId: ownerId,
        driverId: driverId,
        odometerKm: odometerKm,
        liters: liters,
        pricePerLiter: pricePerLiter,
        totalCost: totalCost,
        isFullTank: isFullTank,
        stationName: cleanStation,
        notes: cleanNotes,
        odometerImagePath: odometerImagePath,
        recordedAt: recordedAt,
        createdAt: DateTime.now(),
      );
    }

    final Database db = await database.database;

    // Kronolojik komşuları veritabanından sorgulayıp katı kilometre kontrolü uygula
    final List<Map<String, Object?>> prevRows = await db.query(
      'fuel_entries',
      columns: <String>['odometer_km'],
      where: 'owner_id = ? AND vehicle_id = ? AND recorded_at <= ?',
      whereArgs: <Object?>[ownerId, vehicleId, isoDate],
      orderBy: 'recorded_at DESC, odometer_km DESC',
      limit: 1,
    );
    final int? prevKm = prevRows.isNotEmpty
        ? (prevRows.first['odometer_km']! as num).toInt()
        : null;

    final List<Map<String, Object?>> nextRows = await db.query(
      'fuel_entries',
      columns: <String>['odometer_km'],
      where: 'owner_id = ? AND vehicle_id = ? AND recorded_at > ?',
      whereArgs: <Object?>[ownerId, vehicleId, isoDate],
      orderBy: 'recorded_at ASC, odometer_km ASC',
      limit: 1,
    );
    final int? nextKm = nextRows.isNotEmpty
        ? (nextRows.first['odometer_km']! as num).toInt()
        : null;

    final FuelEntryValidationSummary check = AppValidators.validateFuelEntry(
      odometerKm: odometerKm,
      liters: liters,
      pricePerLiter: pricePerLiter,
      totalCost: totalCost,
      previousKm: prevKm,
      nextKm: nextKm,
    );
    if (!check.isValid) {
      throw AppException(check.hardErrors.first);
    }

    String? driverName;
    if (driverId != null && driverId.isNotEmpty) {
      final List<Map<String, Object?>> dRows = await db.query(
        'drivers',
        columns: <String>['full_name'],
        where: 'id = ? AND owner_id = ?',
        whereArgs: <Object?>[driverId, ownerId],
        limit: 1,
      );
      if (dRows.isNotEmpty) {
        driverName = dRows.first['full_name'] as String?;
      }
    }

    final String id = _uuid.v4();
    final DateTime now = DateTime.now();

    await db.insert('fuel_entries', <String, Object?>{
      'id': id,
      'vehicle_id': vehicleId,
      'owner_id': ownerId,
      'driver_id': driverId,
      'odometer_km': odometerKm,
      'liters': liters,
      'price_per_liter': pricePerLiter,
      'total_cost': totalCost,
      'is_full_tank': isFullTank ? 1 : 0,
      'station_name': cleanStation,
      'notes': cleanNotes,
      'odometer_image_path': odometerImagePath,
      'recorded_at': isoDate,
      'created_at': now.toIso8601String(),
    });

    return FuelEntry(
      id: id,
      vehicleId: vehicleId,
      ownerId: ownerId,
      driverId: driverId,
      driverName: driverName,
      odometerKm: odometerKm,
      liters: liters,
      pricePerLiter: pricePerLiter,
      totalCost: totalCost,
      isFullTank: isFullTank,
      stationName: cleanStation,
      notes: cleanNotes,
      odometerImagePath: odometerImagePath,
      recordedAt: recordedAt,
      createdAt: now,
    );
  }

  @override
  Future<void> deleteFuelEntry({
    required String ownerId,
    required String entryId,
  }) async {
    if (config.mode == DataBackendMode.remoteApi) {
      await _remote.deleteJson('/fuel-entries/$entryId', token: await _jwt());
      return;
    }

    final Database db = await database.database;
    await db.delete(
      'fuel_entries',
      where: 'id = ? AND owner_id = ?',
      whereArgs: <Object?>[entryId, ownerId],
    );
  }
}
