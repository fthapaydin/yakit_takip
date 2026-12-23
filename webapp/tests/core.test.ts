import { readdirSync, readFileSync } from 'node:fs';
import { beforeAll, describe, expect, test, vi } from 'vitest';
import type { FleetData } from '../src/api';

/** Mobil uygulamanın derlenmiş kuralları tarayıcıdaki gibi yüklenir (`npm run core`). */
vi.stubGlobal('window', globalThis);
(0, eval)(readFileSync('public/core/core.js', 'utf8'));
const { core, fmt, parseDecimal, setCoreLanguage, tr } = await import('../src/core');
const { calculate } = await import('../src/reports');
const { buildBackup, importCsv, restoreBackup, fileStem, readTextFile } = await import('../src/transfer');
const { isPhoto } = await import('../src/photo');
const { drumPath } = await import('../src/motion');

const vehicle = { id: 'v1', owner_id: 'u1', name: 'Clio', plate: '34ABC123', fuel_type: 'diesel', initial_km: 40000, tank_capacity_liters: 50, created_at: '2026-01-01T00:00:00Z' };
const fill = (id: string, km: number, liters: number, at: string) => ({
  id, vehicle_id: 'v1', owner_id: 'u1', driver_id: null, odometer_km: km, liters, price_per_liter: 45, total_cost: liters * 45, is_full_tank: 1, is_reserve_light_on: 0,
  is_utts_verified: 0, driving_condition: 'mixed', recorded_at: at, created_at: at, station_name: 'Opet', has_image: 0,
});
const entries = [fill('a', 40000, 40, '2026-10-01T09:00:00Z'), fill('b', 40500, 30, '2026-10-10T09:00:00Z')];
const data: FleetData = { vehicles: [vehicle], drivers: [], entries, expenses: [], reminders: [] };

beforeAll(() => setCoreLanguage('tr'));

test('özet mobil motorla hesaplanır', () => {
  const view = core<any>('view', { vehicle, entries, expenses: [], reminders: [] });
  expect(view.currentKm).toBe(40500);
  expect(view.summary.consumption).toBeCloseTo(6);
  expect(view.analyzed[0].isBaseline).toBe(true);
});

test('biçimler ve dil', () => {
  expect(fmt.money(1993.25)).toBe('1.993,25\u00a0₺');
  expect(parseDecimal('1.993,25')).toBe(1993.25);
  setCoreLanguage('en');
  expect(tr('Yakıt ekle')).not.toBe('Yakıt ekle');
  setCoreLanguage('tr');
});

test('özet ekranının ortak hesapları web’e ulaşır', () => {
  const at = new Date().toISOString();
  const view = core<any>('view', {
    vehicle, entries, expenses: [{ id: 'g', vehicle_id: 'v', owner_id: 'o', category: 'tire', title: 'Lastik', amount: 900, recorded_at: at, created_at: at }],
    reminders: [{ id: 'r', vehicle_id: 'v', owner_id: 'o', type: 'periodic_service', title: 'Yağ', target_km: 45500, interval_km: 10000, is_completed: 0, created_at: at }],
  });
  expect(view.pace.current).toBe(900);
  expect(view.reminders[0].progress).toBeCloseTo(0.5);
  expect(view.shares.reduce((a: number, s: any) => a + s.share, 0)).toBeCloseTo(1);
  expect(view.prices).toHaveLength(entries.length);
  expect(view.rangeKm).toBe(vehicle.tank_capacity_liters ? Math.round(vehicle.tank_capacity_liters / view.summary.consumption * 100) : null);
});

test('geri giden kilometre ve zayıf şifre reddedilir', () => {
  const check = core<any>('fuelCheck', { entries, recordedAt: '2026-10-20T09:00:00Z', km: '40.100', liters: '30,00', price: '45,00', total: '1.350,00', tank: 50 });
  expect(check.fields.km).toBeTruthy();
  const stop = (fuelSubType: string) => core<any>('fuelCheck', { entries: [{ ...entries[0], fuel_sub_type: 'lpg' }], recordedAt: '2027-10-20T09:00:00Z', km: String(entries[0].odometer_km), liters: '30,00', price: '45,00', total: '1.350,00', fuelSubType });
  expect(stop('gasoline')).toMatchObject({ fields: { km: null }, errors: [] });
  expect(stop('lpg').fields.km).toBe('Bu kilometrede bu yakıtla dolum zaten var.');
  expect(core('password', { password: 'Sifre123', email: 'a@ornek.com' })).toMatchObject({ digitAndSymbol: false });
});

describe('hesaplama', () => {
  const none = { cons: 0, price: 0, tank: 0, distance: 0, budget: 0, hike: 0, start: 0, end: 0, extra: 0, revenue: 0 };
  test('yolculuk ve sefer kârı', () => {
    expect(calculate('trip', { ...none, distance: 500, cons: 6, price: 50 }, 1, 25, 'L')![0]).toBe('1.500,00\u00a0₺');
    expect(calculate('job', { ...none, start: 100, end: 600, cons: 6, price: 50, revenue: 4000, extra: 200 }, 1, 25, 'L')![0]).toBe('2.300,00\u00a0₺');
    expect(calculate('trip', none, 1, 25, 'L')).toBeNull();
  });
});

