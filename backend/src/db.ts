import fs from 'node:fs';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';

export function openDatabase(dbFilePath: string): DatabaseSync {
  if (dbFilePath !== ':memory:') {
    const dir = path.dirname(dbFilePath);
    fs.mkdirSync(dir, { recursive: true });
  }

  const db = new DatabaseSync(dbFilePath);
  db.exec('PRAGMA journal_mode = WAL;');
  db.exec('PRAGMA foreign_keys = ON;');

  db.exec(`
    CREATE TABLE IF NOT EXISTS users (
      id TEXT PRIMARY KEY,
      full_name TEXT NOT NULL,
      email TEXT NOT NULL UNIQUE,
      password_hash TEXT NOT NULL,
      recovery_hash TEXT NOT NULL,
      failed_attempts INTEGER NOT NULL DEFAULT 0,
      locked_until TEXT,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS revoked_tokens (
      jti TEXT PRIMARY KEY,
      expires_at INTEGER NOT NULL
    );

    CREATE TABLE IF NOT EXISTS vehicles (
      id TEXT PRIMARY KEY,
      owner_id TEXT NOT NULL,
      name TEXT NOT NULL,
      plate TEXT NOT NULL,
      fuel_type TEXT NOT NULL,
      initial_km INTEGER NOT NULL,
      tank_capacity_liters REAL,
      created_at TEXT NOT NULL,
      FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE CASCADE
    );

    CREATE TABLE IF NOT EXISTS drivers (
      id TEXT PRIMARY KEY,
      owner_id TEXT NOT NULL,
      full_name TEXT NOT NULL,
      phone TEXT,
      note TEXT,
      created_at TEXT NOT NULL,
      FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE CASCADE
    );

    CREATE TABLE IF NOT EXISTS fuel_entries (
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
      odometer_image_base64 TEXT,
      recorded_at TEXT NOT NULL,
      created_at TEXT NOT NULL,
      FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE,
      FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE CASCADE,
      FOREIGN KEY (driver_id) REFERENCES drivers(id) ON DELETE SET NULL
    );

    CREATE TABLE IF NOT EXISTS vehicle_expenses (
      id TEXT PRIMARY KEY,
      vehicle_id TEXT NOT NULL,
      owner_id TEXT NOT NULL,
      category TEXT NOT NULL,
      title TEXT NOT NULL,
      amount REAL NOT NULL,
      odometer_km INTEGER,
      notes TEXT,
      receipt_image_base64 TEXT,
      recorded_at TEXT NOT NULL,
      created_at TEXT NOT NULL,
      FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE,
      FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE CASCADE
    );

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
    );

    CREATE INDEX IF NOT EXISTS idx_fuel_entries_vehicle_time
      ON fuel_entries(vehicle_id, recorded_at ASC);
    CREATE INDEX IF NOT EXISTS idx_vehicle_expenses_vehicle_time
      ON vehicle_expenses(vehicle_id, recorded_at DESC);
  `);

  // V7 göçü: şifre değişiminde eski JWT'leri geçersiz kılmak için token sürümü
  const userColumns = db.prepare('PRAGMA table_info(users)').all() as Array<{ name: string }>;
  if (!userColumns.some((c) => c.name === 'token_version')) {
    db.exec('ALTER TABLE users ADD COLUMN token_version INTEGER NOT NULL DEFAULT 0;');
  }
  // V10 göçü: mobilin gönderdiği UTTS / rezerv / sürüş koşulu alanları
  const fuelColumns = db.prepare('PRAGMA table_info(fuel_entries)').all() as Array<{ name: string }>;
  const fuelMigrations: Array<[string, string]> = [
    ['is_reserve_light', 'INTEGER NOT NULL DEFAULT 0'],
    ['is_utts_verified', 'INTEGER NOT NULL DEFAULT 0'],
    ['driving_condition', "TEXT NOT NULL DEFAULT 'mixed'"],
    ['image_captured_at', 'TEXT'],
  ];
  for (const [name, type] of fuelMigrations) {
    if (!fuelColumns.some((c) => c.name === name)) {
      db.exec(`ALTER TABLE fuel_entries ADD COLUMN ${name} ${type};`);
    }
  }
  // V12 göçü: hesap kotası için görsel boyutu (toplam, görselleri okumadan alınır)
  if (!fuelColumns.some((c) => c.name === 'image_bytes')) {
    db.exec(`
      BEGIN;
      ALTER TABLE fuel_entries ADD COLUMN image_bytes INTEGER NOT NULL DEFAULT 0;
      UPDATE fuel_entries SET image_bytes = LENGTH(odometer_image_base64) * 3 / 4
        WHERE odometer_image_base64 IS NOT NULL;
      COMMIT;
    `);
  }
  // V15 göçü: web'de gider fotoğrafı ve torpido bilgileri de sunucuda durur
  const expenseColumns = db.prepare('PRAGMA table_info(vehicle_expenses)').all() as Array<{ name: string }>;
  if (!expenseColumns.some((c) => c.name === 'image_bytes')) {
    db.exec('ALTER TABLE vehicle_expenses ADD COLUMN image_bytes INTEGER NOT NULL DEFAULT 0;');
  }
  db.exec(`
    CREATE TABLE IF NOT EXISTS vehicle_glovebox (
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
    );
    CREATE INDEX IF NOT EXISTS idx_vehicle_expenses_owner_image ON vehicle_expenses(owner_id, image_bytes);
  `);
  // V19 göçü: aylık bütçe ve e-posta doğrulaması bekleyen kayıtlar
  const vehicleColumns = db.prepare('PRAGMA table_info(vehicles)').all() as Array<{ name: string }>;
  if (!vehicleColumns.some((c) => c.name === 'monthly_budget')) {
    db.exec('ALTER TABLE vehicles ADD COLUMN monthly_budget REAL;');
  }
  // V21 göçü: araç türü
  if (!vehicleColumns.some((c) => c.name === 'vehicle_type')) {
    db.exec("ALTER TABLE vehicles ADD COLUMN vehicle_type TEXT NOT NULL DEFAULT 'car';");
  }
  db.exec(`
    CREATE TABLE IF NOT EXISTS pending_registrations (
      ticket_hash TEXT PRIMARY KEY,
      email TEXT NOT NULL,
      full_name TEXT NOT NULL,
      password_hash TEXT NOT NULL,
      code_hash TEXT NOT NULL,
      attempts INTEGER NOT NULL DEFAULT 0,
      sent_at INTEGER NOT NULL,
      expires_at INTEGER NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_pending_registrations_email ON pending_registrations(email);
  `);
  db.exec(`
    CREATE INDEX IF NOT EXISTS idx_fuel_entries_owner_image ON fuel_entries(owner_id, image_bytes);
    CREATE INDEX IF NOT EXISTS idx_revoked_tokens_expiry ON revoked_tokens(expires_at);
    CREATE INDEX IF NOT EXISTS idx_service_reminders_vehicle ON service_reminders(vehicle_id);
  `);

  return db;
}
