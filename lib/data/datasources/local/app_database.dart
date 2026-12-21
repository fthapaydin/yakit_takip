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
    final String path = customPath ??
        p.join(await activeFactory.getDatabasesPath(), 'yakit_takip_v1.db');

    _db = await activeFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (Database db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (Database db, int version) async {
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
        },
      ),
    );
    return _db!;
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