describe('içe aktarma', () => {
  const sent: { url: string; body: any }[] = [];
  let status = 201;
  vi.stubGlobal('fetch', async (url: string, init: RequestInit) => {
    if (init.method === 'GET') return new Response('{"glovebox":null}', { status: 200 });
    sent.push({ url, body: JSON.parse(String(init.body)) });
    return new Response(JSON.stringify({ vehicle: { id: 'yeni' }, error: 'x' }), { status });
  });

  test('aynı kilometre ikinci kez gönderilmez', async () => {
    sent.length = 0;
    const message = await importCsv('Tarih;Km;Litre;Birim fiyat;Tutar;İstasyon\n10.10.2026;40500;30;45;1350;Opet\n20.10.2026;41000;30;45;1350;Shell', 'v1', data);
    expect(sent).toHaveLength(1);
    expect(sent[0].body).toMatchObject({ vehicleId: 'v1', odometerKm: 41000, stationName: 'Shell' });
    expect(message).toContain('1');
  });

  test('yedek kendi üstüne yüklenince hiçbir şey eklenmez', async () => {
    sent.length = 0;
    const text = await buildBackup(data);
    expect((await restoreBackup(text, data)).vehicleId).toBe('v1');
    expect(sent).toHaveLength(0);
    const fresh = await restoreBackup(text, { ...data, vehicles: [], entries: [] });
    expect(fresh.vehicleId).toBe('yeni');
    expect(sent.map((s) => s.url)).toEqual(['/api/v1/vehicles', '/api/v1/fuel-entries', '/api/v1/fuel-entries']);
    expect(sent[1].body.recordedAt ?? sent[1].body.name).toBeTruthy();
    expect(sent[2].body.recordedAt).toBe('2026-10-10T09:00:00.000Z');
  });

  test('oturum düşerse satırlar reddedilmiş sayılmaz, iş durur', async () => {
    status = 401;
    await expect(importCsv('Tarih;Km;Litre;Birim fiyat;Tutar\n20.10.2026;41000;30;45;1350', 'v1', data)).rejects.toThrow();
    status = 201;
  });
});

test('dosya adı güvenlidir', () => expect(fileStem('../34 abc')).toBe('34_ABC'));

