import assert from 'node:assert/strict';
import net, { type AddressInfo } from 'node:net';
import { DatabaseSync } from 'node:sqlite';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { type ApiServerOptions, createApiServer, parseTrustedProxies } from '../src/app.ts';
import { AuthGuard } from '../src/auth_guard.ts';
import { openDatabase } from '../src/db.ts';
import { decodeJpeg } from '../src/jpeg.ts';

const PASSWORD = 'Guclu#Sifre94';

async function withServer(
  options: Partial<ApiServerOptions>,
  fn: (base: string, port: number) => Promise<void>,
): Promise<void> {
  const db = openDatabase(':memory:');
  const server = createApiServer({ db, jwtSecret: 'v12-test-secret-key-with-enough-length-12', ...options });
  await new Promise<void>((resolve) => server.listen(0, resolve));
  const { port } = server.address() as AddressInfo;
  try {
    await fn(`http://127.0.0.1:${port}/api/v1`, port);
  } finally {
    server.closeAllConnections();
    server.close();
    db.close();
  }
}

function send(
  url: string,
  body: unknown,
  extra: { token?: string; from?: string; method?: string } = {},
): Promise<Response> {
  return fetch(url, {
    method: extra.method ?? 'POST',
    headers: {
      'Content-Type': 'application/json',
      ...(extra.token ? { Authorization: `Bearer ${extra.token}` } : {}),
      ...(extra.from ? { 'X-Forwarded-For': extra.from } : {}),
    },
    body: JSON.stringify(body),
  });
}

async function register(base: string, email: string, from?: string): Promise<string> {
  const res = await send(`${base}/auth/register`, { fullName: 'Test Kullanici', email, password: PASSWORD }, { from });
  assert.equal(res.status, 201);
  return ((await res.json()) as { token: string }).token;
}

/** Başlığı geçerli, istenen boyutta JPEG. */
function jpeg(bytes: number, width = 1280, height = 960): string {
  const head = Buffer.from([
    0xff, 0xd8, 0xff, 0xe0, 0, 16, 0x4a, 0x46, 0x49, 0x46, 0, 1, 1, 0, 0, 1, 0, 1, 0, 0,
    0xff, 0xc0, 0, 17, 8, height >> 8, height & 255, width >> 8, width & 255, 3, 1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1,
    0xff, 0xda, 0, 12, 3, 1, 0, 2, 0x11, 3, 0x11, 0, 63, 0,
  ]);
  return Buffer.concat([head, Buffer.alloc(bytes - head.length - 2, 1), Buffer.from([0xff, 0xd9])]).toString('base64');
}

function rawRequest(port: number, text: string): Promise<string> {
  return new Promise((resolve, reject) => {
    const socket = net.connect(port, '127.0.0.1', () => socket.write(text));
    let out = '';
    socket.on('data', (d) => (out += d));
    socket.on('close', () => resolve(out));
    socket.on('error', reject);
  });
}

test('bozuk istek adresi 400 döner, sunucu ayakta kalır', async () => {
  await withServer({}, async (base, port) => {
    for (const target of ['//', 'http://', '//[', '/\\\\[']) {
      const out = await rawRequest(port, `GET ${target} HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n`);
      assert.match(out, /^HTTP\/1\.1 4\d\d/, target);
    }
    assert.equal((await fetch(`${base}/health`)).status, 200);
  });
});

test('şifre değişince eski jeton düşer, dönen yeni jeton çalışır', async () => {
  await withServer({}, async (base) => {
    const token = await register(base, 'a@test.com');
    const res = await send(
      `${base}/auth/change-password`,
      { currentPassword: PASSWORD, newPassword: 'Yeni#Sifre88' },
      { token },
    );
    const next = ((await res.json()) as { token: string }).token;
    const status = async (t: string) =>
      (await fetch(`${base}/vehicles`, { headers: { Authorization: `Bearer ${t}` } })).status;
    assert.equal(await status(token), 401);
    assert.equal(await status(next), 200);
  });
});

test('görsel yalnızca gerçek JPEG, en fazla 1 MB ve kota içinde kabul edilir', async () => {
  await withServer({ imageQuotaBytes: 250_000 }, async (base) => {
    const token = await register(base, 'a@test.com');
    const other = await register(base, 'b@test.com');
    const vehicle = async (t: string) => {
      const res = await send(
        `${base}/vehicles`,
        { name: 'Egea', plate: '34 TST 01', fuelType: 'diesel', initialKm: 0 },
        { token: t },
      );
      return ((await res.json()) as { vehicle: { id: string } }).vehicle.id;
    };
    const mine = await vehicle(token);
    const theirs = await vehicle(other);
    let km = 100;
    const add = (vehicleId: string, t: string, image?: unknown) =>
      send(
        `${base}/fuel-entries`,
        {
          vehicleId, odometerKm: (km += 100), liters: 40, pricePerLiter: 50, totalCost: 2000,
          recordedAt: new Date(Date.now() - 1e8 + km * 1000).toISOString(), odometerImageBase64: image,
        },
        { token: t },
      );

    const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47]), Buffer.alloc(300)]).toString('base64');
    for (const bad of ['A'.repeat(4000), png, 'merhaba!', 42, { a: 1 }]) {
      assert.equal((await add(mine, token, bad)).status, 400);
    }
    assert.equal((await add(mine, token, jpeg(1024 * 1024 + 10))).status, 413);
    assert.equal((await add(mine, token, 'A'.repeat(4_500_000))).status, 413);

    const first = await add(mine, token, jpeg(100_000));
    assert.equal(first.status, 201);
    assert.equal((await add(mine, token, jpeg(100_000))).status, 201);
    assert.equal((await add(mine, token, jpeg(100_000))).status, 413);
    assert.equal((await add(mine, token)).status, 201, 'fotoğrafsız kayıt kotadan etkilenmez');
    assert.equal((await add(theirs, other, jpeg(100_000))).status, 201, 'kota hesaba özeldir');

    const { id } = (await first.json()) as { id: string };
    await send(`${base}/fuel-entries/${id}`, {}, { token, method: 'DELETE' });
    assert.equal((await add(mine, token, jpeg(100_000))).status, 201, 'silinen görsel yer açar');
  });
});

