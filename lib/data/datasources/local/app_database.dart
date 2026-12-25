import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase({this.factory, this.customPath});

  final DatabaseFactory? factory;
  final String? customPath;
  Database? _db;

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) {
      return _db!;
    }
    final DatabaseFactory activeFactory = factory ?? databaseFactory;
    final String path =
        customPath ??
        p.join(await activeFactory.getDatabasesPath(), 'yakit_takip_v1.db');

    _db = await activeFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 6,
        onConfigure: (Database db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onOpen: (Database db) async {
          await db.execute('''
            CREATE INDEX IF NOT EXISTS idx_vehicles_owner_created
              ON vehicles(owner_id, created_at ASC)
          ''');
          await db.execute('''
            CREATE INDEX IF NOT EXISTS idx_fuel_entries_owner_vehicle_time
              ON fuel_entries(owner_id, vehicle_id, recorded_at DESC, odometer_km DESC)
          ''');
          await db.execute('''
            CREATE INDEX IF NOT EXISTS idx_reminders_owner_vehicle_active
              ON service_reminders(owner_id, vehicle_id, is_completed)
          ''');
        },
        onCreate: (Database db, int version) async {
          await _createV1Tables(db);
          await _applyV2Schema(db, isFreshCreate: true);
          await _applyV3Schema(db);
          await _applyV4Schema(db);
          await _applyV5Schema(db);
          await _applyV6Schema(db);
        },
        onUpgrade: (Database db, int oldVersion, int newVersion) async {
          if (oldVersion < 2) {
            await _applyV2Schema(db, isFreshCreate: false);
          }
          if (oldVersion < 3) {
            await _applyV3Schema(db);
          }
          if (oldVersion < 4) {
            await _applyV4Schema(db);
          }
          if (oldVersion < 5) {
            await _applyV5Schema(db);
          }
          if (oldVersion < 6) {
            await _applyV6Schema(db);
          }
        },
      ),
    );
    return _db!;
  }

  Future<void> _createV1Tables(Database db) async {
    await db.execute('''
      CREATE TABLE users (
        id TEXT PRIMARY KEY,
        full_name TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL,
        recovery_hash TEXT NOT NULL,
        failed_attempts INTEGER NOT NULL DEFAULT 0,
        locked_until TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE vehicles (
        id TEXT PRIMARY KEY,
        owner_id TEXT NOT NULL,
        name TEXT NOT NULL,
        plate TEXT NOT NULL,
        fuel_type TEXT NOT NULL,
        initial_km INTEGER NOT NULL,
        tank_capacity_liters REAL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE drivers (
        id TEXT PRIMARY KEY,
        owner_id TEXT NOT NULL,
        full_name TEXT NOT NULL,
        phone TEXT,
        note TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE fuel_entries (
        id TEXT PRIMARY KEY,
        vehicle_id TEXT NOT NULL,
        owner_id TEXT NOT NULL,
        driver_id TEXT,
        odometer_km INTEGER NOT NULL,
        liters REAL NOT NULL,
        price_per_liter REAL NOT NULL,
        total_cost REAL NOT NULL,
        is_full_tank INTEGER NOT NULL DEFAULT 1,
        fuel_sub_type TEXT,
        station_name TEXT,
        notes TEXT,
        odometer_image_path TEXT,
        recorded_at TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE,
        FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (driver_id) REFERENCES drivers(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_fuel_entries_vehicle_time
        ON fuel_entries(vehicle_id, recorded_at ASC)
    ''');
  }

  Future<void> _applyV2Schema(
    Database db, {
    required bool isFreshCreate,
  }) async {
    if (!isFreshCreate) {
      await db.execute(
        'ALTER TABLE fuel_entries ADD COLUMN fuel_sub_type TEXT',
      );
    }

    await db.execute('''
      CREATE TABLE IF NOT EXISTS vehicle_expenses (
        id TEXT PRIMARY KEY,
        vehicle_id TEXT NOT NULL,
        owner_id TEXT NOT NULL,
        category TEXT NOT NULL,
        title TEXT NOT NULL,
        amount REAL NOT NULL,
        odometer_km INTEGER,
        notes TEXT,
        receipt_image_path TEXT,
        recorded_at TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE,
        FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_vehicle_expenses_vehicle_time
        ON vehicle_expenses(vehicle_id, recorded_at DESC)
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS service_reminders (
        id TEXT PRIMARY KEY,
        vehicle_id TEXT NOT NULL,
        owner_id TEXT NOT NULL,
        type TEXT NOT NULL,
        title TEXT NOT NULL,
        target_km INTEGER,
        target_date TEXT,
        interval_km INTEGER,
        interval_months INTEGER,
        is_completed INTEGER NOT NULL DEFAULT 0,
        notes TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE,
        FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE CASCADE
      )
    ''');
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  Future<void> _applyV3Schema(Database db) async {
    await db.execute(
      'ALTER TABLE fuel_entries ADD COLUMN is_reserve_light INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute(
      'ALTER TABLE fuel_entries ADD COLUMN is_utts_verified INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute(
      "ALTER TABLE fuel_entries ADD COLUMN driving_condition TEXT NOT NULL DEFAULT 'mixed'",
    );
    await db.execute(
      'ALTER TABLE fuel_entries ADD COLUMN image_captured_at TEXT',
    );
  }

  Future<void> _applyV5Schema(Database db) =>
      db.execute('ALTER TABLE vehicles ADD COLUMN monthly_budget REAL');

  Future<void> _applyV6Schema(Database db) => db.execute(
    "ALTER TABLE vehicles ADD COLUMN vehicle_type TEXT NOT NULL DEFAULT 'car'",
  );

  Future<void> _applyV4Schema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vehicle_glovebox_profiles (
        vehicle_id TEXT PRIMARY KEY,
        owner_id TEXT NOT NULL,
        engine_oil_spec TEXT,
        oil_capacity_liters TEXT,
        tire_size_pressure TEXT,
        active_tire_season TEXT NOT NULL DEFAULT 'summer',
        tire_mounted_at_km INTEGER,
        battery_install_date TEXT,
        insurance_policy_no TEXT,
        kasko_policy_no TEXT,
        roadside_phone TEXT,
        part_codes_notes TEXT,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE,
        FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE CASCADE
      )
    ''');
  }
}
