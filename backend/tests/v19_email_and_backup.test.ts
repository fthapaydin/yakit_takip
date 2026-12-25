import assert from 'node:assert/strict';
import fs from 'node:fs';
import type http from 'node:http';
import net, { type AddressInfo } from 'node:net';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';

import { createApiServer } from '../src/app.ts';
import { checkBackup, listBackups, restoreBackup, takeBackup } from '../src/backup.ts';
import { openDatabase } from '../src/db.ts';
import { mailConfigFromEnv, sendMail, verificationMail } from '../src/mailer.ts';

const PASSWORD = 'Guclu!Sifre2026';
const tmp = (): string => fs.mkdtempSync(path.join(os.tmpdir(), 'kontak-v19-'));

async function withServer(
  run: (call: (method: string, url: string, body?: object, token?: string) => Promise<{ status: number; body: any }>, ctx: { sent: Array<{ email: string; code: string }>; db: ReturnType<typeof openDatabase>; fail: { on: boolean } }) => Promise<void>,
  mail = true,
): Promise<void> {
  const sent: Array<{ email: string; code: string }> = [];
  const fail = { on: false };
  const db = openDatabase(':memory:');
  const server: http.Server = createApiServer({
    db,
    jwtSecret: 'x'.repeat(48),
    sendCode: mail ? async (email, code) => { if (fail.on) throw new Error('kapalı'); sent.push({ email, code }); } : undefined,
  });
  await new Promise<void>((done) => server.listen(0, '127.0.0.1', done));
  const base = `http://127.0.0.1:${(server.address() as AddressInfo).port}/api/v1`;
  try {
    await run(async (method, url, body, token) => {
      const res = await fetch(base + url, { method, headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) }, body: body && JSON.stringify(body) });
      return { status: res.status, body: await res.json() };
    }, { sent, db, fail });
  } finally {
    server.closeAllConnections();
    await new Promise((done) => server.close(done));
    db.close();
  }
}
const user = (email: string, password = PASSWORD) => ({ fullName: 'Deneme Hesap', email, password });

test('hesap ancak e-postaya giden kodla açılır', () => withServer(async (call, { sent, db }) => {
  const r = await call('POST', '/auth/register', user('Ayse@Ornek.com'));
  assert.equal(r.status, 202);
  assert.equal(r.body.token, undefined);
  assert.equal(r.body.recoveryKey, undefined);
  assert.equal(sent[0].email, 'ayse@ornek.com');
  assert.match(sent[0].code, /^\d{6}$/);
  assert.ok(!JSON.stringify(r.body).includes(sent[0].code));
  // Kod ve bilet veritabanında açık durmaz
  const stored = JSON.stringify(db.prepare('SELECT * FROM pending_registrations').all());
  assert.ok(!stored.includes(r.body.ticket) && !stored.includes(`"${sent[0].code}"`));
  assert.equal((await call('POST', '/auth/login', user('ayse@ornek.com'))).status, 401);

  const done = await call('POST', '/auth/verify-email', { ticket: r.body.ticket, code: ` ${sent[0].code.slice(0, 3)} ${sent[0].code.slice(3)}` });
  assert.equal(done.status, 201);
  assert.ok(done.body.token && done.body.recoveryKey);
  assert.equal((await call('POST', '/auth/login', user('ayse@ornek.com'))).status, 200);
  assert.equal((await call('POST', '/auth/verify-email', { ticket: r.body.ticket, code: sent[0].code })).status, 410);
  assert.equal((await call('POST', '/auth/register', user('ayse@ornek.com'))).status, 409);
}));

test('başkasının adresiyle başlatılan kayıt, sahibinin kaydını ele geçiremez', () => withServer(async (call, { sent }) => {
  const owner = await call('POST', '/auth/register', user('kurban@ornek.com', 'Sahibi!Sifre2026'));
  const thief = await call('POST', '/auth/register', user('kurban@ornek.com', 'Hirsiz!Sifre2026'));
  assert.equal(thief.status, 202);
  // Sahip, kutusuna düşen ikinci (hırsızın) kodu kendi ekranına yazar
  assert.equal((await call('POST', '/auth/verify-email', { ticket: owner.body.ticket, code: sent[1].code })).status, sent[0].code === sent[1].code ? 201 : 400);
  assert.equal((await call('POST', '/auth/verify-email', { ticket: owner.body.ticket, code: sent[0].code })).status, 201);
  assert.equal((await call('POST', '/auth/login', user('kurban@ornek.com', 'Hirsiz!Sifre2026'))).status, 401);
  assert.equal((await call('POST', '/auth/verify-email', { ticket: thief.body.ticket, code: sent[1].code })).status, 410);
}));

