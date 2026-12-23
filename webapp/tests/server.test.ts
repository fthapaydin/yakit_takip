import { readFileSync } from 'node:fs';
import type { AddressInfo } from 'node:net';
import { afterAll, beforeAll, beforeEach, expect, test, vi } from 'vitest';
import { createApiServer } from '../../backend/src/app.ts';
import { openDatabase } from '../../backend/src/db.ts';

/** Web istemcisi (`api.ts`, `transfer.ts`) gerçek sunucuya karşı, tarayıcının çerezleriyle çalışır. */
vi.stubGlobal('window', globalThis);
(0, eval)(readFileSync('public/core/core.js', 'utf8'));
const { api, ApiError, loadFleet, send, session } = await import('../src/api');
const { RuleError } = await import('../src/core');
const { buildBackup, importCsv, restoreBackup } = await import('../src/transfer');

const db = openDatabase(':memory:');
const server = createApiServer({ db, jwtSecret: 'w'.repeat(48), rateLimits: { authMax: 1000, apiMax: 100_000, windowMs: 60_000 } } as never);
const realFetch = globalThis.fetch;
let base = '';
let cookie = '';

beforeAll(async () => {
  await new Promise<void>((done) => server.listen(0, '127.0.0.1', done));
  base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
  vi.stubGlobal('fetch', async (path: string, init: RequestInit = {}) => {
    const res = await realFetch(base + path, { ...init, headers: { ...(init.headers as object), ...(cookie && { Cookie: cookie }) } });
    const set = res.headers.get('set-cookie');
    if (set) cookie = set.includes('Max-Age=0') ? '' : set.split(';')[0];
    return res;
  });
});
afterAll(() => { server.closeAllConnections(); server.close(); db.close(); });

const PASSWORD = 'Guclu!Sifre2026';
let account = 0;
const now = () => new Date().toISOString();
const clio = { name: 'Clio', plate: '34 abc 123', fuelType: 'diesel', initialKm: 1000, tankCapacityLiters: 50 };
let vehicleId = '';
beforeEach(async () => {
  cookie = '';
  session.onExpired = () => {};
  await api('POST', '/auth/register', { fullName: 'Deneme Hesap', email: `h${++account}@ornek.com`, password: PASSWORD });
  vehicleId = (await send('vehicle', 'POST', '/vehicles', clio)).vehicle.id;
});
const fuel = (km: number, extra: object = {}) => ({ vehicleId, odometerKm: km, liters: 40, pricePerLiter: 45, totalCost: 1800, recordedAt: now(), ...extra });

test('kayıt eklenir, değişir, silinir ve listede görünür', async () => {
  const id = (await send('fuel', 'POST', '/fuel-entries', fuel(1500, { stationName: ' Opet\n', notes: 'a\nb' }))).id;
  await send('expense', 'POST', '/expenses', { vehicleId, category: 'tire', title: 'Lastik', amount: 100, recordedAt: now() });
  await send('reminder', 'POST', '/reminders', { vehicleId, type: 'custom', title: 'Yağ', targetKm: 9000 });
  await send('driver', 'POST', '/drivers', { fullName: 'Ayşe Demir', phone: '+90 (532) 000 00 00' });
  await send('glovebox', 'PUT', `/vehicles/${vehicleId}/glovebox`, { engine_oil_spec: '5W-30', tire_mounted_at_km: 1200 });
  let fleet = await loadFleet();
  expect(fleet.vehicles[0].plate).toBe('34 ABC 123');
  expect(fleet.entries[0]).toMatchObject({ station_name: 'Opet', notes: 'a\nb', odometer_km: 1500 });
  expect([fleet.expenses.length, fleet.reminders.length, fleet.drivers.length]).toEqual([1, 1, 1]);
  await send('fuel', 'PUT', `/fuel-entries/${id}`, fuel(1600));
  await api('DELETE', `/expenses/${fleet.expenses[0].id}`);
  fleet = await loadFleet();
  expect(fleet.entries[0].odometer_km).toBe(1600);
  expect(fleet.expenses).toHaveLength(0);
  await api('DELETE', `/vehicles/${vehicleId}`);
  expect((await loadFleet()).entries).toHaveLength(0);
});

