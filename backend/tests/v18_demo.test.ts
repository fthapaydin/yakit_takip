import assert from 'node:assert/strict';
import fs from 'node:fs';
import http from 'node:http';
import type { AddressInfo } from 'node:net';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';

import { createApiServer } from '../src/app.ts';
import { openDatabase } from '../src/db.ts';
import { createDemoHandler, openSnapshot, saveSnapshot } from '../src/demo.ts';

const DAY = 86_400_000;
const SECRET = 'd'.repeat(48);
const USER = { fullName: 'Örnek Kullanıcı', email: 'ornek@kontak.test', password: 'Kontak!Dene2026' };

async function listen(server: http.Server): Promise<string> {
  await new Promise<void>((done) => server.listen(0, '127.0.0.1', done));
  return `http://127.0.0.1:${(server.address() as AddressInfo).port}/api/v1`;
}
async function call(base: string, method: string, url: string, body?: object, token?: string) {
  const res = await fetch(base + url, {
    method,
    headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) },
    body: body && JSON.stringify(body),
  });
  return { status: res.status, body: (await res.json()) as any };
}

test('deneme yayını: ortak oturum, kapalı hesap işlemleri, ileri alınan tarihler', async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'kontak-demo-'));
  const open: http.Server[] = [];
  t.after(() => open.forEach((s) => { s.closeAllConnections(); s.close(); }));
  const snapshot = path.join(dir, 'sample.db');

  const db = openDatabase(':memory:');
  const source = createApiServer({ db, jwtSecret: SECRET });
  const base = await listen(source);
  const { token } = (await call(base, 'POST', '/auth/register', USER)).body;
  const vehicle = (await call(base, 'POST', '/vehicles', { name: 'Clio', plate: '34 ABC 123', fuelType: 'diesel', initialKm: 100 }, token)).body.vehicle;
  const target = new Date(Date.now() + 6 * DAY).toISOString();
  await call(base, 'POST', '/reminders', { vehicleId: vehicle.id, type: 'kasko', title: 'Kasko', targetDate: target }, token);
  // Paket 20 gün önce hazırlanmış gibi
  saveSnapshot(db, snapshot, Date.now() - 20 * DAY - 60_000);
  source.closeAllConnections();
  source.close();
  db.close();

  const copy = async (name: string) => {
    const server = http.createServer(createDemoHandler({ snapshot, workFile: path.join(dir, name), jwtSecret: SECRET }));
    open.push(server);
    return listen(server);
  };
  const [first, second] = [await copy('a.db'), await copy('b.db')];

  const login = await call(first, 'POST', '/auth/login', { email: USER.email, password: USER.password });
  assert.equal(login.status, 200);
  const session = login.body.token as string;
  for (const server of [first, second]) {
    const { reminders } = (await call(server, 'GET', '/reminders', undefined, session)).body;
    assert.equal(Date.parse(reminders[0].targetDate ?? reminders[0].target_date), Date.parse(target) + 20 * DAY);
  }

  for (const [method, url] of [['POST', '/auth/register'], ['POST', '/auth/register/'], ['POST', '/auth/forgot-password'], ['POST', '/auth/change-password'], ['DELETE', '/account']]) {
    const reply = await call(first, method, url, { ...USER, email: 'yeni@ornek.com' }, session);
    assert.equal(reply.status, 403, `${method} ${url}`);
    assert.equal(reply.body.error, 'Örnek hesapta bu işlem kapalı.');
  }

  // Aynı gün açılan kopyada tarih değişmez
  const fresh = path.join(dir, 'c.db');
  const again = openSnapshot(path.join(dir, 'a.db'));
  saveSnapshot(again, fresh);
  again.close();
  const same = openSnapshot(fresh);
  assert.equal((same.prepare('SELECT target_date AS d FROM service_reminders').get() as { d: string }).d, new Date(Date.parse(target) + 20 * DAY).toISOString());
  same.close();
  assert.throws(() => createDemoHandler({ snapshot, workFile: path.join(dir, 'd.db'), jwtSecret: 'kisa' }));
});