test('kod denemesi, süre, yeniden gönderme ve ileti sınırları', () => withServer(async (call, { sent, db, fail }) => {
  const { ticket } = (await call('POST', '/auth/register', user('a@ornek.com'))).body;
  const wrong = sent[0].code === '000000' ? '111111' : '000000';
  const tries = await Promise.all(Array.from({ length: 8 }, () => call('POST', '/auth/verify-email', { ticket, code: wrong })));
  assert.equal(tries.filter((t) => t.status === 400).length, 5);
  assert.equal(tries.filter((t) => t.status === 429).length, 3);
  assert.equal((await call('POST', '/auth/verify-email', { ticket, code: sent[0].code })).status, 429);
  assert.equal((await call('POST', '/auth/resend-code', { ticket })).status, 429);
  db.exec('UPDATE pending_registrations SET sent_at = sent_at - 61000');
  assert.equal((await call('POST', '/auth/resend-code', { ticket })).status, 200);
  assert.equal(sent.length, 2);
  db.exec('UPDATE pending_registrations SET expires_at = 1');
  assert.equal((await call('POST', '/auth/verify-email', { ticket, code: sent[1].code })).status, 410);
  assert.equal((await call('POST', '/auth/verify-email', { ticket: { a: 1 }, code: 1 })).status, 410);

  fail.on = true;
  assert.equal((await call('POST', '/auth/register', user('b@ornek.com'))).status, 502);
  assert.equal((db.prepare("SELECT COUNT(*) AS n FROM pending_registrations WHERE email = 'b@ornek.com'").get() as { n: number }).n, 0);
  fail.on = false;
  const codes: number[] = [];
  for (let i = 0; i < 4; i++) codes.push((await call('POST', '/auth/register', user('a@ornek.com'))).status);
  assert.deepEqual(codes, [202, 202, 202, 429]);
}));

test('e-posta ayarı yoksa kayıt eskisi gibi çalışır', () => withServer(async (call) => {
  const r = await call('POST', '/auth/register', user('c@ornek.com'));
  assert.equal(r.status, 201);
  assert.ok(r.body.token);
  assert.equal((await call('POST', '/auth/verify-email', { ticket: 'x'.repeat(43), code: '1' })).status, 410);
}, false));

test('aylık bütçe saklanır, bütçeyi bilmeyen istemci onu silmez', () => withServer(async (call) => {
  const { token } = (await call('POST', '/auth/register', user('d@ornek.com'))).body;
  const car = { name: 'Clio', plate: '34 ABC 123', fuelType: 'diesel', initialKm: 100 };
  const { vehicle } = (await call('POST', '/vehicles', { ...car, monthlyBudget: 5000 }, token)).body;
  const budget = async () => (await call('GET', '/vehicles', undefined, token)).body.vehicles[0].monthly_budget;
  assert.equal(await budget(), 5000);
  await call('PUT', `/vehicles/${vehicle.id}`, car, token);
  assert.equal(await budget(), 5000);
  await call('PUT', `/vehicles/${vehicle.id}`, { ...car, monthlyBudget: null }, token);
  assert.equal(await budget(), null);
  for (const monthlyBudget of [0, -5, 10_000_001, '5000']) assert.equal((await call('PUT', `/vehicles/${vehicle.id}`, { ...car, monthlyBudget }, token)).status, 400);
}, false));

test('araç türü saklanır, türü bilmeyen istemci onu değiştirmez', () => withServer(async (call) => {
  const { token } = (await call('POST', '/auth/register', user('e@ornek.com'))).body;
  const bike = { name: 'Activa', plate: '34 MOT 34', fuelType: 'gasoline', initialKm: 0, tankCapacityLiters: 3.7 };
  const kind = async () => (await call('GET', '/vehicles', undefined, token)).body.vehicles.at(-1).vehicle_type;
  assert.equal((await call('POST', '/vehicles', bike, token)).body.vehicle.vehicleType, 'car');
  assert.equal(await kind(), 'car');
  const { vehicle } = (await call('POST', '/vehicles', { ...bike, vehicleType: 'motorcycle' }, token)).body;
  assert.equal(await kind(), 'motorcycle');
  await call('PUT', `/vehicles/${vehicle.id}`, bike, token);
  assert.equal(await kind(), 'motorcycle');
  await call('PUT', `/vehicles/${vehicle.id}`, { ...bike, vehicleType: 'commercial' }, token);
  assert.equal(await kind(), 'commercial');
  assert.equal((await call('PUT', `/vehicles/${vehicle.id}`, { ...bike, vehicleType: 'uçak' }, token)).status, 400);
}, false));

