import { readFileSync } from 'node:fs';
import type { AddressInfo } from 'node:net';
import { afterAll, beforeAll, expect, test, vi } from 'vitest';
import { createApiServer } from '../../backend/src/app.ts';
import { openDatabase } from '../../backend/src/db.ts';
import type { Row } from '../src/core';
import { createLocalApi, Refused, shifted } from '../src/local_api';

/** Sunucusuz deneme sitesi gerçek sunucuyla aynı yanıtı vermeli: aynı işlemler ikisine de yapılır. */
vi.stubGlobal('window', globalThis);
(0, eval)(readFileSync('public/core/core.js', 'utf8'));
const { core } = await import('../src/core');

const db = openDatabase(':memory:');
const server = createApiServer({ db, jwtSecret: 'w'.repeat(48) });
let base = '';
let token = '';
const remote = async (method: string, path: string, body?: object): Promise<{ status: number; data: Row }> => {
  const res = await fetch(`${base}/api/v1${path}`, { method, headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) }, body: body && JSON.stringify(body) });
  return { status: res.status, data: await res.json() };
};
beforeAll(async () => {
  await new Promise<void>((done) => server.listen(0, '127.0.0.1', done));
  base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
  token = (await remote('POST', '/auth/register', { fullName: 'Deneme Hesap', email: 'a@ornek.com', password: 'Guclu!Sifre2026' })).data.token;
});
afterAll(() => { server.closeAllConnections(); server.close(); db.close(); });

const empty = () => ({ vehicles: [], drivers: [], fuel: [], expenses: [], reminders: [], glovebox: [] });
const sample = (tables: Record<string, Row[]> = empty(), madeAt = Date.now()) => ({ madeAt, user: { id: 'u', email: 'ornek@kontak.test', fullName: 'Örnek' }, password: '123456', tables });
const enter = (local: ReturnType<typeof createLocalApi>) => { local('POST', '/auth/login', { email: 'ornek@kontak.test', password: '123456' }); return local; };

