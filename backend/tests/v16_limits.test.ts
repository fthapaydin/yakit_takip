import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import type { AddressInfo } from 'node:net';
import type { DatabaseSync } from 'node:sqlite';
import test from 'node:test';

import { clientNetwork, createApiServer, type ApiServerOptions } from '../src/app.ts';
import { openDatabase } from '../src/db.ts';
import { decodeJpeg } from '../src/jpeg.ts';

const PASSWORD = 'Guclu!Sifre2026';
interface Env { base: string; port: number; db: DatabaseSync }

async function withServer(run: (env: Env) => Promise<void>, options: Partial<ApiServerOptions> = {}): Promise<void> {
  const db = openDatabase(':memory:');
  const server = createApiServer({ db, jwtSecret: 'x'.repeat(48), ...options });
  await new Promise<void>((done) => server.listen(0, '127.0.0.1', done));
  const { port } = server.address() as AddressInfo;
  try {
    await run({ base: `http://127.0.0.1:${port}/api/v1`, port, db });
  } finally {
    server.closeAllConnections();
    server.close();
    db.close();
  }
}

async function send(url: string, method: string, body?: unknown, token = '', type = 'application/json') {
  const res = await fetch(url, {
    method,
    headers: { 'Content-Type': type, ...(token && { Authorization: `Bearer ${token}` }) },
    body: body === undefined ? undefined : typeof body === 'string' ? body : JSON.stringify(body),
  });
  return { status: res.status, body: (await res.json()) as any };
}
const register = async (base: string, email = 'a@ornek.com') =>
  (await send(`${base}/auth/register`, 'POST', { fullName: 'Deneme Hesap', email, password: PASSWORD })).body;

/** `$repeat` ve `$days` yer tutucularını açar. */
function expand(value: any): any {
  if (Array.isArray(value?.$repeat)) return value.$repeat[0].repeat(value.$repeat[1]);
  if (typeof value?.$days === 'number') return new Date(Date.now() + value.$days * 86_400_000).toISOString();
  return value;
}

test('ortak kayıt örnekleri: telefon ve web ile aynı kararlar', async () => {
  const cases = JSON.parse(fs.readFileSync(new URL('../../specs/cases/record_cases.json', import.meta.url), 'utf8'));
  assert.ok(cases.length > 60);
  await withServer(async ({ base, db }) => {
    const { token, user } = await register(base);
    const vehicle = { name: 'Clio', plate: '34ABC123', fuelType: 'diesel', initialKm: 0 };
    const vehicleId = (await send(`${base}/vehicles`, 'POST', vehicle, token)).body.vehicle.id;
    const target: Record<string, [string, string, string]> = {
      vehicle: ['POST', '/vehicles', 'vehicles'],
      driver: ['POST', '/drivers', 'drivers'],
      fuel: ['POST', '/fuel-entries', 'fuel_entries'],
      expense: ['POST', '/expenses', 'vehicle_expenses'],
      reminder: ['POST', '/reminders', 'service_reminders'],
      glovebox: ['PUT', `/vehicles/${vehicleId}/glovebox`, 'vehicle_glovebox'],
    };
    const column: Record<string, string> = { fullName: 'full_name', notes: 'notes', name: 'name' };
    for (const c of cases) {
      const [method, path, table] = target[c.kind];
      // Örnekler birbirini etkilemesin
      db.exec('DELETE FROM fuel_entries');
      const body = Object.fromEntries(Object.entries(c.value).map(([k, v]) => [k, expand(v)]));
      const r = await send(base + path, method, { ...body, vehicleId }, token);
      assert.equal(r.status < 300, c.ok, `${c.kind}: ${c.name} → ${r.status} ${r.body.error ?? ''}`);
      if (!c.ok) assert.equal(r.status, 400, c.name);
      for (const [key, expected] of Object.entries(c.clean ?? {})) {
        const row = db.prepare(`SELECT * FROM ${table} WHERE owner_id = ? ORDER BY rowid DESC LIMIT 1`).get(user.id) as any;
        assert.equal(row[column[key]], expected, c.name);
      }
    }
  });
});