test('SMTP: ileti doğru kurulur, hata ve eksik ayar saklanmaz', async () => {
  const lines: string[] = [];
  let reject = false;
  const smtp = net.createServer((socket) => {
    let data = false;
    let auth = 0;
    socket.write('220 deneme\r\n');
    socket.on('data', (chunk) => {
      for (const line of chunk.toString().split('\r\n').slice(0, -1)) {
        lines.push(line);
        if (data) { if (line === '.') { data = false; socket.write('250 tamam\r\n'); } continue; }
        if (line.startsWith('EHLO')) socket.write('250-deneme\r\n250 AUTH LOGIN\r\n');
        else if (line === 'AUTH LOGIN') { auth = 1; socket.write('334 VXNlcm5hbWU6\r\n'); }
        else if (auth === 1) { auth = 2; socket.write('334 UGFzc3dvcmQ6\r\n'); }
        else if (auth === 2) { auth = 0; socket.write(reject ? '535 olmaz\r\n' : '235 tamam\r\n'); }
        else if (line === 'DATA') { data = true; socket.write('354 yaz\r\n'); }
        else if (line === 'QUIT') socket.end('221 hoşça kal\r\n');
        else socket.write('250 tamam\r\n');
      }
    });
    socket.on('error', () => {});
  });
  await new Promise<void>((done) => smtp.listen(0, '127.0.0.1', done));
  try {
    const config = mailConfigFromEnv({ SMTP_HOST: '127.0.0.1', SMTP_PORT: String((smtp.address() as AddressInfo).port), SMTP_USER: 'biz@ornek.com', SMTP_PASS: 'abcd efgh' })!;
    const mail = verificationMail('012345', 15, 'tr');
    await sendMail(config, 'ayse@ornek.com', mail.subject, mail.text);
    assert.ok(lines.includes('MAIL FROM:<biz@ornek.com>') && lines.includes('RCPT TO:<ayse@ornek.com>'));
    assert.ok(lines.includes(Buffer.from('abcdefgh').toString('base64')));
    const body = lines.slice(lines.indexOf('Auto-Submitted: auto-generated') + 2, lines.indexOf('.')).join('');
    assert.equal(Buffer.from(body, 'base64').toString(), mail.text);
    await assert.rejects(sendMail(config, 'a@b.com>\r\nRCPT TO:<c@d.com', 'x', 'y'));
    reject = true;
    await assert.rejects(sendMail(config, 'ayse@ornek.com', 'x', 'y'), /535/);
  } finally {
    smtp.close();
  }
  assert.equal(mailConfigFromEnv({}), null);
  assert.throws(() => mailConfigFromEnv({ SMTP_HOST: 'smtp.ornek.com' }));
});

test('yedek: çalışırken alınır, eskiler silinir, geri yüklenir', async () => {
  const dir = tmp();
  const dbPath = path.join(dir, 'asil.db');
  const backups = path.join(dir, 'yedek');
  const add = (db: ReturnType<typeof openDatabase>, id: string) =>
    db.prepare("INSERT INTO users (id, full_name, email, password_hash, recovery_hash, created_at) VALUES (?, 'A', ?, '', '', '')").run(id, id);
  const count = (file: string) => { const d = openDatabase(file); const { n } = d.prepare('SELECT COUNT(*) AS n FROM users').get() as { n: number }; d.close(); return n; };

  const db = openDatabase(dbPath);
  add(db, 'bir');
  fs.mkdirSync(backups);
  fs.writeFileSync(path.join(backups, 'benim-notum.txt'), 'dokunma');
  for (let day = 1; day <= 4; day++) await takeBackup({ db, dir: backups, keep: 3 }, new Date(Date.UTC(2026, 0, day)));
  assert.deepEqual(listBackups(backups), ['kontak-2026-01-02.db', 'kontak-2026-01-03.db', 'kontak-2026-01-04.db']);
  assert.deepEqual(fs.readdirSync(backups).filter((f) => !f.endsWith('.db')), ['benim-notum.txt']);

  add(db, 'iki');
  const file = path.join(backups, 'kontak-2026-01-04.db');
  db.exec('BEGIN IMMEDIATE');
  assert.throws(() => restoreBackup(file, dbPath), /sunucuyu durdurun/);
  db.exec('COMMIT');
  db.close();
  const kept = restoreBackup(file, dbPath)!;
  assert.equal(count(dbPath), 1);
  assert.equal(count(kept), 2);

  const broken = path.join(backups, 'bozuk.db');
  fs.writeFileSync(broken, 'bu bir veritabanı değil');
  assert.throws(() => checkBackup(broken));
  assert.throws(() => restoreBackup(broken, dbPath));
  assert.equal(count(dbPath), 1);
  fs.rmSync(dir, { recursive: true, force: true });
});