test('JPEG ölçüsü ve bozuk segmentler denetlenir', () => {
  assert.ok(decodeJpeg(jpeg(5000)));
  assert.equal(decodeJpeg(jpeg(5000, 60_000, 60_000)), null);
  assert.equal(decodeJpeg(jpeg(5000, 0, 10)), null);
  const zeroLength = Buffer.from(jpeg(5000), 'base64');
  zeroLength.writeUInt16BE(0, 4);
  assert.equal(decodeJpeg(zeroLength.toString('base64')), null);
});

test('X-Forwarded-For uydurarak IP sınırı aşılamaz', async () => {
  await withServer({ trustedProxies: 1 }, async (base) => {
    const seen: Record<number, number> = {};
    await Promise.all(
      Array.from({ length: 35 }, async (_, i) => {
        const res = await send(
          `${base}/auth/login`,
          { email: `u${i}@test.com`, password: 'x' },
          { from: `10.0.0.${i}, 203.0.113.7` },
        );
        seen[res.status] = (seen[res.status] ?? 0) + 1;
      }),
    );
    assert.deepEqual(seen, { 401: 30, 429: 5 });
  });
});

test('başkasının yanlış denemeleri hesap sahibini dışarıda bırakmaz', async () => {
  await withServer({ trustedProxies: 1 }, async (base) => {
    await register(base, 'sahip@test.com', '198.51.100.1');
    const login = (password: string, from: string) =>
      send(`${base}/auth/login`, { email: 'sahip@test.com', password }, { from });

    for (let i = 0; i < 10; i++) assert.equal((await login('Yanlis#1', '203.0.113.9')).status, 401);
    assert.equal((await login(PASSWORD, '203.0.113.9')).status, 429, 'saldıran IP durdurulur');
    assert.equal((await login(PASSWORD, '198.51.100.1')).status, 200, 'bilinen cihaz');
    assert.equal((await login(PASSWORD, '198.51.100.2')).status, 200, 'yeni ağ');
  });
});

test('dağıtık denemede hesap sınırı devreye girer, bilinen IP etkilenmez', async (t) => {
  t.mock.timers.enable({ apis: ['Date'], now: 1_000_000 });
  const guard = new AuthGuard();
  guard.succeed('ev', 'a@test.com');
  const results = await Promise.all(
    Array.from({ length: 120 }, (_, i) => guard.allow(`bot${i}`, 'a@test.com')),
  );
  assert.equal(results.filter(Boolean).length, 100);
  assert.equal(await guard.allow('yeni', 'a@test.com'), false);
  assert.equal(await guard.allow('ev', 'a@test.com'), true);
  t.mock.timers.tick(15 * 60_000 + 1);
  assert.equal(await guard.allow('yeni', 'a@test.com'), true);
});

test('TRUST_PROXY ayarı', () => {
  assert.equal(parseTrustedProxies(undefined), 0);
  assert.equal(parseTrustedProxies('false'), 0);
  assert.equal(parseTrustedProxies('true'), 1);
  assert.equal(parseTrustedProxies('2'), 2);
  assert.throws(() => parseTrustedProxies('evet'));
});

test('eski veritabanında mevcut görseller kotaya sayılır', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'kontak-'));
  const file = path.join(dir, 'eski.db');
  try {
    openDatabase(file).close();
    const old = new DatabaseSync(file);
    old.exec(`
      DROP INDEX idx_fuel_entries_owner_image;
      ALTER TABLE fuel_entries DROP COLUMN image_bytes;
      INSERT INTO users (id, full_name, email, password_hash, recovery_hash, created_at) VALUES ('u','T','t@t.co','x','x','2026');
      INSERT INTO vehicles (id, owner_id, name, plate, fuel_type, initial_km, created_at) VALUES ('v','u','E','34','diesel',0,'2026');
      INSERT INTO fuel_entries (id, vehicle_id, owner_id, odometer_km, liters, price_per_liter, total_cost, odometer_image_base64, recorded_at, created_at)
        VALUES ('f','v','u',1,1,1,1,'${'A'.repeat(4000)}','2026','2026');
    `);
    old.close();
    const migrated = openDatabase(file);
    const row = migrated.prepare('SELECT image_bytes FROM fuel_entries').get() as { image_bytes: number };
    migrated.close();
    assert.equal(row.image_bytes, 3000);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