test('hesap sınırı dolunca eklenmez, silinince yer açılır, başka hesap etkilenmez', async () => {
  await withServer(async ({ base, db }) => {
    const { token, user } = await register(base);
    const other = await register(base, 'b@ornek.com');
    const vehicle = { name: 'Clio', plate: '34ABC123', fuelType: 'diesel', initialKm: 0 };
    const vehicleId = (await send(`${base}/vehicles`, 'POST', vehicle, token)).body.vehicle.id;
    const now = new Date().toISOString();
    const fill = (count: number, sql: string, row: (i: number) => (string | number)[]) => {
      const insert = db.prepare(sql);
      db.exec('BEGIN');
      for (let i = 0; i < count; i++) insert.run(...row(i));
      db.exec('COMMIT');
    };
    fill(199, 'INSERT INTO vehicles (id, owner_id, name, plate, fuel_type, initial_km, created_at) VALUES (?,?,?,?,?,?,?)',
      (i) => [`v${i}`, user.id, 'Clio', '34ABC123', 'diesel', 0, now]);
    fill(200, 'INSERT INTO drivers (id, owner_id, full_name, created_at) VALUES (?,?,?,?)', (i) => [`d${i}`, user.id, 'Ad', now]);
    fill(20000, `INSERT INTO fuel_entries (id, vehicle_id, owner_id, odometer_km, liters, price_per_liter, total_cost, recorded_at, created_at)
      VALUES (?,?,?,?,?,?,?,?,?)`, (i) => [`f${i}`, vehicleId, user.id, i, 40, 45, 1800, '2020-01-01T00:00:00.000Z', now]);
    fill(20000, `INSERT INTO vehicle_expenses (id, vehicle_id, owner_id, category, title, amount, recorded_at, created_at)
      VALUES (?,?,?,?,?,?,?,?)`, (i) => [`x${i}`, vehicleId, user.id, 'tire', 'Lastik', 100, now, now]);
    fill(1000, 'INSERT INTO service_reminders (id, vehicle_id, owner_id, type, title, target_km, created_at) VALUES (?,?,?,?,?,?,?)',
      (i) => [`r${i}`, vehicleId, user.id, 'custom', `T${i}`, 1000, now]);

    const bodies: [string, string, object][] = [
      ['/vehicles', 'araç', vehicle],
      ['/drivers', 'sürücü', { fullName: 'Ayşe Demir' }],
      ['/fuel-entries', 'yakıt', { vehicleId, odometerKm: 90000, liters: 40, pricePerLiter: 45, totalCost: 1800, recordedAt: now }],
      ['/expenses', 'gider', { vehicleId, category: 'tire', title: 'Lastik', amount: 100, recordedAt: now }],
      ['/reminders', 'hatırlatıcı', { vehicleId, type: 'custom', title: 'Yağ', targetKm: 1000 }],
    ];
    for (const [path, word, body] of bodies) {
      const r = await send(base + path, 'POST', body, token);
      assert.equal(r.status, 403, path);
      assert.ok(r.body.error.includes(word), r.body.error);
    }
    for (const [path, id] of [['/vehicles', 'v0'], ['/drivers', 'd0'], ['/fuel-entries', 'f0'], ['/expenses', 'x0'], ['/reminders', 'r0']]) {
      assert.equal((await send(`${base}${path}/${id}`, 'DELETE', undefined, token)).status, 200);
    }
    for (const [path, , body] of bodies) assert.equal((await send(base + path, 'POST', body, token)).status, 201, path);
    assert.equal((await send(`${base}/vehicles`, 'POST', vehicle, other.token)).status, 201);

    // 500'den fazla hatırlatıcı sayfa sayfa eksiksiz gelir
    const ids = new Set<string>();
    for (const offset of [0, 500]) {
      const page = await send(`${base}/reminders?limit=500&offset=${offset}`, 'GET', undefined, token);
      for (const r of page.body.reminders) ids.add(r.id);
    }
    assert.equal(ids.size, 1000);
  });
});

test('başka hesabın hiçbir kaydı okunamaz, değiştirilemez, silinemez', async () => {
  await withServer(async ({ base }) => {
    const mine = (await register(base)).token;
    const other = (await register(base, 'b@ornek.com')).token;
    const now = new Date().toISOString();
    const vehicle = { name: 'Clio', plate: '34ABC123', fuelType: 'diesel', initialKm: 0 };
    const vehicleId = (await send(`${base}/vehicles`, 'POST', vehicle, mine)).body.vehicle.id;
    const fuel = { vehicleId, odometerKm: 100, liters: 40, pricePerLiter: 45, totalCost: 1800, recordedAt: now };
    const expense = { vehicleId, category: 'tire', title: 'Lastik', amount: 100, recordedAt: now };
    const reminder = { vehicleId, type: 'custom', title: 'Yağ', targetKm: 1000 };
    const add = async (path: string, body: object) => (await send(base + path, 'POST', body, mine)).body.id;
    const rows: [string, string, object | null][] = [
      ['/fuel-entries', await add('/fuel-entries', fuel), fuel],
      ['/expenses', await add('/expenses', expense), expense],
      ['/reminders', await add('/reminders', reminder), reminder],
      ['/drivers', (await send(`${base}/drivers`, 'POST', { fullName: 'Ayşe Demir' }, mine)).body.driver.id, null],
      ['/vehicles', vehicleId, vehicle],
    ];
    for (const [path, id, body] of rows) {
      if (body) assert.equal((await send(`${base}${path}/${id}`, 'PUT', body, other)).status, 404, `PUT ${path}`);
      assert.equal((await send(`${base}${path}/${id}`, 'DELETE', undefined, other)).status, 404, `DELETE ${path}`);
      const list = await send(`${base}${path}?vehicleId=${vehicleId}`, 'GET', undefined, other);
      assert.equal((Object.values(list.body).find(Array.isArray) as unknown[]).length, 0, `GET ${path}`);
    }
    for (const [path, body] of [['/fuel-entries', fuel], ['/expenses', expense], ['/reminders', reminder]] as const) {
      assert.equal((await send(base + path, 'POST', body, other)).status, 404, `POST ${path}`);
    }
    assert.equal((await send(`${base}/vehicles/${vehicleId}/glovebox`, 'GET', undefined, other)).status, 404);
    assert.equal((await send(`${base}/vehicles/${vehicleId}/glovebox`, 'PUT', {}, other)).status, 404);
  });
});

