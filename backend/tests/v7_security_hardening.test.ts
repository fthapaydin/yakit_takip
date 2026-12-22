import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import test from 'node:test';
import { createApiServer } from '../src/app.ts';
import { openDatabase } from '../src/db.ts';

async function withServer(fn: (base: string) => Promise<void>): Promise<void> {
  const db = openDatabase(':memory:');
  const server = createApiServer({ db, jwtSecret: 'v7-test-secret-key-with-enough-length-123' });
  await new Promise<void>((resolve) => server.listen(0, resolve));
  const { port } = server.address() as AddressInfo;
  try {
    await fn(`http://127.0.0.1:${port}/api/v1`);
  } finally {
    server.close();
    db.close();
  }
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

async function createVehicle(base: string, token: string): Promise<string> {
  const res = await fetch(`${base}/vehicles`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify({ name: 'Egea', plate: '34 TST 01', fuelType: 'diesel', initialKm: 1000 }),
  });
  assert.equal(res.status, 201);
  return ((await res.json()) as { vehicle: { id: string } }).vehicle.id;
}

test('IDOR: başka kullanıcının aracına masraf/hatırlatıcı/şoför bağlanamaz', async () => {
  await withServer(async (base) => {
    const alice = await register(base, 'alice@test.com');
    const bob = await register(base, 'bob@test.com');
    const aliceVehicle = await createVehicle(base, alice);
    const bobVehicle = await createVehicle(base, bob);

    const expense = await fetch(`${base}/expenses`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${bob}` },
      body: JSON.stringify({ vehicleId: aliceVehicle, category: 'mtv', title: 'X', amount: 100 }),
    });
    assert.equal(expense.status, 404);

    const reminder = await fetch(`${base}/reminders`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${bob}` },
      body: JSON.stringify({ vehicleId: aliceVehicle, type: 'mtv', title: 'X', targetKm: 5000 }),
    });
    assert.equal(reminder.status, 404);

    const aliceDriver = await fetch(`${base}/drivers`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${alice}` },
      body: JSON.stringify({ fullName: 'Ali Sürücü' }),
    });
    const driverId = ((await aliceDriver.json()) as { driver: { id: string } }).driver.id;
    const fuel = await fetch(`${base}/fuel-entries`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${bob}` },
      body: JSON.stringify({
        vehicleId: bobVehicle, driverId, odometerKm: 1500, liters: 40, pricePerLiter: 50, totalCost: 2000,
      }),
    });
    assert.equal(fuel.status, 404);

    // Başkasının kaydını silmek 404 döner (sessiz "deleted:true" değil)
    const del = await fetch(`${base}/drivers/${driverId}`, {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${bob}` },
    });
    assert.equal(del.status, 404);
  });
});

test('PUT doğrulaması, ham hata sızıntısı ve sıkı boolean', async () => {
  await withServer(async (base) => {
    const token = await register(base, 'carol@test.com');
    const vehicleId = await createVehicle(base, token);
    const headers = { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` };

    const created = await fetch(`${base}/fuel-entries`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ vehicleId, odometerKm: 1500, liters: 40, pricePerLiter: 50, totalCost: 2000 }),
    });
    assert.equal(created.status, 201);
    const { id } = (await created.json()) as { id: string };

    const badPut = await fetch(`${base}/fuel-entries/${id}`, {
      method: 'PUT',
      headers,
      body: JSON.stringify({ odometerKm: 'abc', liters: 40, pricePerLiter: 50, totalCost: 2000 }),
    });
    assert.equal(badPut.status, 400);

    const badDate = await fetch(`${base}/fuel-entries`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        vehicleId, odometerKm: 1600, liters: 40, pricePerLiter: 50, totalCost: 2000, recordedAt: 'not-a-date',
      }),
    });
    assert.equal(badDate.status, 400);
    const badDateBody = (await badDate.json()) as { error: string };
    assert.doesNotMatch(badDateBody.error, /Invalid time value/);

    const badBool = await fetch(`${base}/fuel-entries`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        vehicleId, odometerKm: 1700, liters: 40, pricePerLiter: 50, totalCost: 2000, isFullTank: 'belki',
      }),
    });
    assert.equal(badBool.status, 400);

    // Listeleme kadran görselini taşımaz
    const list = await fetch(`${base}/fuel-entries?vehicleId=${vehicleId}`, { headers });
    const entries = ((await list.json()) as { entries: Record<string, unknown>[] }).entries;
    assert.equal(entries.length, 1);
    assert.equal('odometer_image_base64' in entries[0], false);
  });
});

test('Kimlik doğrulama hız limiti hesap bazlıdır ve hesap varlığını ele vermez', async () => {
  await withServer(async (base) => {
    let lastStatus = 0;
    for (let i = 0; i < 11; i++) {
      const res = await fetch(`${base}/auth/login`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: 'yok@test.com', password: 'Yanlis#Sifre1' }),
      });
      lastStatus = res.status;
      if (i < 10) assert.equal(res.status, 401);
    }
    assert.equal(lastStatus, 429);
  });
});