test('renkler mobil temayla aynı', () => {
  const css = readFileSync('src/style.css', 'utf8').toLowerCase();
  const theme = readdirSync('../lib/core/theme').map((f) => readFileSync(`../lib/core/theme/${f}`, 'utf8')).join().toLowerCase();
  const used = [...css.matchAll(/--[\w-]+: #([0-9a-f]{6})/g)].map((m) => m[1]);
  expect(used.length).toBeGreaterThan(40);
  expect([...new Set(used)].filter((hex) => !theme.includes(`0xff${hex}`))).toEqual([]);
});

test('satır içi stil ve betik yok (CSP)', () => {
  expect(readFileSync('index.html', 'utf8')).not.toMatch(/style=|<style|onclick=/);
  for (const f of readdirSync('src').filter((x) => x.endsWith('.tsx'))) expect(readFileSync(`src/${f}`, 'utf8')).not.toContain('dangerouslySetInnerHTML');
});

test('sunucu, formların kabul ettiği uzunluğu reddetmez', () => {
  const server = readFileSync('../backend/src/app.ts', 'utf8');
  const { limits } = core<any>('catalog');
  const of = (pattern: RegExp) => Number(pattern.exec(server)![1]);
  expect(limits.station).toBe(of(/stationName: optText\(body\.stationName, (\d+)/));
  expect(limits.notes).toBe(of(/notes: optText\(body\.notes, (\d+)/));
  expect(limits.phone).toBe(of(/optText\(body\.phone, (\d+)/));
  expect(limits.driverNote).toBe(of(/optText\(body\.note, (\d+)/));
  expect(limits.gloveboxNotes).toBe(of(/text\('part_codes_notes', (\d+)/));
  expect(limits.vehicleName).toBe(of(/name\.length > (\d+)/));
  expect(limits.email).toBe(of(/email\.length > (\d+)/));
  expect(limits.plate).toBeLessThanOrEqual(of(/plate\.length > (\d+)/));
});

test('ortak kayıt örnekleri: sunucu ve telefonla aynı kararlar', () => {
  const cases = JSON.parse(readFileSync('../specs/cases/record_cases.json', 'utf8')) as { kind: string; name: string; ok: boolean; value: object; clean?: object }[];
  const expand = (v: any) => (Array.isArray(v?.$repeat) ? v.$repeat[0].repeat(v.$repeat[1])
    : typeof v?.$days === 'number' ? new Date(Date.now() + v.$days * 86_400_000).toISOString() : v);
  for (const c of cases) {
    const body = Object.fromEntries(Object.entries(c.value).map(([k, v]) => [k, expand(v)]));
    const run = () => core<Record<string, unknown>>('record', { kind: c.kind, body });
    if (c.ok) expect(run(), c.name).toMatchObject(c.clean ?? {});
    else expect(run, `${c.kind}: ${c.name}`).toThrow();
  }
});

test('dosyanın fotoğraf olduğu uzantısından değil içeriğinden anlaşılır', () => {
  const bytes = (text: string) => Uint8Array.from(text.padEnd(20, 'x'), (c) => c.charCodeAt(0));
  for (const ok of ['\xff\xd8\xff\xe0', '\x89PNG\r\n', 'RIFF0000WEBP', '\0\0\0\x18ftypheic']) expect(isPhoto(bytes(ok)), ok).toBe(true);
  for (const no of ['MZ', '<svg onload=x>', 'GIF89a', '%PDF-1.7', 'RIFF0000WAVE', '\0\0\0\x18ftypmp42']) expect(isPhoto(bytes(no)), no).toBe(false);
  expect(isPhoto(new Uint8Array())).toBe(false);
});

test('resim veya program dosyası tablo sayılmaz', async () => {
  await expect(readTextFile(new File(['a;b\0c'], 'kayit.csv'))).rejects.toThrow('okunamadı');
  expect(await readTextFile(new File(['a;b'], 'kayit.csv'))).toBe('a;b');
});

test('sayaç tamburu doğru rakamda başlar ve biter', () => {
  for (const [from, to] of [[0, 46820], [46820, 47510], [47510, 48230], [0, 0], [99999, 100000], [49640, 46820]]) {
    for (let place = 0; place < 6; place++) {
      const path = drumPath(from, to, place), digit = (km: number) => Math.floor(km / 10 ** place) % 10;
      expect(path.at(-1)).toBe(digit(to));
      if (to >= from) expect(path[0]).toBe(digit(from));
      expect(path.length).toBeLessThanOrEqual(70);
    }
  }
});

/** Elle hesaplanmış örnekler: telefon testleriyle aynı dosya (`v19_calculations_test.dart`). */
describe('hesaplar telefondakiyle aynı', () => {
  const cases = JSON.parse(readFileSync('../specs/cases/calculation_cases.json', 'utf8')) as any[];
  const near = (got: number | null, want: number | null | undefined) => (want == null ? expect(got).toBeNull() : expect(got).toBeCloseTo(want, 2));
  test.each(cases.map((c) => [c.name, c]))('%s', (_name, c) => {
    const row = (f: any, i: number) => ({
      id: `f${i}`, vehicle_id: 'v1', owner_id: 'u1', odometer_km: f.km, liters: f.l, price_per_liter: f.tl / f.l, total_cost: f.tl, is_full_tank: f.partial ? 0 : 1, is_reserve_light: f.light ? 1 : 0,
      driving_condition: f.road ?? 'mixed', fuel_sub_type: f.fuel ?? null, recorded_at: `${f.day}T09:00:00`, created_at: `${f.day}T09:00:00`,
    });
    const mine = c.fills.map(row);
    const spent = (c.expenses ?? []).map((e: any, i: number) => ({ id: `e${i}`, vehicle_id: 'v1', owner_id: 'u1', category: 'repair', title: 'x', amount: e.tl, recorded_at: `${e.day}T00:00:00`, created_at: `${e.day}T00:00:00` }));
    const { summary: s, analyzed } = core<any>('view', { vehicle, entries: mine, expenses: spent, reminders: [] });
    c.expect.rows.forEach((want: number | null, i: number) => near(analyzed[i].consumption, want));
    near(s.consumption, c.expect.average);
    near(s.costPerKm, c.expect.fuelPerKm);
    near(s.ownershipPerKm, c.expect.totalPerKm);
    near(s.cityConsumption, c.expect.city);
    expect(s.distanceKm).toBe(c.expect.km);
    expect(s.estimated).toBe(c.expect.estimated ?? false);
    const [f] = core<any[]>('fleet', { vehicles: [{ vehicle, entries: mine, expenses: spent, reminders: [] }] });
    expect([f.consumption, f.distanceKm]).toEqual([s.consumption, s.distanceKm]);
  });
});

test('bütçe ve yıl özeti', () => {
  const at = new Date().toISOString();
  const v = { ...vehicle, monthly_budget: 1000 };
  const spend = (amount: number) => [{ id: 'g', vehicle_id: 'v1', owner_id: 'u1', category: 'tire', title: 'Lastik', amount, recorded_at: at, created_at: at }];
  expect(core<any>('view', { vehicle: v, entries: [], expenses: spend(700), reminders: [] }).budget).toMatchObject({ level: 'calm', headline: '300,00 ₺ kaldı' });
  const after = (n: number) => core<string | null>('budgetWarning', { vehicle: v, before: { entries: [], expenses: spend(700) }, after: { entries: [], expenses: spend(n) } });
  expect(after(750)).toBeNull();
  expect(after(1200)).toBe('Aylık bütçe aşıldı: 200,00 ₺ fazla.');
  const y = core<any>('year', { vehicle, entries, expenses: [], year: 2026 });
  expect(y).toMatchObject({ year: 2026, distanceKm: 500, totalCost: 3150 });
  expect(JSON.stringify(y)).not.toContain('34ABC');
});
