import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import test from 'node:test';
import { createApiServer } from '../src/app.ts';
import { openDatabase } from '../src/db.ts';
import { FuelDataService } from '../src/fuelData.ts';

async function withServer(fn: (base: string) => Promise<void>): Promise<void> {
  const db = openDatabase(':memory:');
  const server = createApiServer({
    db,
    jwtSecret: 'v10-test-secret-key-with-enough-length-123',
    fuelData: new FuelDataService({ collectApiKey: '' }),
  });
  await new Promise<void>((resolve) => server.listen(0, resolve));
  const { port } = server.address() as AddressInfo;
  try {
    await fn(`http://127.0.0.1:${port}/api/v1`);
  } finally {
    server.close();
    db.close();
  }
}

async function call(
  base: string,
  token: string,
  method: string,
  path: string,
  body?: unknown,
): Promise<{ status: number; json: Record<string, unknown> }> {
  const res = await fetch(`${base}${path}`, {
    method,
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: res.status, json: (await res.json()) as Record<string, unknown> };
}

async function register(base: string, email: string): Promise<string> {
  const res = await fetch(`${base}/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ fullName: 'Test Kullanici', email, password: 'Guclu#Sifre94' }),
  });
  assert.equal(res.status, 201);
  return ((await res.json()) as { token: string }).token;
}

const vehicleBody = { name: 'Egea', plate: '34 TST 01', fuelType: 'diesel', initialKm: 1000 };

test('PUT /vehicles: sahibi günceller, başkası 404, başlangıç km ilk kayıttan büyük olamaz', async () => {
  await withServer(async (base) => {
    const alice = await register(base, 'alice@test.com');
    const bob = await register(base, 'bob@test.com');
    const created = await call(base, alice, 'POST', '/vehicles', vehicleBody);
    const id = (created.json.vehicle as { id: string }).id;

    const ok = await call(base, alice, 'PUT', `/vehicles/${id}`, {
      ...vehicleBody, name: 'Egea Cross', plate: '34 tst 02', tankCapacityLiters: 50,
    });
    assert.equal(ok.status, 200);
    const list = await call(base, alice, 'GET', '/vehicles');
    const v = (list.json.vehicles as Array<Record<string, unknown>>)[0];
    assert.equal(v.name, 'Egea Cross');
    assert.equal(v.plate, '34 TST 02');
    assert.equal(v.tank_capacity_liters, 50);

    const idor = await call(base, bob, 'PUT', `/vehicles/${id}`, vehicleBody);
    assert.equal(idor.status, 404);

    const entry = await call(base, alice, 'POST', '/fuel-entries', {
      vehicleId: id, odometerKm: 1500, liters: 40, pricePerLiter: 45, totalCost: 1800,
    });
    assert.equal(entry.status, 201);
    const tooHigh = await call(base, alice, 'PUT', `/vehicles/${id}`, { ...vehicleBody, initialKm: 2000 });
    assert.equal(tooHigh.status, 400);

    const bad = await call(base, alice, 'PUT', `/vehicles/${id}`, { ...vehicleBody, fuelType: 'nuclear' });
    assert.equal(bad.status, 400);
  });
});

test('PUT /expenses: geçmiş tarihle düzenleme, gelecek tarih ve başkasının kaydı reddedilir', async () => {
  await withServer(async (base) => {
    const alice = await register(base, 'alice@test.com');
    const bob = await register(base, 'bob@test.com');
    const vid = ((await call(base, alice, 'POST', '/vehicles', vehicleBody)).json.vehicle as { id: string }).id;
    const exp = await call(base, alice, 'POST', '/expenses', {
      vehicleId: vid, category: 'mtv', title: 'MTV', amount: 1000,
    });
    assert.equal(exp.status, 201);
    const eid = exp.json.id as string;

    const past = '2025-07-15T09:00:00.000Z';
    const ok = await call(base, alice, 'PUT', `/expenses/${eid}`, {
      category: 'kasko', title: 'Kasko yenileme', amount: 12500.5, recordedAt: past, notes: 'Poliçe',
    });
    assert.equal(ok.status, 200);
    const list = await call(base, alice, 'GET', `/expenses?vehicleId=${vid}`);
    const row = (list.json.expenses as Array<Record<string, unknown>>)[0];
    assert.equal(row.category, 'kasko');
    assert.equal(row.amount, 12500.5);
    assert.equal(row.recorded_at, past);

    const future = await call(base, alice, 'PUT', `/expenses/${eid}`, {
      category: 'kasko', title: 'X', amount: 10, recordedAt: '2099-01-01T00:00:00Z',
    });
    assert.equal(future.status, 400);

    const idor = await call(base, bob, 'PUT', `/expenses/${eid}`, {
      category: 'kasko', title: 'X', amount: 10,
    });
    assert.equal(idor.status, 404);
  });
});

test('PUT /reminders: tamamla ve ilerlet, başkasının hatırlatıcısı 404', async () => {
  await withServer(async (base) => {
    const alice = await register(base, 'alice@test.com');
    const bob = await register(base, 'bob@test.com');
    const vid = ((await call(base, alice, 'POST', '/vehicles', vehicleBody)).json.vehicle as { id: string }).id;
    const rem = await call(base, alice, 'POST', '/reminders', {
      vehicleId: vid, type: 'periodic_service', title: 'Bakım', targetKm: 15000, intervalKm: 15000,
    });
    assert.equal(rem.status, 201);
    const rid = rem.json.id as string;

    const advance = await call(base, alice, 'PUT', `/reminders/${rid}`, { targetKm: 30000, isCompleted: false });
    assert.equal(advance.status, 200);
    const done = await call(base, alice, 'PUT', `/reminders/${rid}`, { isCompleted: true });
    assert.equal(done.status, 200);
    const list = await call(base, alice, 'GET', `/reminders?vehicleId=${vid}`);
    const row = (list.json.reminders as Array<Record<string, unknown>>)[0];
    assert.equal(row.is_completed, 1);

    const empty = await call(base, alice, 'PUT', `/reminders/${rid}`, { isCompleted: false });
    assert.equal(empty.status, 400);
    const idor = await call(base, bob, 'PUT', `/reminders/${rid}`, { isCompleted: true });
    assert.equal(idor.status, 404);
  });
});

test('Yakıt kaydı UTTS/rezerv/sürüş koşulu ve şoför adını saklar; sayfalama sıralı', async () => {
  await withServer(async (base) => {
    const alice = await register(base, 'alice@test.com');
    const vid = ((await call(base, alice, 'POST', '/vehicles', vehicleBody)).json.vehicle as { id: string }).id;
    const driver = await call(base, alice, 'POST', '/drivers', { fullName: 'Ahmet Yılmaz' });
    const driverId = (driver.json.driver as { id: string } | undefined)?.id ?? (driver.json.id as string);

    const created = await call(base, alice, 'POST', '/fuel-entries', {
      vehicleId: vid, odometerKm: 1500, liters: 40, pricePerLiter: 45, totalCost: 1800,
      isReserveLightOn: true, isUttsVerified: true, drivingCondition: 'highway', driverId,
    });
    assert.equal(created.status, 201);
    const bad = await call(base, alice, 'POST', '/fuel-entries', {
      vehicleId: vid, odometerKm: 1600, liters: 40, pricePerLiter: 45, totalCost: 1800,
      drivingCondition: 'offroad',
    });
    assert.equal(bad.status, 400);

    const list = await call(base, alice, 'GET', `/fuel-entries?vehicleId=${vid}&limit=1&offset=0`);
    const row = (list.json.entries as Array<Record<string, unknown>>)[0];
    assert.equal(row.is_reserve_light, 1);
    assert.equal(row.is_utts_verified, 1);
    assert.equal(row.driving_condition, 'highway');
    assert.equal(row.driver_name, 'Ahmet Yılmaz');
    assert.equal(list.json.limit, 1);
  });
});