test('oturumsuz veya oynanmış jetonla hiçbir uç açılmaz', async () => {
  await withServer(async ({ base }) => {
    const { token } = await register(base);
    const [head, payload, signature] = token.split('.');
    const forged = Buffer.from(JSON.stringify({ ...JSON.parse(Buffer.from(payload, 'base64url').toString()), sub: crypto.randomUUID() })).toString('base64url');
    const none = Buffer.from('{"alg":"none","typ":"JWT"}').toString('base64url');
    for (const bad of ['', 'x', `${head}.${forged}.${signature}`, `${none}.${payload}.`, `${head}.${payload}.${signature.slice(0, -2)}AA`]) {
      for (const path of ['/vehicles', '/drivers', '/fuel-entries', '/expenses', '/reminders', '/auth/me']) {
        assert.equal((await send(base + path, 'GET', undefined, bad)).status, 401, path);
      }
    }
  });
});

test('IPv6 ağı tek istemci sayılır', async () => {
  assert.equal(clientNetwork('2001:db8:1:2::5'), clientNetwork('2001:db8:1:2:ffff:1:2:3'));
  assert.notEqual(clientNetwork('2001:db8:1:2::5'), clientNetwork('2001:db8:1:3::5'));
  assert.equal(clientNetwork('::ffff:203.0.113.9'), '203.0.113.9');
  assert.equal(clientNetwork('203.0.113.9'), '203.0.113.9');
  await withServer(async ({ base }) => {
    let last = 0;
    for (let i = 0; i < 31; i++) {
      const res = await fetch(`${base}/auth/register`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': `2001:db8:1:2::${i.toString(16)}` },
        body: '{}',
      });
      last = res.status;
    }
    assert.equal(last, 429);
  }, { trustedProxies: 1 });
});

test('kurtarma anahtarı aynı anda iki kez kullanılamaz', async () => {
  await withServer(async ({ base }) => {
    const { recoveryKey } = await register(base);
    const reset = (newPassword: string) => send(`${base}/auth/forgot-password`, 'POST', { email: 'a@ornek.com', recoveryKey, newPassword });
    const results = await Promise.all([reset('Birinci!Sifre26'), reset('Ikinci!Sifre26')]);
    assert.deepEqual(results.map((r) => r.status).sort(), [200, 401]);
  });
});

test('yalnızca JSON kabul edilir', async () => {
  await withServer(async ({ base }) => {
    for (const type of ['text/plain', 'application/x-www-form-urlencoded']) {
      assert.equal((await send(`${base}/auth/login`, 'POST', '{"email":"a@ornek.com"}', '', type)).status, 415);
    }
  });
});

test('gerçek alan adında çerez __Host- önekli ve Secure', async () => {
  await withServer(async ({ port }) => {
    const cookie = await new Promise<string>((done, fail) => {
      const body = JSON.stringify({ fullName: 'Deneme Hesap', email: 'a@ornek.com', password: PASSWORD });
      http.request({
        port, host: '127.0.0.1', method: 'POST', path: '/api/v1/auth/register',
        headers: { Host: 'kontak.ornek.com', 'Content-Type': 'application/json', 'X-Kontak-Client': 'web' },
      }, (res) => { res.resume(); done(String(res.headers['set-cookie'])); }).on('error', fail).end(body);
    });
    assert.match(cookie, /^__Host-kontak_session=[^;]+; HttpOnly; Secure; SameSite=Strict; Path=\/; Max-Age=\d+$/);
  });
});

test('fotoğraftaki konum ve yorum silinir, görüntü verisi değişmez', () => {
  const segment = (marker: number, text: string) => {
    const data = Buffer.from(text);
    return Buffer.concat([Buffer.from([0xff, marker, (data.length + 2) >> 8, (data.length + 2) & 255]), data]);
  };
  const frame = Buffer.from([0xff, 0xc0, 0, 17, 8, 0, 100, 0, 100, 3, 1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1]);
  const scan = Buffer.concat([Buffer.from([0xff, 0xda, 0, 12, 3, 1, 0, 2, 0x11, 3, 0x11, 0, 63, 0]), Buffer.alloc(200, 7), Buffer.from([0xff, 0xd9])]);
  const start = Buffer.from([0xff, 0xd8]);
  const jfif = segment(0xe0, 'JFIF\0ayarlar');
  const dirty = Buffer.concat([start, jfif, segment(0xe1, 'Exif\0\0GPS 41.0,29.0'), segment(0xfe, 'gizli'), frame, segment(0xed, 'IPTC'), scan]);
  const clean = decodeJpeg(dirty.toString('base64'))!;
  assert.ok(clean.equals(Buffer.concat([start, jfif, frame, scan])));
});
