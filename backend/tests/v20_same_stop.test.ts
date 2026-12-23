import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import test from 'node:test';

import { createApiServer } from '../src/app.ts';
import { openDatabase } from '../src/db.ts';

test("LPG'li araç aynı durakta iki yakıt alabilir, aynı yakıtı iki kez alamaz", async () => {
  const db = openDatabase(':memory:');
  const server = createApiServer({ db, jwtSecret: 'x'.repeat(48) });
  await new Promise<void>((done) => server.listen(0, '127.0.0.1', done));
  const base = `http://127.0.0.1:${(server.address() as AddressInfo).port}/api/v1`;
  let token = '';
  const call = async (method: string, path: string, body: object) => {
    const res = await fetch(base + path, {
      method,
      headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) },
      body: JSON.stringify(body),
    });
    return { status: res.status, body: (await res.json()) as any };
  };
  try {
    token = (await call('POST', '/auth/register', { fullName: 'Deneme Hesap', email: 'a@ornek.com', password: 'Guclu!Sifre2026' })).body.token;
    const vehicleId = (await call('POST', '/vehicles', { name: 'Egea', plate: '34ABC123', fuelType: 'lpg_gasoline', initialKm: 0 })).body.vehicle.id;
    const fill = (km: number, fuelSubType: string | null, minute: number) => ({
      vehicleId, odometerKm: km, liters: 30, pricePerLiter: 25, totalCost: 750, isFullTank: true, fuelSubType,
      recordedAt: new Date(Date.UTC(2026, 9, 1, 9, minute)).toISOString(),
    });
    const add = (km: number, fuel: string | null, minute: number) => call('POST', '/fuel-entries', fill(km, fuel, minute));
    const taken = 'Bu kilometrede bu yakıtla dolum zaten var.';

    const lpg = await add(1000, 'lpg', 10);
    assert.equal(lpg.status, 201);
    assert.deepEqual([(await add(1000, 'lpg', 12)).body.error, (await add(1000, 'lpg', 5)).body.error], [taken, taken]);
    assert.match((await add(1000, null, 12)).body.error, /büyük olmalıdır/);
    // Önce yazılan sonra alınmış olabilir: saat sırası fark etmez
    const petrol = await add(1000, 'gasoline', 5);
    assert.equal(petrol.status, 201);
    assert.equal((await add(1000, 'gasoline', 20)).body.error, taken);
    assert.match((await add(999, 'gasoline', 20)).body.error, /büyük olmalıdır/);
    assert.match((await add(1001, 'gasoline', 1)).body.error, /küçük olmalıdır/);
    assert.equal((await add(1500, 'lpg', 40)).status, 201);

    // Düzenleme aynı kurala uyar, kaydın kendisi çakışma sayılmaz
    assert.equal((await call('PUT', `/fuel-entries/${petrol.body.id}`, fill(1000, 'gasoline', 6))).status, 200);
    assert.equal((await call('PUT', `/fuel-entries/${petrol.body.id}`, fill(1000, 'lpg', 6))).body.error, taken);
  } finally {
    server.closeAllConnections();
    server.close();
    db.close();
  }
});
