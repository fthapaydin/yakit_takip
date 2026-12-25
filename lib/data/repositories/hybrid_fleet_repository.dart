import 'dart:convert';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/l10n/l10n.dart';
import '../../core/config/app_config.dart';
import '../../core/validators/app_validators.dart';
import '../../core/validators/record_rules.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/entities/expense_and_reminder.dart';
import '../../domain/entities/fleet_overview.dart';
import '../../domain/entities/fuel_entry.dart';
import '../../domain/services/filled_stops.dart';
import '../../domain/entities/glovebox_profile.dart';
import '../../domain/entities/photo_ref.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/repositories/fleet_repository.dart';
import '../datasources/local/app_database.dart';
import '../datasources/local/secure_session_vault.dart';
import '../datasources/remote/remote_api_client.dart';
import '../services/photo_store.dart';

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

  /// Bu cihazdaki fotoğrafın sunucuya gidecek hali.
  static Future<String?> _photoBase64(String? ref) async {
    final List<int>? bytes = await PhotoStore.read(ref);
    return bytes == null ? null : base64Encode(bytes);
  }

  @override
  Future<Uint8List?> loadPhoto(String ref) async {
    final String? path = PhotoRef.serverPath(ref);
    if (path == null) return PhotoStore.read(ref);
    final Map<String, Object?> res = await _remote.getJson(
      path,
      token: await _jwt(),
    );
    return base64Decode(res['imageBase64']! as String);
  }

  /// Telefon ile sunucunun saat dilimi farklı olabilir: istekte tarih UTC gider.
  static String? _utc(DateTime? d) => d?.toUtc().toIso8601String();

  /// Hesap sınırı (spec 20 §3); sunucu modunda sunucu denetler.
  Future<void> _assertRoom(
    Database db,
    String kind,
    String table,
    String ownerId,
  ) async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM $table WHERE owner_id = ?',
      <Object?>[ownerId],
    );
    RecordRules.checkCount(kind, (rows.first['n']! as num).toInt());
  }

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
        metrics.add(
          VehicleFleetMetric.from(
            v,
            entries: entries,
            expenses: expenses,
            reminders: await listReminders(ownerId: ownerId, vehicleId: v.id),
          ),
        );
      }
      return FleetOverviewSummary(vehicleMetrics: metrics);
    }

    // Araç başına sorgu açılmaz: kayıtlar bir kez okunur, hesap ekranlardakiyle
    // aynı motordan geçer.
    final Database db = await database.database;
    Future<Map<String, List<Map<String, Object?>>>> byVehicle(
      String sql,
    ) async {
      final Map<String, List<Map<String, Object?>>> out =
          <String, List<Map<String, Object?>>>{};
      for (final Map<String, Object?> row in await db.rawQuery(sql, <Object?>[
        ownerId,
      ])) {
        out
            .putIfAbsent(
              row['vehicle_id']! as String,
              () => <Map<String, Object?>>[],
            )
            .add(row);
      }
      return out;
    }

    final Map<String, List<Map<String, Object?>>> fuel = await byVehicle(
      'SELECT f.*, d.full_name AS driver_name FROM fuel_entries f '
      'LEFT JOIN drivers d ON d.id = f.driver_id WHERE f.owner_id = ?',
    );
    final Map<String, List<Map<String, Object?>>> spent = await byVehicle(
      'SELECT * FROM vehicle_expenses WHERE owner_id = ?',
    );
    final Map<String, List<Map<String, Object?>>> due = await byVehicle(
      'SELECT * FROM service_reminders WHERE owner_id = ?',
    );
    const List<Map<String, Object?>> none = <Map<String, Object?>>[];
    return FleetOverviewSummary(
      vehicleMetrics: <VehicleFleetMetric>[
        for (final Vehicle v in await listVehicles(ownerId))
          VehicleFleetMetric.from(
            v,
            entries: (fuel[v.id] ?? none).map(FuelEntry.fromMap).toList(),
            expenses: (spent[v.id] ?? none)
                .map(VehicleExpense.fromMap)
                .toList(),
            reminders: (due[v.id] ?? none)
                .map(ServiceReminder.fromMap)
                .toList(),
          ),
      ],
    );
  }

  @override
  Future<Vehicle> createVehicle({
    required String ownerId,
    required String name,
    required String plate,
    required FuelType fuelType,
    required int initialKm,
    VehicleKind kind = VehicleKind.car,
    double? tankCapacityLiters,
    double? monthlyBudget,
  }) async {
    final Map<String, Object?> body = RecordRules.check(
      'vehicle',
      <String, Object?>{
        'name': name,
        'plate': plate,
        'vehicleType': kind.code,
        'fuelType': fuelType.code,
        'initialKm': initialKm,
        'tankCapacityLiters': tankCapacityLiters,
        'monthlyBudget': monthlyBudget,
      },
    );
    final String cleanName = body['name']! as String;
    final String cleanPlate = body['plate']! as String;

    if (config.mode == DataBackendMode.remoteApi) {
      final Map<String, Object?> res = await _remote.postJson(
        '/vehicles',
        token: await _jwt(),
        body: body,
      );
      return Vehicle.fromMap(res['vehicle']! as Map<String, Object?>);
    }

    final Database db = await database.database;
    final String id = _uuid.v4();
    final DateTime now = DateTime.now();

    await _assertRoom(db, 'vehicles', 'vehicles', ownerId);
    await db.insert('vehicles', <String, Object?>{
      'id': id,
      'owner_id': ownerId,
      'name': cleanName,
      'plate': cleanPlate,
      'vehicle_type': kind.code,
      'fuel_type': fuelType.code,
      'initial_km': initialKm,
      'tank_capacity_liters': tankCapacityLiters,
      'monthly_budget': monthlyBudget,
      'created_at': now.toIso8601String(),
    });

    return Vehicle(
      id: id,
      ownerId: ownerId,
      name: cleanName,
      plate: cleanPlate,
      kind: kind,
      fuelType: fuelType,
      initialKm: initialKm,
      tankCapacityLiters: tankCapacityLiters,
      monthlyBudget: monthlyBudget,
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
    VehicleKind? kind,
    double? tankCapacityLiters,
    double? monthlyBudget,
  }) async {
    final Map<String, Object?> body = RecordRules.check(
      'vehicle',
      <String, Object?>{
        'name': name,
        'plate': plate,
        'vehicleType': ?kind?.code,
        'fuelType': fuelType.code,
        'initialKm': initialKm,
        'tankCapacityLiters': tankCapacityLiters,
        'monthlyBudget': monthlyBudget,
      },
    );
    final String cleanName = body['name']! as String;
    final String cleanPlate = body['plate']! as String;

    if (config.mode == DataBackendMode.remoteApi) {
      await _remote.putJson(
        '/vehicles/$vehicleId',
        token: await _jwt(),
        body: body,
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
      throw AppException(
        tr(
          'Başlangıç kilometresi ilk yakıt kaydının kilometresinden büyük olamaz.',
        ),
      );
    }
    final int changed = await db.update(
      'vehicles',
      <String, Object?>{
        'name': cleanName,
        'plate': cleanPlate,
        'vehicle_type': ?kind?.code,
        'fuel_type': fuelType.code,
        'initial_km': initialKm,
        'tank_capacity_liters': tankCapacityLiters,
        'monthly_budget': monthlyBudget,
      },
      where: 'id = ? AND owner_id = ?',
      whereArgs: <Object?>[vehicleId, ownerId],
    );
    if (changed == 0) throw AppException(tr('Araç bulunamadı.'));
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
    await db.delete(
      'vehicles',
      where: 'id = ? AND owner_id = ?',
      whereArgs: <Object?>[vehicleId, ownerId],
    );
    <Object?>[
      ...fuelImages.map((Map<String, Object?> r) => r['odometer_image_path']),
      ...receiptImages.map((Map<String, Object?> r) => r['receipt_image_path']),
    ].forEach(PhotoStore.delete);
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
    final Map<String, Object?> body = RecordRules.check(
      'driver',
      <String, Object?>{'fullName': fullName, 'phone': phone, 'note': note},
    );
    final String cleanName = body['fullName']! as String;
    final String? cleanPhone = body['phone'] as String?;
    final String? cleanNote = body['note'] as String?;

    if (config.mode == DataBackendMode.remoteApi) {
      final Map<String, Object?> res = await _remote.postJson(
        '/drivers',
        token: await _jwt(),
        body: body,
      );
      return Driver.fromMap(res['driver']! as Map<String, Object?>);
    }

    final Database db = await database.database;
    final String id = _uuid.v4();
    final DateTime now = DateTime.now();

    await _assertRoom(db, 'drivers', 'drivers', ownerId);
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
    final Map<String, Object?> body = RecordRules.check(
      'fuel',
      <String, Object?>{
        'driverId': driverId,
        'odometerKm': odometerKm,
        'liters': liters,
        'pricePerLiter': pricePerLiter,
        'totalCost': totalCost,
        'isFullTank': isFullTank,
        'isReserveLightOn': isReserveLightOn,
        'isUttsVerified': isUttsVerified,
        'drivingCondition': drivingCondition.code,
        'imageCapturedAt': _utc(imageCapturedAt),
        'fuelSubType': fuelSubType,
        'stationName': stationName,
        'notes': notes,
        'recordedAt': _utc(recordedAt),
      },
    );
    final String? cleanStation = body['stationName'] as String?;
    final String? cleanNotes = body['notes'] as String?;

    if (config.mode == DataBackendMode.remoteApi) {
      final String? imageBase64 = await _photoBase64(odometerImagePath);
      final Map<String, Object?> res = await _remote.postJson(
        '/fuel-entries',
        token: await _jwt(),
        body: <String, Object?>{
          ...body,
          'vehicleId': vehicleId,
          'odometerImageBase64': imageBase64,
        },
      );
      // Fotoğraf artık sunucudadır, cihazda ikinci kopyası kalmaz
      if (imageBase64 != null) PhotoStore.delete(odometerImagePath);
      final String id = res['id']! as String;
      return FuelEntry(
        id: id,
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
        odometerImagePath: imageBase64 == null ? null : PhotoRef.fuelEntry(id),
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
      fuelSubType: fuelSubType,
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

    await _assertRoom(db, 'fuelEntries', 'fuel_entries', ownerId);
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
    final Map<String, Object?> body = RecordRules.check(
      'fuel',
      <String, Object?>{
        'driverId': driverId,
        'odometerKm': odometerKm,
        'liters': liters,
        'pricePerLiter': pricePerLiter,
        'totalCost': totalCost,
        'isFullTank': isFullTank,
        'isReserveLightOn': isReserveLightOn,
        'isUttsVerified': isUttsVerified,
        'drivingCondition': drivingCondition.code,
        'imageCapturedAt': _utc(imageCapturedAt),
        'fuelSubType': fuelSubType,
        'stationName': stationName,
        'notes': notes,
        'recordedAt': _utc(recordedAt),
      },
    );
    final String? cleanStation = body['stationName'] as String?;
    final String? cleanNotes = body['notes'] as String?;

    if (config.mode == DataBackendMode.remoteApi) {
      final String? newPhoto = await _photoBase64(odometerImagePath);
      await _remote.putJson(
        '/fuel-entries/$entryId',
        token: await _jwt(),
        body: <String, Object?>{
          ...body,
          // Alan yoksa sunucudaki fotoğraf aynı kalır, null ise kaldırılır
          if (newPhoto != null)
            'odometerImageBase64': newPhoto
          else if (odometerImagePath == null)
            'odometerImageBase64': null,
        },
      );
      if (newPhoto != null) PhotoStore.delete(odometerImagePath);
      return;
    }

    final Database db = await database.database;
    await _validateChronologicalKm(
      db: db,
      ownerId: ownerId,
      vehicleId: vehicleId,
      isoDate: isoDate,
      odometerKm: odometerKm,
      fuelSubType: fuelSubType,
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
    required String? fuelSubType,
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

    final FilledStops stops = FilledStops(const <FuelEntry>[]);
    for (final Map<String, Object?> row in await db.query(
      'fuel_entries',
      columns: <String>['fuel_sub_type'],
      where:
          'owner_id = ? AND vehicle_id = ? AND odometer_km = ? $excludeClause',
      whereArgs: <Object?>[ownerId, vehicleId, odometerKm, ?excludeEntryId],
    )) {
      stops.add(odometerKm, row['fuel_sub_type'] as String?);
    }

    final FuelEntryValidationSummary check = AppValidators.validateFuelEntry(
      odometerKm: odometerKm,
      liters: liters,
      pricePerLiter: pricePerLiter,
      totalCost: totalCost,
      previousKm: prevKm,
      nextKm: nextKm,
      sameStop: stops.at(odometerKm, fuelSubType),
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
    rows
        .map((Map<String, Object?> r) => r['odometer_image_path'])
        .forEach(PhotoStore.delete);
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
    final Map<String, Object?> body = RecordRules.check(
      'expense',
      <String, Object?>{
        'category': category.code,
        'title': category.storedTitle(title),
        'amount': amount,
        'odometerKm': odometerKm,
        'notes': notes,
        'recordedAt': _utc(recordedAt),
      },
    );
    final String cleanTitle = body['title']! as String;
    final String? cleanNotes = body['notes'] as String?;

    if (config.mode == DataBackendMode.remoteApi) {
      final String? receiptBase64 = await _photoBase64(receiptImagePath);
      final Map<String, Object?> res = await _remote.postJson(
        '/expenses',
        token: await _jwt(),
        body: <String, Object?>{
          ...body,
          'vehicleId': vehicleId,
          'receiptImageBase64': receiptBase64,
        },
      );
      if (receiptBase64 != null) PhotoStore.delete(receiptImagePath);
      final String id = res['id']! as String;
      return VehicleExpense(
        id: id,
        vehicleId: vehicleId,
        ownerId: ownerId,
        category: category,
        title: cleanTitle,
        amount: amount,
        odometerKm: odometerKm,
        notes: cleanNotes,
        receiptImagePath: receiptBase64 == null ? null : PhotoRef.expense(id),
        recordedAt: recordedAt,
        createdAt: DateTime.now(),
      );
    }

    final Database db = await database.database;
    final String id = _uuid.v4();
    final DateTime now = DateTime.now();

    await _assertRoom(db, 'expenses', 'vehicle_expenses', ownerId);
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
    final Map<String, Object?> body = RecordRules.check(
      'expense',
      <String, Object?>{
        'category': category.code,
        'title': category.storedTitle(title),
        'amount': amount,
        'odometerKm': odometerKm,
        'notes': notes,
        'recordedAt': _utc(recordedAt),
      },
    );
    final String cleanTitle = body['title']! as String;
    final String? cleanNotes = body['notes'] as String?;

    if (config.mode == DataBackendMode.remoteApi) {
      await _remote.putJson(
        '/expenses/$expenseId',
        token: await _jwt(),
        body: body,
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
    if (changed == 0) throw AppException(tr('Masraf bulunamadı.'));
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
    rows
        .map((Map<String, Object?> r) => r['receipt_image_path'])
        .forEach(PhotoStore.delete);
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
    final Map<String, Object?> body = RecordRules.check(
      'reminder',
      <String, Object?>{
        'type': type.code,
        'title': type.storedTitle(title),
        'targetKm': targetKm,
        'targetDate': _utc(targetDate),
        'intervalKm': intervalKm,
        'intervalMonths': intervalMonths,
        'notes': notes,
      },
    );
    final String cleanTitle = body['title']! as String;
    final String? cleanNotes = body['notes'] as String?;

    if (config.mode == DataBackendMode.remoteApi) {
      final Map<String, Object?> res = await _remote.postJson(
        '/reminders',
        token: await _jwt(),
        body: <String, Object?>{...body, 'vehicleId': vehicleId},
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

    await _assertRoom(db, 'reminders', 'service_reminders', ownerId);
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
          'targetDate': _utc(next.targetDate),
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
    if (config.mode == DataBackendMode.remoteApi) {
      final Map<String, Object?> res = await _remote.getJson(
        '/vehicles/$vehicleId/glovebox',
        token: await _jwt(),
      );
      final Object? row = res['glovebox'];
      return row is Map<String, Object?>
          ? VehicleGloveboxProfile.fromMap(row)
          : null;
    }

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
    final Map<String, Object?> row = RecordRules.check(
      'glovebox',
      profile.toDbMap(),
    );
    if (config.mode == DataBackendMode.remoteApi) {
      await _remote.putJson(
        '/vehicles/${profile.vehicleId}/glovebox',
        token: await _jwt(),
        body: row,
      );
      return;
    }

    final Database db = await database.database;
    await db.insert(
      'vehicle_glovebox_profiles',
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
