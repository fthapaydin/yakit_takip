import assert from 'node:assert/strict';
import fs from 'node:fs';
import type http from 'node:http';
import type { AddressInfo } from 'node:net';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';

import { createApiServer } from '../src/app.ts';
import { openDatabase } from '../src/db.ts';

const PASSWORD = 'Guclu!Sifre2026';
const WEB = { 'X-Kontak-Client': 'web' };

interface Reply {
  status: number;
  body: any;
  headers: Headers;
}

async function withServer(run: (base: string) => Promise<void>, webRoot?: string): Promise<void> {
  const server: http.Server = createApiServer({ db: openDatabase(':memory:'), jwtSecret: 'x'.repeat(48), webRoot });
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  try {
    await run(`http://127.0.0.1:${(server.address() as AddressInfo).port}`);
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
}

async function call(
  url: string,
  method = 'GET',
  options: { body?: unknown; headers?: Record<string, string> } = {},
): Promise<Reply> {
  const res = await fetch(url, {
    method,
    headers: { 'Content-Type': 'application/json', ...options.headers },
    body: options.body === undefined ? undefined : JSON.stringify(options.body),
  });
  const text = await res.text();
  let body: any = text;
  try {
    body = JSON.parse(text);
  } catch {
    // sayfa dosyası
  }
  return { status: res.status, body, headers: res.headers };
}

function cookieOf(reply: Reply): string {
  return (reply.headers.get('set-cookie') ?? '').split(';')[0];
}

async function registerWeb(base: string, email = 'web@ornek.com'): Promise<Record<string, string>> {
  const r = await call(`${base}/api/v1/auth/register`, 'POST', {
    headers: WEB,
    body: { fullName: 'Web Kullanıcı', email, password: PASSWORD },
  });
  assert.equal(r.status, 201);
  assert.equal(r.body.token, undefined, 'jeton JavaScript tarafından okunamamalı');
  return { ...WEB, Cookie: cookieOf(r) };
}

test('web oturumu HttpOnly çerezdedir, başlıksız istekte geçmez, çıkışta düşer', async () => {
  await withServer(async (base) => {
    const session = await registerWeb(base);
    const login = await call(`${base}/api/v1/auth/login`, 'POST', {
      headers: WEB,
      body: { email: 'web@ornek.com', password: PASSWORD },
    });
    assert.equal(login.body.token, undefined);
    assert.match(login.headers.get('set-cookie') ?? '', /HttpOnly;.*SameSite=Strict; Path=\/; Max-Age=\d+/);

    const me = await call(`${base}/api/v1/auth/me`, 'GET', { headers: session });
    assert.equal(me.body.user.email, 'web@ornek.com');
    // CSRF: tarayıcı çerezi kendiliğinden gönderir ama başlığı ekleyemez
    assert.equal((await call(`${base}/api/v1/auth/me`, 'GET', { headers: { Cookie: session.Cookie } })).status, 401);

    const out = await call(`${base}/api/v1/auth/logout`, 'POST', { headers: session, body: {} });
    assert.match(out.headers.get('set-cookie') ?? '', /Max-Age=0/);
    assert.equal((await call(`${base}/api/v1/auth/me`, 'GET', { headers: session })).status, 401);
  });
});

test('yerel adres dışında oturum çerezi Secure olur; telefon jetonu yanıtta alır', async () => {
  await withServer(async (base) => {
    const body = { fullName: 'Web Kullanıcı', email: 'a@ornek.com', password: PASSWORD };
    const phone = await call(`${base}/api/v1/auth/register`, 'POST', { body });
    assert.equal(typeof phone.body.token, 'string');
    assert.equal(phone.headers.get('set-cookie'), null);

    const { request } = await import('node:http');
    const cookie = await new Promise<string>((resolve, reject) => {
      const req = request(
        `${base}/api/v1/auth/login`,
        { method: 'POST', headers: { ...WEB, Host: 'kontak.ornek.com', 'Content-Type': 'application/json' } },
        (res) => {
          res.resume();
          resolve(String(res.headers['set-cookie']));
        },
      );
      req.on('error', reject);
      req.end(JSON.stringify({ email: body.email, password: PASSWORD }));
    });
    assert.match(cookie, / Secure;/);
  });
});

test('torpido bilgisi sahibine kaydedilir, başkası göremez ve yazamaz', async () => {
  await withServer(async (base) => {
    const mine = await registerWeb(base);
    const other = await registerWeb(base, 'baska@ornek.com');
    const v = await call(`${base}/api/v1/vehicles`, 'POST', {
      headers: mine,
      body: { name: 'Clio', plate: '34 ABC 123', fuelType: 'diesel', initialKm: 1000 },
    });
    assert.equal(v.status, 201);
    const url = `${base}/api/v1/vehicles/${v.body.vehicle?.id ?? v.body.id}/glovebox`;
    assert.equal((await call(url, 'GET', { headers: mine })).body.glovebox, null);

    const saved = { engine_oil_spec: '5W-30', active_tire_season: 'winter', tire_mounted_at_km: 1200 };
    assert.equal((await call(url, 'PUT', { headers: mine, body: saved })).status, 200);
    const read = (await call(url, 'GET', { headers: mine })).body.glovebox;
    assert.equal(read.engine_oil_spec, '5W-30');
    assert.equal(read.tire_mounted_at_km, 1200);

    assert.notEqual((await call(url, 'GET', { headers: other })).status, 200);
    assert.notEqual((await call(url, 'PUT', { headers: other, body: saved })).status, 200);
    assert.equal(
      (await call(url, 'PUT', { headers: mine, body: { active_tire_season: 'x' } })).status,
      400,
    );
  });
});

/** Başlığı geçerli, küçük JPEG. */
const JPEG = Buffer.concat([
  Buffer.from([
    0xff, 0xd8, 0xff, 0xe0, 0, 16, 0x4a, 0x46, 0x49, 0x46, 0, 1, 1, 0, 0, 1, 0, 1, 0, 0,
    0xff, 0xc0, 0, 17, 8, 0, 100, 0, 100, 3, 1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1,
    0xff, 0xda, 0, 12, 3, 1, 0, 2, 0x11, 3, 0x11, 0, 63, 0,
  ]),
  Buffer.alloc(200, 1),
  Buffer.from([0xff, 0xd9]),
]).toString('base64');

test('gider ve yakıt fotoğrafı saklanır, değişir, kaldırılır; başkası göremez', async () => {
  await withServer(async (base) => {
    const mine = await registerWeb(base);
    const other = await registerWeb(base, 'baska@ornek.com');
    const api = `${base}/api/v1`;
    const v = await call(`${api}/vehicles`, 'POST', {
      headers: mine,
      body: { name: 'Clio', plate: '34 ABC 123', fuelType: 'diesel', initialKm: 1000 },
    });
    const vehicleId = v.body.vehicle?.id ?? v.body.id;
    const recordedAt = new Date().toISOString();

    const expense = await call(`${api}/expenses`, 'POST', {
      headers: mine,
      body: { vehicleId, category: 'maintenance', title: 'Yağ', amount: 900, recordedAt, receiptImageBase64: JPEG },
    });
    assert.equal(expense.status, 201);
    const receipt = `${api}/expenses/${expense.body.id}/image`;
    assert.equal((await call(receipt, 'GET', { headers: mine })).body.imageBase64, JPEG);
    assert.equal((await call(receipt, 'GET', { headers: other })).status, 404);
    const listed = (await call(`${api}/expenses?vehicleId=${vehicleId}`, 'GET', { headers: mine })).body.expenses;
    assert.equal(listed[0].has_image, 1);

    const fuel = { vehicleId, odometerKm: 1500, liters: 40, pricePerLiter: 50, totalCost: 2000, recordedAt };
    const entry = await call(`${api}/fuel-entries`, 'POST', { headers: mine, body: fuel });
    const url = `${api}/fuel-entries/${entry.body.id}`;
    const photo = async () => (await call(`${url}/image`, 'GET', { headers: mine })).status;
    assert.equal(await photo(), 404);
    await call(url, 'PUT', { headers: mine, body: { ...fuel, odometerImageBase64: JPEG } });
    assert.equal(await photo(), 200);
    await call(url, 'PUT', { headers: mine, body: fuel });
    assert.equal(await photo(), 200, 'alan gelmezse fotoğraf kalır');
    await call(url, 'PUT', { headers: mine, body: { ...fuel, odometerImageBase64: null } });
    assert.equal(await photo(), 404);
  });
});

test('hesap silinince kayıtlar ve oturum da gider; yanlış şifre silmez', async () => {
  await withServer(async (base) => {
    const session = await registerWeb(base);
    const url = `${base}/api/v1/account`;
    assert.equal((await call(url, 'DELETE', { headers: session, body: { password: 'yanlis' } })).status, 401);
    const gone = await call(url, 'DELETE', { headers: session, body: { password: PASSWORD } });
    assert.equal(gone.body.deleted, true);
    assert.match(gone.headers.get('set-cookie') ?? '', /Max-Age=0/);
    assert.equal((await call(`${base}/api/v1/vehicles`, 'GET', { headers: session })).status, 401);
  });
});

test('istek sınırı aşılınca ne kadar bekleneceği bildirilir', async () => {
  await withServer(async (base) => {
    let last: Reply | undefined;
    for (let i = 0; i < 301; i++) last = await call(`${base}/api/v1/health`);
    assert.equal(last!.status, 429);
    const wait = Number(last!.headers.get('retry-after'));
    assert.ok(wait >= 1 && wait <= 60);
  });
});

test('web klasörü sunulur, dışına çıkılamaz', async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'kontak-web-'));
  const root = path.join(dir, 'web');
  fs.mkdirSync(root);
  fs.writeFileSync(path.join(root, 'index.html'), '<!DOCTYPE html>kontak');
  fs.writeFileSync(path.join(root, 'privacy.html'), 'privacy');
  fs.mkdirSync(path.join(root, 'assets'));
  fs.writeFileSync(path.join(root, 'assets', 'index-abc.js'), '1');
  fs.writeFileSync(path.join(root, '.env'), 'gizli');
  fs.writeFileSync(path.join(dir, 'secret.txt'), 'gizli');
  try {
    await withServer(async (base) => {
      const index = await call(`${base}/`);
      assert.match(index.body, /kontak/);
      const csp = index.headers.get('content-security-policy') ?? '';
      assert.match(csp, /default-src 'none'/);
      assert.ok(!/https?:|'unsafe-eval'|'unsafe-inline'/.test(csp), 'harici kaynak ve satır içi kod olmamalı');
      assert.equal(index.headers.get('cache-control'), 'no-cache');
      assert.match((await call(`${base}/assets/index-abc.js`)).headers.get('cache-control')!, /immutable/);
      assert.equal((await call(`${base}/privacy`)).body, 'privacy');

      const etag = index.headers.get('etag')!;
      assert.equal((await call(`${base}/`, 'GET', { headers: { 'If-None-Match': etag } })).status, 304);

      for (const p of ['/.env', '/%2e%2e/secret.txt', '/..%2fsecret.txt', '/..%5csecret.txt', '/yok.js', '/%']) {
        const r = await call(base + p);
        assert.equal(r.status, 404, p);
        assert.ok(!String(r.body).includes('gizli'), p);
      }
      assert.equal((await call(`${base}/`, 'POST', { body: {} })).status, 405);
      // API adresleri sayfa dosyasına düşmez
      assert.equal((await call(`${base}/api/v1/health`)).body.status, 'ok');
    }, root);
  } finally {
    fs.rmSync(dir, { recursive: true });
  }
});
