-- Yakıt & Kadran Takip v2 — Büyüme Aşaması İçin PostgreSQL Üretim Şeması

CREATE TABLE IF NOT EXISTS users (
    id UUID PRIMARY KEY,
    full_name VARCHAR(80) NOT NULL,
    email VARCHAR(160) NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    recovery_hash TEXT NOT NULL,
    failed_attempts INT NOT NULL DEFAULT 0,
    locked_until TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS revoked_tokens (
    jti VARCHAR(64) PRIMARY KEY,
    expires_at TIMESTAMPTZ NOT NULL
);

CREATE TABLE IF NOT EXISTS vehicles (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name VARCHAR(100) NOT NULL,
    plate VARCHAR(24) NOT NULL,
    fuel_type VARCHAR(24) NOT NULL CHECK (
        fuel_type IN ('diesel', 'gasoline', 'lpg', 'lpg_gasoline', 'hybrid', 'electric')
    ),
    initial_km INT NOT NULL CHECK (initial_km >= 0 AND initial_km <= 9999999),
    tank_capacity_liters NUMERIC(8, 2),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS drivers (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    full_name VARCHAR(80) NOT NULL,
    phone VARCHAR(30),
    note VARCHAR(200),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS fuel_entries (
    id UUID PRIMARY KEY,
    vehicle_id UUID NOT NULL REFERENCES vehicles(id) ON DELETE CASCADE,
    owner_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    driver_id UUID REFERENCES drivers(id) ON DELETE SET NULL,
    odometer_km INT NOT NULL CHECK (odometer_km >= 0 AND odometer_km <= 9999999),
    liters NUMERIC(10, 2) NOT NULL CHECK (liters >= 0.50 AND liters <= 1500.00),
    price_per_liter NUMERIC(10, 2) NOT NULL CHECK (price_per_liter >= 1.00 AND price_per_liter <= 500.00),
    total_cost NUMERIC(12, 2) NOT NULL CHECK (total_cost >= 1.00 AND total_cost <= 10000000.00),
    is_full_tank BOOLEAN NOT NULL DEFAULT TRUE,
    fuel_sub_type VARCHAR(20),
    station_name VARCHAR(100),
    notes VARCHAR(400),
    odometer_image_path TEXT,
    recorded_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS vehicle_expenses (
    id UUID PRIMARY KEY,
    vehicle_id UUID NOT NULL REFERENCES vehicles(id) ON DELETE CASCADE,
    owner_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    category VARCHAR(32) NOT NULL,
    title VARCHAR(120) NOT NULL,
    amount NUMERIC(12, 2) NOT NULL CHECK (amount >= 1.00 AND amount <= 10000000.00),
    odometer_km INT,
    notes VARCHAR(400),
    receipt_image_path TEXT,
    recorded_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS service_reminders (
    id UUID PRIMARY KEY,
    vehicle_id UUID NOT NULL REFERENCES vehicles(id) ON DELETE CASCADE,
    owner_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    type VARCHAR(32) NOT NULL,
    title VARCHAR(120) NOT NULL,
    target_km INT,
    target_date TIMESTAMPTZ,
    interval_km INT,
    interval_months INT,
    is_completed BOOLEAN NOT NULL DEFAULT FALSE,
    notes VARCHAR(400),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_fuel_entries_vehicle_time
    ON fuel_entries(vehicle_id, recorded_at ASC);
CREATE INDEX IF NOT EXISTS idx_vehicle_expenses_vehicle_time
    ON vehicle_expenses(vehicle_id, recorded_at DESC);
