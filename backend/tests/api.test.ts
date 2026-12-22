import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import test from 'node:test';
import { createApiServer } from '../src/app.ts';
import { openDatabase } from '../src/db.ts';
import { FuelDataService } from '../src/fuelData.ts';

test('Güvenli Auth, Şifre Politikası, Şifremi Unuttum ve Kronolojik KM Doğrulaması', async () => {
  const db = openDatabase(':memory:');
  const server = createApiServer({
    db,
    jwtSecret: 'unit-test-super-secret-key-2026-yakit-takip',
    fuelData: new FuelDataService({ collectApiKey: '' }),
  });

  await new Promise<void>((resolve) => server.listen(0, resolve));
  const { port } = server.address() as AddressInfo;
  const base = `http://127.0.0.1:${port}/api/v1`;

  try {
    // 0. Bölgesel yakıt fiyatları proxy uç noktası çalışmalı
    const priceRes = await fetch(`${base}/fuel-prices?city=ankara`);
    assert.equal(priceRes.status, 200);
    // Anahtar yoksa uydurma fiyat üretilmez
    const priceBody = (await priceRes.json()) as { available: boolean; prices: unknown[] };
    assert.equal(priceBody.available, false);
    assert.equal(priceBody.prices.length, 0);

    // 1. Zayıf şifre reddedilmeli
    const weakRes = await fetch(`${base}/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        fullName: 'Fatih Test',
        email: 'fatih@test.com',
        password: '12345678',
      }),
    });
    assert.equal(weakRes.status, 400);

    // 2. Güçlü şifre ile kayıt başarılı olmalı ve kurtarma anahtarı dönmeli
    const regRes = await fetch(`${base}/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        fullName: 'Fatih Test',
        email: 'fatih@test.com',
        password: 'Guclu#Sifre94',
      }),
    });
    assert.equal(regRes.status, 201);
    const regData = (await regRes.json()) as {
      token: string;
      recoveryKey: string;
    };
    assert.ok(regData.token);
    assert.ok(regData.recoveryKey);

    // 3. Araç ekleme
    const vehRes = await fetch(`${base}/vehicles`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${regData.token}`,
      },
      body: JSON.stringify({
        name: 'Passat 2.0 TDI',
        plate: '34 ABC 123',
        fuelType: 'diesel',
        initialKm: 140000,
      }),
    });
    assert.equal(vehRes.status, 201);
    const vehData = (await vehRes.json()) as { vehicle: { id: string } };

    // 4. İlk yakıt kaydı (142.300 km)
    const f1 = await fetch(`${base}/fuel-entries`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${regData.token}`,
      },
      body: JSON.stringify({
        vehicleId: vehData.vehicle.id,
        odometerKm: 142300,
        liters: 45.0,
        pricePerLiter: 46.5,
        totalCost: 2092.5,
        recordedAt: '2026-12-01T10:00:00.000Z',
      }),
    });
    assert.equal(f1.status, 201);

    // 5. Düşük kilometre (142.100 km) reddedilmeli
    const fBad = await fetch(`${base}/fuel-entries`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${regData.token}`,
      },
      body: JSON.stringify({
        vehicleId: vehData.vehicle.id,
        odometerKm: 142100,
        liters: 40.0,
        pricePerLiter: 46.5,
        totalCost: 1860.0,
        recordedAt: '2026-12-10T10:00:00.000Z',
      }),
    });
    assert.equal(fBad.status, 400);

    // 6. Şifremi unuttum kurtarma anahtarı ile çalışmalı
    // (Öncesinde v2: Masraf, TÜVTÜRK Hatırlatıcı ve Yakıt Düzenleme PUT testi)
    const expRes = await fetch(`${base}/expenses`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${regData.token}`,
      },
      body: JSON.stringify({
        vehicleId: vehData.vehicle.id,
        category: 'mtv',
        title: '2027 Ocak MTV 1. Taksit',
        amount: 4850.5,
      }),
    });
    assert.equal(expRes.status, 201);

    const remRes = await fetch(`${base}/reminders`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${regData.token}`,
      },
      body: JSON.stringify({
        vehicleId: vehData.vehicle.id,
        type: 'periodic_service',
        title: '150.000 km Yağ ve Filtre Bakımı',
        targetKm: 150000,
      }),
    });
    assert.equal(remRes.status, 201);

    const resetRes = await fetch(`${base}/auth/forgot-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'fatih@test.com',
        recoveryKey: regData.recoveryKey,
        newPassword: 'Yeni#Sifre2027',
      }),
    });
    assert.equal(resetRes.status, 200);
    const resetData = (await resetRes.json()) as { recoveryKey: string };
    assert.ok(resetData.recoveryKey);
    assert.notEqual(resetData.recoveryKey, regData.recoveryKey);

    // 6b. Şifre sıfırlandıktan sonra eski JWT geçersiz olmalı
    const staleRes = await fetch(`${base}/vehicles`, {
      headers: { Authorization: `Bearer ${regData.token}` },
    });
    assert.equal(staleRes.status, 401);

    // 6c. Eski kurtarma anahtarı tek kullanımlık: tekrar kullanılamaz
    const reuseRes = await fetch(`${base}/auth/forgot-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'fatih@test.com',
        recoveryKey: regData.recoveryKey,
        newPassword: 'Baska#Sifre2028',
      }),
    });
    assert.equal(reuseRes.status, 401);

    // 7. Yeni şifreyle giriş; çıkış yapıldığında JWT iptal edilmeli
    const loginRes = await fetch(`${base}/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'fatih@test.com', password: 'Yeni#Sifre2027' }),
    });
    assert.equal(loginRes.status, 200);
    const { token } = (await loginRes.json()) as { token: string };

    const outRes = await fetch(`${base}/auth/logout`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
    });
    assert.equal(outRes.status, 200);

    const afterLogout = await fetch(`${base}/vehicles`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    assert.equal(afterLogout.status, 401);
  } finally {
    server.close();
    db.close();
  }
});
