import 'dart:convert';
import 'dart:io';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/config/app_config.dart';
import '../../core/validators/app_validators.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/entities/expense_and_reminder.dart';
import '../../domain/entities/fleet_overview.dart';
import '../../domain/entities/fuel_entry.dart';
import '../../domain/entities/glovebox_profile.dart';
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

  static const int _pageSize = 500;
  static const int _maxPages = 40;

  /// Sunucu listeleri sayfalı döner (varsayılan 200, en fazla 500). Tüm
  /// kayıtlar gelene kadar sayfa sayfa okunur; aksi halde 200'den fazla
  /// kaydı olan araçta en yeni kayıtlar hiç görünmez.
  Future<List<Object?>> _getAllPages(
    String path,
    String key,
    Map<String, String> query,
  ) async {
    final String? token = await _jwt();
    final List<Object?> all = <Object?>[];
    for (int page = 0; page < _maxPages; page++) {
      final Map<String, Object?> res = await _remote.getJson(
        path,
        token: token,
        query: <String, String>{
          ...query,
          'limit': '$_pageSize',
          'offset': '${page * _pageSize}',
        },
      );
      final List<Object?> chunk =
          (res[key] as List<Object?>?) ?? const <Object?>[];
      all.addAll(chunk);
      if (chunk.length < _pageSize) break;
    }
    return all;
  }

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
  Future<FleetOverviewSummary> getFleetOverview(String ownerId) async {
    if (config.mode == DataBackendMode.remoteApi) {
      final List<Vehicle> vehicles = await listVehicles(ownerId);
      final List<VehicleFleetMetric> metrics = <VehicleFleetMetric>[];
      for (final Vehicle v in vehicles) {
        final List<FuelEntry> entries = await listFuelEntries(
          ownerId: ownerId,
          vehicleId: v.id,
        );
        final List<VehicleExpense> expenses = await listExpenses(
          ownerId: ownerId,
          vehicleId: v.id,
        );
        final int count = entries.length;
        final int latestKm = count > 0 ? entries.last.odometerKm : v.initialKm;
        final int? lastDelta = count >= 2
            ? (entries.last.odometerKm - entries[count - 2].odometerKm)
            : null;
        final int totalDist = count >= 2
            ? (entries.last.odometerKm - entries.first.odometerKm)
            : 0;
        final double totalLiters = entries.fold<double>(
          0.0,
          (double s, FuelEntry e) => s + e.liters,
        );
        final double consumedAfterFirst = count >= 2
            ? (totalLiters - entries.first.liters)
            : 0.0;
        final double? avgCons = (totalDist > 0 && consumedAfterFirst > 0)
            ? (consumedAfterFirst / totalDist) * 100
            : null;
        final double fuelCost = entries.fold<double>(
          0.0,
          (double s, FuelEntry e) => s + e.totalCost,
        );
        final double expCost = expenses.fold<double>(
          0.0,
          (double s, VehicleExpense e) => s + e.amount,
        );
        metrics.add(
          VehicleFleetMetric(
            vehicle: v,
            entryCount: count,
            latestOdometerKm: latestKm,
            lastDistanceDeltaKm: lastDelta,
            totalDistanceKm: totalDist,
            totalLiters: totalLiters,
            totalFuelCost: fuelCost,
            totalExpenseCost: expCost,
            averageConsumptionPer100Km: avgCons,
            lastDriverName: count > 0 ? entries.last.driverName : null,
            lastRecordedAt: count > 0 ? entries.last.recordedAt : null,
          ),
        );
      }
      return FleetOverviewSummary(vehicleMetrics: metrics);
    }

    // Tek sorguda (N+1 olmadan) tüm filodaki araçların KM, yakıt, tüketim, gider ve uyarı özeti
    final Database db = await database.database;
    final String nowIso = DateTime.now().toIso8601String();
    final List<Map<String, Object?>> rows = await db.rawQuery(
      '''
      SELECT
        v.id,
        v.owner_id,
        v.name,
        v.plate,
        v.fuel_type,
        v.initial_km,
        v.tank_capacity_liters,
        v.created_at,
        COALESCE(fa.entry_count, 0) AS entry_count,
        fa.min_km AS min_km,
        fa.max_km AS max_km,
        COALESCE(fa.total_liters, 0.0) AS total_liters,
        COALESCE(fa.total_fuel_cost, 0.0) AS total_fuel_cost,
        fa.last_recorded_at AS last_recorded_at,
        (
          SELECT f1.liters
          FROM fuel_entries f1
          WHERE f1.vehicle_id = v.id AND f1.owner_id = v.owner_id
          ORDER BY f1.recorded_at ASC, f1.odometer_km ASC
          LIMIT 1
        ) AS first_liters,
        (
          SELECT f2.odometer_km
          FROM fuel_entries f2
          WHERE f2.vehicle_id = v.id AND f2.owner_id = v.owner_id
          ORDER BY f2.recorded_at DESC, f2.odometer_km DESC
          LIMIT 1 OFFSET 1
        ) AS prev_km,
        (
          SELECT d.full_name
          FROM fuel_entries f3
          JOIN drivers d ON d.id = f3.driver_id
          WHERE f3.vehicle_id = v.id AND f3.owner_id = v.owner_id AND f3.driver_id IS NOT NULL
          ORDER BY f3.recorded_at DESC
          LIMIT 1
        ) AS last_driver_name,
        COALESCE(ea.total_expense_cost, 0.0) AS total_expense_cost,
        COALESCE(ra.active_count, 0) AS active_reminder_count,
        COALESCE(ra.date_overdue_count, 0) AS date_overdue_count,
        ra.min_target_km AS min_target_km
      FROM vehicles v
      LEFT JOIN (
        SELECT
          vehicle_id,
          COUNT(*) AS entry_count,
          MIN(odometer_km) AS min_km,
          MAX(odometer_km) AS max_km,
          SUM(liters) AS total_liters,
          SUM(total_cost) AS total_fuel_cost,
          MAX(recorded_at) AS last_recorded_at
        FROM fuel_entries
        WHERE owner_id = ?
        GROUP BY vehicle_id
      ) fa ON fa.vehicle_id = v.id
      LEFT JOIN (
        SELECT
          vehicle_id,
          SUM(amount) AS total_expense_cost
        FROM vehicle_expenses
        WHERE owner_id = ?
        GROUP BY vehicle_id
      ) ea ON ea.vehicle_id = v.id
      LEFT JOIN (
        SELECT
          vehicle_id,
          COUNT(*) AS active_count,
          SUM(CASE WHEN target_date IS NOT NULL AND target_date < ? THEN 1 ELSE 0 END) AS date_overdue_count,
          MIN(target_km) AS min_target_km
        FROM service_reminders
        WHERE owner_id = ? AND is_completed = 0
        GROUP BY vehicle_id
      ) ra ON ra.vehicle_id = v.id
      WHERE v.owner_id = ?
      ORDER BY v.created_at ASC
      ''',
      <Object?>[ownerId, ownerId, nowIso, ownerId, ownerId],
    );

    final List<VehicleFleetMetric> metrics = rows
        .map((Map<String, Object?> row) {
          final Vehicle vehicle = Vehicle.fromMap(row);
          final int entryCount = (row['entry_count'] as num?)?.toInt() ?? 0;
          final int? minKm = (row['min_km'] as num?)?.toInt();
          final int? maxKm = (row['max_km'] as num?)?.toInt();
          final int? prevKm = (row['prev_km'] as num?)?.toInt();
          final double totalLiters =
              (row['total_liters'] as num?)?.toDouble() ?? 0.0;
          final double firstLiters =
              (row['first_liters'] as num?)?.toDouble() ?? 0.0;
          final double totalFuelCost =
              (row['total_fuel_cost'] as num?)?.toDouble() ?? 0.0;
          final double totalExpenseCost =
              (row['total_expense_cost'] as num?)?.toDouble() ?? 0.0;
          final int activeReminders =
              (row['active_reminder_count'] as num?)?.toInt() ?? 0;
          final int dateOverdue =
              (row['date_overdue_count'] as num?)?.toInt() ?? 0;
          final int? minTargetKm = (row['min_target_km'] as num?)?.toInt();

          final int latestKm = maxKm ?? vehicle.initialKm;
          final int? lastDelta =
              (maxKm != null && prevKm != null && maxKm > prevKm)
              ? (maxKm - prevKm)
              : null;
          final int totalDistance =
              (entryCount >= 2 &&
                  maxKm != null &&
                  minKm != null &&
                  maxKm > minKm)
              ? (maxKm - minKm)
              : 0;
          final double consumedAfterBaseline = entryCount >= 2
              ? (totalLiters - firstLiters)
              : 0.0;
          final double? avgCons =
              (totalDistance > 0 && consumedAfterBaseline > 0)
              ? (consumedAfterBaseline / totalDistance) * 100
              : null;

          final int kmOverdue = (minTargetKm != null && latestKm >= minTargetKm)
              ? 1
              : 0;
          final String? lastRecRaw = row['last_recorded_at'] as String?;

          return VehicleFleetMetric(
            vehicle: vehicle,
            entryCount: entryCount,
            latestOdometerKm: latestKm,
            lastDistanceDeltaKm: lastDelta,
            totalDistanceKm: totalDistance,
            totalLiters: totalLiters,
            totalFuelCost: totalFuelCost,
            totalExpenseCost: totalExpenseCost,
            averageConsumptionPer100Km: avgCons,
            lastDriverName: row['last_driver_name'] as String?,
            lastRecordedAt: lastRecRaw != null
                ? DateTime.tryParse(lastRecRaw)
                : null,
            activeReminderCount: activeReminders,
            overdueReminderCount: dateOverdue + kmOverdue,
          );
        })
        .toList(growable: false);

    return FleetOverviewSummary(vehicleMetrics: metrics);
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
        'Depo kapasitesi 5,00 ile 2.000,00 arasında olmalıdır.',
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

    if (config.mode == DataBackendMode.remoteApi) {
      await _remote.putJson(
        '/vehicles/$vehicleId',
        token: await _jwt(),
        body: <String, Object?>{
          'name': cleanName,
          'plate': cleanPlate,
          'fuelType': fuelType.code,
          'initialKm': initialKm,
          'tankCapacityLiters': tankCapacityLiters,
        },
      );
      return;
    }

    final Database db = await database.database;
    final List<Map<String, Object?>> first = await db.rawQuery(
      'SELECT MIN(odometer_km) AS km FROM fuel_entries WHERE vehicle_id = ? AND owner_id = ?',
      <Object?>[vehicleId, ownerId],
    );
    final Object? firstKm = first.isEmpty ? null : first.first['km'];
    if (firstKm is num && initialKm > firstKm) {
      throw const AppException(
        'Başlangıç kilometresi ilk yakıt kaydının kilometresinden büyük olamaz.',
      );
    }
    final int changed = await db.update(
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
    if (changed == 0) throw const AppException('Araç bulunamadı.');
  }

  @override
  Future<void> deleteVehicle({
    required String ownerId,
    required String vehicleId,
  }) async {
    if (config.mode == DataBackendMode.remoteApi) {
      await _remote.deleteJson('/vehicles/$vehicleId', token: await _jwt());
      return;
    }
    final Database db = await database.database;
    final List<Map<String, Object?>> fuelImages = await db.query(
      'fuel_entries',
      columns: <String>['odometer_image_path'],
      where: 'vehicle_id = ? AND owner_id = ?',
      whereArgs: <Object?>[vehicleId, ownerId],
    );
    final List<Map<String, Object?>> receiptImages = await db.query(
      'vehicle_expenses',
      columns: <String>['receipt_image_path'],
      where: 'vehicle_id = ? AND owner_id = ?',
      whereArgs: <Object?>[vehicleId, ownerId],
    );
    _deleteEvidenceFiles(<Object?>[
      ...fuelImages.map((Map<String, Object?> r) => r['odometer_image_path']),
      ...receiptImages.map((Map<String, Object?> r) => r['receipt_image_path']),
    ]);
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
      throw const AppException(
        'Şoför adı 2 ile 80 karakter arasında olmalıdır.',
      );
    }
    final String? cleanPhone = (phone != null && phone.trim().isNotEmpty)
        ? phone.trim()
        : null;
    final String? cleanNote = (note != null && note.trim().isNotEmpty)
        ? note.trim()
        : null;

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
      final List<Object?> raw = await _getAllPages(
        '/fuel-entries',
        'entries',
        <String, String>{'vehicleId': vehicleId},
      );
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
    final String driverClause = (driverId != null && driverId.isNotEmpty)
        ? 'AND f.driver_id = ?'
        : '';
    final List<Object?> args = <Object?>[
      ownerId,
      vehicleId,
      if (driverId != null && driverId.isNotEmpty) driverId,
    ];

    final List<Map<String, Object?>> rows = await db.rawQuery('''
      SELECT f.*, d.full_name AS driver_name
      FROM fuel_entries f
      LEFT JOIN drivers d ON d.id = f.driver_id
      WHERE f.owner_id = ? AND f.vehicle_id = ? $driverClause
      ORDER BY f.recorded_at ASC, f.odometer_km ASC
      ''', args);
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
    bool isReserveLightOn = false,
    bool isUttsVerified = false,
    DrivingCondition drivingCondition = DrivingCondition.mixed,
    DateTime? imageCapturedAt,
    String? fuelSubType,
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
    final String? cleanNotes = (notes != null && notes.trim().isNotEmpty)
        ? notes.trim()
        : null;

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
          'isReserveLightOn': isReserveLightOn,
          'isUttsVerified': isUttsVerified,
          'drivingCondition': drivingCondition.code,
          'imageCapturedAt': imageCapturedAt?.toIso8601String(),
          'fuelSubType': fuelSubType,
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
        isReserveLightOn: isReserveLightOn,
        isUttsVerified: isUttsVerified,
        drivingCondition: drivingCondition,
        imageCapturedAt: imageCapturedAt,
        fuelSubType: fuelSubType,
        stationName: cleanStation,
        notes: cleanNotes,
        odometerImagePath: odometerImagePath,
        recordedAt: recordedAt,
        createdAt: DateTime.now(),
      );
    }

    final Database db = await database.database;
    await _validateChronologicalKm(
      db: db,
      ownerId: ownerId,
      vehicleId: vehicleId,
      isoDate: isoDate,
      odometerKm: odometerKm,
      liters: liters,
      pricePerLiter: pricePerLiter,
      totalCost: totalCost,
    );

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
      'is_reserve_light': isReserveLightOn ? 1 : 0,
      'is_utts_verified': isUttsVerified ? 1 : 0,
      'driving_condition': drivingCondition.code,
      'image_captured_at': imageCapturedAt?.toIso8601String(),
      'fuel_sub_type': fuelSubType,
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
      isReserveLightOn: isReserveLightOn,
      isUttsVerified: isUttsVerified,
      drivingCondition: drivingCondition,
      imageCapturedAt: imageCapturedAt,
      fuelSubType: fuelSubType,
      stationName: cleanStation,
      notes: cleanNotes,
      odometerImagePath: odometerImagePath,
      recordedAt: recordedAt,
      createdAt: now,
    );
  }

  @override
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
  }) async {
    final String isoDate = recordedAt.toIso8601String();
    final String? cleanStation =
        (stationName != null && stationName.trim().isNotEmpty)
        ? stationName.trim()
        : null;
    final String? cleanNotes = (notes != null && notes.trim().isNotEmpty)
        ? notes.trim()
        : null;

    if (config.mode == DataBackendMode.remoteApi) {
      await _remote.putJson(
        '/fuel-entries/$entryId',
        token: await _jwt(),
        body: <String, Object?>{
          'driverId': driverId,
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
          'stationName': cleanStation,
          'notes': cleanNotes,
          'recordedAt': isoDate,
        },
      );
      return;
    }

    final Database db = await database.database;
    await _validateChronologicalKm(
      db: db,
      ownerId: ownerId,
      vehicleId: vehicleId,
      isoDate: isoDate,
      odometerKm: odometerKm,
      liters: liters,
      pricePerLiter: pricePerLiter,
      totalCost: totalCost,
      excludeEntryId: entryId,
    );

    await db.update(
      'fuel_entries',
      <String, Object?>{
        'driver_id': driverId,
        'odometer_km': odometerKm,
        'liters': liters,
        'price_per_liter': pricePerLiter,
        'total_cost': totalCost,
        'is_full_tank': isFullTank ? 1 : 0,
        'is_reserve_light': isReserveLightOn ? 1 : 0,
        'is_utts_verified': isUttsVerified ? 1 : 0,
        'driving_condition': drivingCondition.code,
        'image_captured_at': imageCapturedAt?.toIso8601String(),
        'fuel_sub_type': fuelSubType,
        'station_name': cleanStation,
        'notes': cleanNotes,
        'odometer_image_path': odometerImagePath,
        'recorded_at': isoDate,
      },
      where: 'id = ? AND owner_id = ?',
      whereArgs: <Object?>[entryId, ownerId],
    );
  }

  Future<void> _validateChronologicalKm({
    required Database db,
    required String ownerId,
    required String vehicleId,
    required String isoDate,
    required int odometerKm,
    required double liters,
    required double pricePerLiter,
    required double totalCost,
    String? excludeEntryId,
  }) async {
    final String excludeClause = excludeEntryId != null ? 'AND id != ?' : '';

    final List<Map<String, Object?>> prevRows = await db.query(
      'fuel_entries',
      columns: <String>['odometer_km'],
      where:
          'owner_id = ? AND vehicle_id = ? AND recorded_at <= ? $excludeClause',
      whereArgs: <Object?>[ownerId, vehicleId, isoDate, ?excludeEntryId],
      orderBy: 'recorded_at DESC, odometer_km DESC',
      limit: 1,
    );
    final int? prevKm = prevRows.isNotEmpty
        ? (prevRows.first['odometer_km']! as num).toInt()
        : null;

    final List<Map<String, Object?>> nextRows = await db.query(
      'fuel_entries',
      columns: <String>['odometer_km'],
      where:
          'owner_id = ? AND vehicle_id = ? AND recorded_at > ? $excludeClause',
      whereArgs: <Object?>[ownerId, vehicleId, isoDate, ?excludeEntryId],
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
    final List<Map<String, Object?>> rows = await db.query(
      'fuel_entries',
      columns: <String>['odometer_image_path'],
      where: 'id = ? AND owner_id = ?',
      whereArgs: <Object?>[entryId, ownerId],
    );
    await db.delete(
      'fuel_entries',
      where: 'id = ? AND owner_id = ?',
      whereArgs: <Object?>[entryId, ownerId],
    );
    _deleteEvidenceFiles(
      rows.map((Map<String, Object?> r) => r['odometer_image_path']),
    );
  }

  /// KVKK: kayıt silinince maskelenmiş kanıt fotoğrafı da cihazdan silinir.
  /// Yalnızca uygulamanın kendi `masked_evidence` klasöründeki dosyalar silinir.
  static void _deleteEvidenceFiles(Iterable<Object?> paths) {
    for (final Object? raw in paths) {
      if (raw is! String || raw.isEmpty) continue;
      final String normalized = raw.replaceAll('\\', '/');
      if (!normalized.contains('/masked_evidence/') ||
          normalized.contains('..')) {
        continue;
      }
      try {
        final File f = File(raw);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {
        // Silinemeyen dosya kaydın silinmesini engellemez
      }
    }
  }

  @override
  Future<List<VehicleExpense>> listExpenses({
    required String ownerId,
    required String vehicleId,
  }) async {
    if (config.mode == DataBackendMode.remoteApi) {
      final List<Object?> raw = await _getAllPages(
        '/expenses',
        'expenses',
        <String, String>{'vehicleId': vehicleId},
      );
      return raw
          .whereType<Map<String, Object?>>()
          .map(VehicleExpense.fromMap)
          .toList(growable: false);
    }

    final Database db = await database.database;
    final List<Map<String, Object?>> rows = await db.query(
      'vehicle_expenses',
      where: 'owner_id = ? AND vehicle_id = ?',
      whereArgs: <Object?>[ownerId, vehicleId],
      orderBy: 'recorded_at DESC',
    );
    return rows.map(VehicleExpense.fromMap).toList(growable: false);
  }

  @override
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
  }) async {
    final String cleanTitle = title.trim().isEmpty
        ? category.label
        : title.trim();
    if (amount < 1.0 || amount > 10000000.0) {
      throw const AppException(
        'Masraf tutarı 1,00 ₺ ile 10.000.000,00 ₺ arasında olmalıdır.',
      );
    }
    final String? cleanNotes = (notes != null && notes.trim().isNotEmpty)
        ? notes.trim()
        : null;

    if (config.mode == DataBackendMode.remoteApi) {
      final Map<String, Object?> res = await _remote.postJson(
        '/expenses',
        token: await _jwt(),
        body: <String, Object?>{
          'vehicleId': vehicleId,
          'category': category.code,
          'title': cleanTitle,
          'amount': amount,
          'odometerKm': odometerKm,
          'notes': cleanNotes,
          'recordedAt': recordedAt.toIso8601String(),
        },
      );
      return VehicleExpense(
        id: res['id']! as String,
        vehicleId: vehicleId,
        ownerId: ownerId,
        category: category,
        title: cleanTitle,
        amount: amount,
        odometerKm: odometerKm,
        notes: cleanNotes,
        receiptImagePath: receiptImagePath,
        recordedAt: recordedAt,
        createdAt: DateTime.now(),
      );
    }

    final Database db = await database.database;
    final String id = _uuid.v4();
    final DateTime now = DateTime.now();

    await db.insert('vehicle_expenses', <String, Object?>{
      'id': id,
      'vehicle_id': vehicleId,
      'owner_id': ownerId,
      'category': category.code,
      'title': cleanTitle,
      'amount': amount,
      'odometer_km': odometerKm,
      'notes': cleanNotes,
      'receipt_image_path': receiptImagePath,
      'recorded_at': recordedAt.toIso8601String(),
      'created_at': now.toIso8601String(),
    });

    return VehicleExpense(
      id: id,
      vehicleId: vehicleId,
      ownerId: ownerId,
      category: category,
      title: cleanTitle,
      amount: amount,
      odometerKm: odometerKm,
      notes: cleanNotes,
      receiptImagePath: receiptImagePath,
      recordedAt: recordedAt,
      createdAt: now,
    );
  }

  @override
  Future<void> updateExpense({
    required String ownerId,
    required String expenseId,
    required ExpenseCategory category,
    required String title,
    required double amount,
    required DateTime recordedAt,
    int? odometerKm,
    String? notes,
  }) async {
    final String cleanTitle = title.trim().isEmpty
        ? category.label
        : title.trim();
    if (amount < 1.0 || amount > 10000000.0) {
      throw const AppException(
        'Masraf tutarı 1,00 ₺ ile 10.000.000,00 ₺ arasında olmalıdır.',
      );
    }
    if (recordedAt.isAfter(DateTime.now().add(const Duration(hours: 24)))) {
      throw const AppException('Masraf tarihi gelecekte olamaz.');
    }
    final String? cleanNotes = (notes != null && notes.trim().isNotEmpty)
        ? notes.trim()
        : null;

    if (config.mode == DataBackendMode.remoteApi) {
      await _remote.putJson(
        '/expenses/$expenseId',
        token: await _jwt(),
        body: <String, Object?>{
          'category': category.code,
          'title': cleanTitle,
          'amount': amount,
          'odometerKm': odometerKm,
          'notes': cleanNotes,
          'recordedAt': recordedAt.toIso8601String(),
        },
      );
      return;
    }

    final Database db = await database.database;
    final int changed = await db.update(
      'vehicle_expenses',
      <String, Object?>{
        'category': category.code,
        'title': cleanTitle,
        'amount': amount,
        'odometer_km': odometerKm,
        'notes': cleanNotes,
        'recorded_at': recordedAt.toIso8601String(),
      },
      where: 'id = ? AND owner_id = ?',
      whereArgs: <Object?>[expenseId, ownerId],
    );
    if (changed == 0) throw const AppException('Masraf bulunamadı.');
  }

  @override
  Future<void> deleteExpense({
    required String ownerId,
    required String expenseId,
  }) async {
    if (config.mode == DataBackendMode.remoteApi) {
      await _remote.deleteJson('/expenses/$expenseId', token: await _jwt());
      return;
    }

    final Database db = await database.database;
    final List<Map<String, Object?>> rows = await db.query(
      'vehicle_expenses',
      columns: <String>['receipt_image_path'],
      where: 'id = ? AND owner_id = ?',
      whereArgs: <Object?>[expenseId, ownerId],
    );
    await db.delete(
      'vehicle_expenses',
      where: 'id = ? AND owner_id = ?',
      whereArgs: <Object?>[expenseId, ownerId],
    );
    _deleteEvidenceFiles(
      rows.map((Map<String, Object?> r) => r['receipt_image_path']),
    );
  }

  @override
  Future<List<ServiceReminder>> listReminders({
    required String ownerId,
    required String vehicleId,
  }) async {
    if (config.mode == DataBackendMode.remoteApi) {
      final Map<String, Object?> res = await _remote.getJson(
        '/reminders',
        token: await _jwt(),
        query: <String, String>{'vehicleId': vehicleId},
      );
      final List<Object?> raw =
          (res['reminders'] as List<Object?>?) ?? const <Object?>[];
      return raw
          .whereType<Map<String, Object?>>()
          .map(ServiceReminder.fromMap)
          .toList(growable: false);
    }

    final Database db = await database.database;
    final List<Map<String, Object?>> rows = await db.query(
      'service_reminders',
      where: 'owner_id = ? AND vehicle_id = ?',
      whereArgs: <Object?>[ownerId, vehicleId],
      orderBy: 'is_completed ASC, created_at DESC',
    );
    return rows.map(ServiceReminder.fromMap).toList(growable: false);
  }

  @override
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
  }) async {
    final String cleanTitle = title.trim().isEmpty ? type.label : title.trim();
    if (targetKm == null && targetDate == null) {
      throw const AppException(
        'En az bir hedef kilometre veya hedef tarih belirlemelisiniz.',
      );
    }
    final String? cleanNotes = (notes != null && notes.trim().isNotEmpty)
        ? notes.trim()
        : null;

    if (config.mode == DataBackendMode.remoteApi) {
      final Map<String, Object?> res = await _remote.postJson(
        '/reminders',
        token: await _jwt(),
        body: <String, Object?>{
          'vehicleId': vehicleId,
          'type': type.code,
          'title': cleanTitle,
          'targetKm': targetKm,
          'targetDate': targetDate?.toIso8601String(),
          'intervalKm': intervalKm,
          'intervalMonths': intervalMonths,
          'notes': cleanNotes,
        },
      );
      return ServiceReminder(
        id: res['id']! as String,
        vehicleId: vehicleId,
        ownerId: ownerId,
        type: type,
        title: cleanTitle,
        targetKm: targetKm,
        targetDate: targetDate,
        intervalKm: intervalKm,
        intervalMonths: intervalMonths,
        isCompleted: false,
        notes: cleanNotes,
        createdAt: DateTime.now(),
      );
    }

    final Database db = await database.database;
    final String id = _uuid.v4();
    final DateTime now = DateTime.now();

    await db.insert('service_reminders', <String, Object?>{
      'id': id,
      'vehicle_id': vehicleId,
      'owner_id': ownerId,
      'type': type.code,
      'title': cleanTitle,
      'target_km': targetKm,
      'target_date': targetDate?.toIso8601String(),
      'interval_km': intervalKm,
      'interval_months': intervalMonths,
      'is_completed': 0,
      'notes': cleanNotes,
      'created_at': now.toIso8601String(),
    });

    return ServiceReminder(
      id: id,
      vehicleId: vehicleId,
      ownerId: ownerId,
      type: type,
      title: cleanTitle,
      targetKm: targetKm,
      targetDate: targetDate,
      intervalKm: intervalKm,
      intervalMonths: intervalMonths,
      isCompleted: false,
      notes: cleanNotes,
      createdAt: now,
    );
  }

  @override
  Future<void> completeOrAdvanceReminder({
    required String ownerId,
    required ServiceReminder reminder,
    required int currentOdometerKm,
  }) async {
    final ReminderAdvance next = ReminderAdvance.compute(
      reminder: reminder,
      currentOdometerKm: currentOdometerKm,
      now: DateTime.now(),
    );

    if (config.mode == DataBackendMode.remoteApi) {
      await _remote.putJson(
        '/reminders/${reminder.id}',
        token: await _jwt(),
        body: <String, Object?>{
          'targetKm': next.targetKm,
          'targetDate': next.targetDate?.toIso8601String(),
          'isCompleted': next.isCompleted,
        },
      );
      return;
    }

    final Database db = await database.database;
    await db.update(
      'service_reminders',
      <String, Object?>{
        'target_km': next.targetKm,
        'target_date': next.targetDate?.toIso8601String(),
        'is_completed': next.isCompleted ? 1 : 0,
      },
      where: 'id = ? AND owner_id = ?',
      whereArgs: <Object?>[reminder.id, ownerId],
    );
  }

  @override
  Future<void> deleteReminder({
    required String ownerId,
    required String reminderId,
  }) async {
    if (config.mode == DataBackendMode.remoteApi) {
      await _remote.deleteJson('/reminders/$reminderId', token: await _jwt());
      return;
    }

    final Database db = await database.database;
    await db.delete(
      'service_reminders',
      where: 'id = ? AND owner_id = ?',
      whereArgs: <Object?>[reminderId, ownerId],
    );
  }

  @override
  Future<VehicleGloveboxProfile?> getGloveboxProfile({
    required String ownerId,
    required String vehicleId,
  }) async {
    final Database db = await database.database;
    final List<Map<String, Object?>> rows = await db.query(
      'vehicle_glovebox_profiles',
      where: 'vehicle_id = ? AND owner_id = ?',
      whereArgs: <Object?>[vehicleId, ownerId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return VehicleGloveboxProfile.fromMap(rows.first);
  }

  @override
  Future<void> saveGloveboxProfile(VehicleGloveboxProfile profile) async {
    final Database db = await database.database;
    await db.insert(
      'vehicle_glovebox_profiles',
      profile.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