test('kurala uymayan kayıt sunucuya hiç gitmez', async () => {
  const calls = vi.spyOn(globalThis, 'fetch');
  await expect(send('fuel', 'POST', '/fuel-entries', fuel(1500, { liters: 1501 }))).rejects.toBeInstanceOf(RuleError);
  await expect(send('vehicle', 'POST', '/vehicles', { ...clio, plate: '../34' })).rejects.toBeInstanceOf(RuleError);
  await expect(send('expense', 'POST', '/expenses', { vehicleId, category: 'tire', title: 'x', amount: -1, recordedAt: now() })).rejects.toBeInstanceOf(RuleError);
  expect(calls).not.toHaveBeenCalled();
  calls.mockRestore();
});

test('geri giden kilometreyi sunucu da reddeder', async () => {
  await send('fuel', 'POST', '/fuel-entries', fuel(5000, { recordedAt: new Date(Date.now() - 86_400_000).toISOString() }));
  await expect(send('fuel', 'POST', '/fuel-entries', fuel(4000))).rejects.toBeInstanceOf(ApiError);
});

test('500 hatırlatıcıdan fazlası eksiksiz yüklenir', async () => {
  const { owner_id } = (await loadFleet()).vehicles[0];
  const insert = db.prepare('INSERT INTO service_reminders (id, vehicle_id, owner_id, type, title, target_km, created_at) VALUES (?,?,?,?,?,?,?)');
  db.exec('BEGIN');
  for (let i = 0; i < 620; i++) insert.run(`${vehicleId}-${i}`, vehicleId, owner_id, 'custom', `T${i}`, 9000, now());
  db.exec('COMMIT');
  expect(new Set((await loadFleet()).reminders.map((r) => r.id)).size).toBe(620);
});

test('CSV ve yedek gerçek sunucuya yüklenir, ikinci kez eklenmez', async () => {
  await send('fuel', 'POST', '/fuel-entries', fuel(1500, { recordedAt: '2026-10-01T09:00:00.000Z' }));
  await send('fuel', 'POST', '/fuel-entries', fuel(2100, { recordedAt: '2026-10-10T09:00:00.000Z' }));
  const [{ id: car }] = (await loadFleet()).vehicles;
  // Aynı gün aynı tutarda iki gider de gerçektir
  for (let i = 0; i < 2; i++) await send('expense', 'POST', '/expenses', { vehicleId: car, category: 'toll', title: 'HGS', amount: 50, recordedAt: '2026-10-02T09:00:00.000Z' });
  await send('driver', 'POST', '/drivers', { fullName: 'Ayşe Yılmaz' });
  await send('glovebox', 'PUT', `/vehicles/${car}/glovebox`, { engine_oil_spec: '5W-30', active_tire_season: 'summer' });
  const source = await loadFleet();
  const backup = await buildBackup(source);
  expect((await restoreBackup(backup, source)).message).toContain('0 kayıt aktarıldı, 4 zaten vardı');

  await api('POST', '/auth/logout', {});
  await api('POST', '/auth/register', { fullName: 'Diğer Hesap', email: `d${++account}@ornek.com`, password: PASSWORD });
  expect((await restoreBackup(backup, await loadFleet())).message).toContain('6 kayıt aktarıldı');
  const copy = await loadFleet();
  expect(copy.expenses).toHaveLength(2);
  expect(copy.drivers.map((d) => d.full_name)).toEqual(['Ayşe Yılmaz']);
  expect((await api('GET', `/vehicles/${copy.vehicles[0].id}/glovebox`)).glovebox.engine_oil_spec).toBe('5W-30');
  expect(copy.entries.map((e) => e.odometer_km).sort()).toEqual([1500, 2100]);
  expect((await restoreBackup(backup, copy)).message).toContain('0 kayıt aktarıldı, 4 zaten vardı');

  const csv = 'Tarih;Kilometre;Litre;Birim Fiyat;Tutar\n20.10.2026;2700;30;45;1350\n21.10.2026;2800;1600;45;72000\n';
  await importCsv(csv, copy.vehicles[0].id, copy);
  expect((await loadFleet()).entries).toHaveLength(3);
});