test('aynı işlemlere sunucuyla aynı yanıt', async () => {
  const local = enter(createLocalApi(sample(), null));
  const ids = new Map<string, string>();
  const swap = (text: string) => [...ids].reduce((s, [far, near]) => s.replaceAll(far, near), text);
  const both = async (method: string, path: string, body?: Row) => {
    const far = await remote(method, path, body);
    let near: { status: number; data: Row };
    try { near = { status: 200, data: local(method, swap(path), body && JSON.parse(swap(JSON.stringify(body)))) }; } catch (e) {
      if (!(e instanceof Refused)) throw e;
      near = { status: e.status, data: { error: e.message } };
    }
    expect(near.status, `${method} ${path}`).toBe(far.status === 201 ? 200 : far.status);
    if (near.status !== 200) expect(near.data.error).toBe(far.data.error);
    const [a, b] = [far, near].map((r) => r.data.vehicle?.id ?? r.data.driver?.id ?? r.data.id);
    if (method === 'POST' && a) ids.set(a, b);
    return a as string;
  };
  const checked = (kind: string, body: Row) => core<Row>('record', { kind, body });
  const at = (days: number) => new Date(Date.UTC(2026, 5, days)).toISOString();

  const v = await both('POST', '/vehicles', checked('vehicle', { name: 'Clio', plate: '34 abc 123', fuelType: 'diesel', initialKm: 1000, tankCapacityLiters: 50, monthlyBudget: 5000 }));
  const other = await both('POST', '/vehicles', checked('vehicle', { name: 'Egea', plate: '35 EGE 90', fuelType: 'gasoline', initialKm: 10, tankCapacityLiters: null, monthlyBudget: null }));
  const d = await both('POST', '/drivers', checked('driver', { fullName: 'Ayşe Demir', phone: '0532 000 00 01', note: null }));
  const fill = (km: number, day: number, extra: Row = {}) => checked('fuel', { vehicleId: v, odometerKm: km, liters: 40.5, pricePerLiter: 45.25, totalCost: 1832.63, isFullTank: true, isReserveLightOn: false, isUttsVerified: true, drivingCondition: 'city', fuelSubType: null, driverId: d, stationName: 'Opet', notes: null, imageCapturedAt: null, recordedAt: at(day), ...extra });
  const first = await both('POST', '/fuel-entries', fill(1500, 1));
  await both('POST', '/fuel-entries', fill(2100, 10, { isFullTank: false, isReserveLightOn: true, driverId: null }));
  await both('POST', '/fuel-entries', fill(1400, 5));
  await both('POST', '/fuel-entries', fill(2500, 5));
  await both('POST', '/fuel-entries', fill(1800, 5));
  await both('PUT', `/fuel-entries/${first}`, fill(1900, 1));
  await both('PUT', `/fuel-entries/${first}`, fill(1550, 1, { stationName: 'Shell' }));
  const vehicleBody = (initialKm: number) => checked('vehicle', { name: 'Clio 2', plate: '34 ABC 123', fuelType: 'diesel', initialKm, tankCapacityLiters: 45, monthlyBudget: null });
  await both('PUT', `/vehicles/${v}`, vehicleBody(1600));
  await both('PUT', `/vehicles/${v}`, vehicleBody(900));
  const x = await both('POST', '/expenses', checked('expense', { vehicleId: v, category: 'tire', title: 'Lastik', amount: 14800, odometerKm: 1700, notes: null, recordedAt: at(6) }));
  await both('POST', '/expenses', checked('expense', { vehicleId: other, category: 'toll', title: 'HGS', amount: 100, odometerKm: null, notes: null, recordedAt: at(7) }));
  await both('PUT', `/expenses/${x}`, checked('expense', { vehicleId: v, category: 'tire', title: 'Kışlık lastik', amount: 15000, odometerKm: 1700, notes: null, recordedAt: at(4) }));
  const r = await both('POST', '/reminders', checked('reminder', { vehicleId: v, type: 'custom', title: 'Yağ', targetKm: 9000, targetDate: null, intervalKm: 10000, intervalMonths: null, notes: null }));
  await both('PUT', `/reminders/${r}`, { targetKm: 19000, targetDate: null, isCompleted: false });
  await both('PUT', `/vehicles/${v}/glovebox`, checked('glovebox', { engine_oil_spec: '5W-30', active_tire_season: 'winter' }));

  const same = async () => {
    for (const path of ['/vehicles', '/drivers', '/fuel-entries', '/expenses', '/reminders', `/vehicles/${v}/glovebox`]) {
      const far = JSON.parse(swap(JSON.stringify((await remote('GET', path)).data)));
      const near = local('GET', swap(path));
      const key = Object.keys(near)[0];
      const rows = (value: unknown) => (Array.isArray(value) ? value : [value]).filter(Boolean).map((row: Row) => {
        const { owner_id, created_at, updated_at, image_bytes, ...rest } = row;
        expect(typeof owner_id, path).toBe('string');
        return Object.fromEntries(Object.entries(rest).filter(([k, val]) => val !== null && !(k === 'has_image' && val === 0)));
      });
      expect(rows(near[key]), path).toEqual(rows(far[key]));
    }
  };
  await same();
  await both('DELETE', `/drivers/${d}`);
  await both('DELETE', `/expenses/${x}`);
  await both('DELETE', `/expenses/${x}`);
  await same();
  const lpg = await both('POST', '/vehicles', checked('vehicle', { name: 'Linea', plate: '16 LPG 16', fuelType: 'lpg_gasoline', initialKm: 10, tankCapacityLiters: null, monthlyBudget: null }));
  const stop = (km: number, fuelSubType: string | null, minute: number) => fill(km, 1, { vehicleId: lpg, driverId: null, fuelSubType, recordedAt: new Date(Date.UTC(2026, 5, 1, 9, minute)).toISOString() });
  for (const [km, kind, minute] of [[1000, 'lpg', 10], [1000, 'lpg', 12], [1000, 'lpg', 5], [1000, null, 12], [1000, 'gasoline', 5], [1000, 'gasoline', 20], [999, 'gasoline', 20], [1001, 'gasoline', 1]] as const) await both('POST', '/fuel-entries', stop(km, kind, minute));
  await same();
  await both('DELETE', `/vehicles/${other}`);
  await same();
});

test('oturumsuz veya yanlış şifreyle kayıt görünmez, hesap işlemleri kapalı', () => {
  const local = createLocalApi(sample(), null);
  expect(() => local('GET', '/vehicles')).toThrow('Oturum geçersiz');
  expect(() => local('POST', '/auth/login', { email: 'ornek@kontak.test', password: 'x' })).toThrow('hatalı');
  enter(local);
  expect(() => local('DELETE', '/account', {})).toThrow('Örnek hesapta bu işlem kapalı.');
  local('POST', '/auth/logout');
  expect(() => local('GET', '/vehicles')).toThrow('Oturum geçersiz');
});

test('tarihler tam gün ilerler, kayıtlar yenilemede durur', () => {
  const madeAt = Date.UTC(2026, 11, 1, 9);
  const tables = { ...empty(), fuel: [{ id: 'f', recorded_at: '2026-11-30T08:20:00.000Z', station_name: 'Opet', image_captured_at: null }] };
  expect(shifted(sample(tables, madeAt), madeAt + 3.5 * 86_400_000).fuel[0]).toEqual({ id: 'f', recorded_at: '2026-12-03T08:20:00.000Z', station_name: 'Opet', image_captured_at: null });
  const box = new Map<string, string>();
  const storage = { getItem: (k: string) => box.get(k) ?? null, setItem: (k: string, v: string) => void box.set(k, v) };
  enter(createLocalApi(sample(), storage))('POST', '/drivers', { fullName: 'Ayşe' });
  expect(createLocalApi(sample(), storage)('GET', '/drivers').drivers).toHaveLength(1);
});