test('aynı durakta LPG ve benzin: kayıt, tablo ve yedek', async () => {
  const egea = (await send('vehicle', 'POST', '/vehicles', { ...clio, name: 'Egea', plate: '34 LPG 34', fuelType: 'lpg_gasoline' })).vehicle.id;
  const at = '2026-10-01T09:00:00.000Z';
  await send('fuel', 'POST', '/fuel-entries', { ...fuel(1500, { fuelSubType: 'lpg', recordedAt: at }), vehicleId: egea });
  const again = (fuelSubType: string) => send('fuel', 'POST', '/fuel-entries', { ...fuel(1500, { fuelSubType, recordedAt: at }), vehicleId: egea });
  await expect(again('lpg')).rejects.toMatchObject({ status: 400, message: 'Bu kilometrede bu yakıtla dolum zaten var.' });
  await again('gasoline');

  const csv = 'Tarih;Km;Yakıt türü;Litre;Birim fiyat;Tutar\n05.10.2026;2000;LPG;30;25;750\n05.10.2026;2000;Benzin;10;50;500\n';
  expect(await importCsv(csv, egea, await loadFleet())).toContain('2 kayıt aktarıldı');
  expect(await importCsv(csv, egea, await loadFleet())).toContain('0 kayıt aktarıldı, 2 zaten vardı');
  // Tek yakıtlı araçta tür yazılmaz
  await importCsv(csv.split('\n').slice(0, 2).join('\n'), vehicleId, await loadFleet());

  const source = await loadFleet();
  const kinds = (rows: { odometer_km: number; fuel_sub_type: string | null }[]) => rows.map((e) => `${e.odometer_km} ${e.fuel_sub_type}`).sort();
  expect(kinds(source.entries as never)).toEqual(['1500 gasoline', '1500 lpg', '2000 gasoline', '2000 lpg', '2000 null']);
  const backup = await buildBackup(source);
  await api('POST', '/auth/logout', {});
  await api('POST', '/auth/register', { fullName: 'Diğer Hesap', email: `d${++account}@ornek.com`, password: PASSWORD });
  await restoreBackup(backup, await loadFleet());
  expect(kinds((await loadFleet()).entries as never)).toEqual(kinds(source.entries as never));
});

test('hesap sınırı dolunca içe aktarma durur, sayılmış gibi gösterilmez', async () => {
  const { owner_id, id } = (await loadFleet()).vehicles[0];
  const insert = db.prepare(`INSERT INTO fuel_entries (id, vehicle_id, owner_id, odometer_km, liters, price_per_liter, total_cost, recorded_at, created_at)
    VALUES (?,?,?,?,?,?,?,?,?)`);
  db.exec('BEGIN');
  for (let i = 0; i < 20_000; i++) insert.run(`${id}-f${i}`, id, owner_id, 1000, 40, 45, 1800, '2020-01-01T00:00:00.000Z', now());
  db.exec('COMMIT');
  const csv = 'Tarih;Kilometre;Litre;Birim Fiyat;Tutar\n20.10.2026;2700;30;45;1350\n';
  await expect(importCsv(csv, id, { vehicles: [], drivers: [], entries: [], expenses: [], reminders: [] })).rejects.toMatchObject({ status: 403 });
});

test('çıkıştan sonra eski çerez geçmez, oturum düşünce haber verilir', async () => {
  const old = cookie;
  await api('POST', '/auth/logout', {});
  expect(cookie).toBe('');
  cookie = old;
  let expired = 0;
  session.onExpired = () => { expired++; };
  await expect(api('GET', '/vehicles')).rejects.toMatchObject({ status: 401 });
  expect(expired).toBe(1);
});

test('şifre değişince diğer oturum kapanır', async () => {
  const email = `h${account}@ornek.com`;
  const first = cookie;
  cookie = '';
  await api('POST', '/auth/login', { email, password: PASSWORD });
  await api('POST', '/auth/change-password', { currentPassword: PASSWORD, newPassword: 'Baska!Sifre2026' });
  expect((await api('GET', '/auth/me')).user.email).toBe(email);
  cookie = first;
  await expect(api('GET', '/auth/me')).rejects.toMatchObject({ status: 401 });
});
