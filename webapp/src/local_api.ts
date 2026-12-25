import type { Row } from './core';

/**
 * Sunucusuz deneme yayını (`npm run pages:build`, spec 22 §4). Sunucunun
 * uçlarını örnek kayıtlarla tarayıcının içinde yanıtlar: hiçbir kayıt sayfadan
 * çıkmaz, sekme kapanınca silinir. Asıl siteye bu dosya girmez.
 */
export interface Sample { madeAt: number; user: Row; password: string; tables: Record<string, Row[]> }
export class Refused extends Error {
  constructor(readonly status: number, message: string, readonly code?: string) { super(message); }
}

const DAY = 86_400_000;
const LISTS: Record<string, { table: string; key: string; order: (a: Row, b: Row) => number }> = {
  vehicles: { table: 'vehicles', key: 'vehicles', order: (a, b) => cmp(a.created_at, b.created_at) },
  drivers: { table: 'drivers', key: 'drivers', order: (a, b) => cmp(a.created_at, b.created_at) },
  'fuel-entries': { table: 'fuel', key: 'entries', order: (a, b) => cmp(a.recorded_at, b.recorded_at) || a.odometer_km - b.odometer_km },
  expenses: { table: 'expenses', key: 'expenses', order: (a, b) => cmp(b.recorded_at, a.recorded_at) },
  reminders: { table: 'reminders', key: 'reminders', order: (a, b) => a.is_completed - b.is_completed || cmp(b.created_at, a.created_at) },
};
const CLOSED = ['/auth/register', '/auth/verify-email', '/auth/resend-code', '/auth/forgot-password', '/auth/change-password', '/account'];
const cmp = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0);

/** Örnek tarihler tam gün olarak ileri alınır, "6 gün kaldı" haftalar sonra da doğru kalır. */
export function shifted(sample: Sample, now: number): Record<string, Row[]> {
  const move = Math.max(0, Math.floor((now - sample.madeAt) / DAY)) * DAY;
  return Object.fromEntries(Object.entries(sample.tables).map(([table, rows]) => [table, rows.map((row) => Object.fromEntries(
    Object.entries(row).map(([k, v]) => [k, typeof v === 'string' && /(_at|_date)$/.test(k) && !Number.isNaN(Date.parse(v)) ? new Date(Date.parse(v) + move).toISOString() : v]),
  ))]));
}

/** `odometerKm` → `odometer_km`; evet/hayır alanları sunucudaki gibi 1/0. */
function toRow(body: Row): Row {
  const row: Row = {};
  for (const [k, v] of Object.entries(body)) {
    if (v === undefined) continue;
    const name = k === 'isReserveLightOn' ? 'is_reserve_light' : k.replace(/[A-Z]/g, (c) => `_${c.toLowerCase()}`);
    row[name] = typeof v === 'boolean' ? Number(v) : v;
  }
  for (const photo of ['odometer_image_base64', 'receipt_image_base64']) {
    if (!(photo in row)) continue;
    row.photo = row[photo];
    row.has_image = Number(row[photo] != null);
    delete row[photo];
  }
  return row;
}

export function createLocalApi(sample: Sample, storage: Pick<Storage, 'getItem' | 'setItem'> | null, clock = () => Date.now()) {
  let state: { signedIn: boolean; tables: Record<string, Row[]> };
  try { state = JSON.parse(storage?.getItem('kontak.deneme') ?? 'null'); } catch { state = null!; }
  state ??= { signedIn: false, tables: shifted(sample, clock()) };
  // Fotoğraflar depoya sığmazsa kayıtlar bu sayfa açık kaldıkça bellekte durur
  const keep = () => { try { storage?.setItem('kontak.deneme', JSON.stringify(state)); } catch { /* dolu */ } };
  const t = state.tables;
  const of = (table: string, id: string) => t[table].find((r) => r.id === id);
  const need = (row: Row | undefined, message: string): Row => { if (!row) throw new Refused(404, message); return row; };

  function chronology(vehicleId: string, row: Row, self: string | null): void {
    const at = Date.parse(row.recorded_at);
    const others = t.fuel.filter((e) => e.vehicle_id === vehicleId && e.id !== self);
    const time = (e: Row) => Date.parse(e.recorded_at);
    const before = others.filter((e) => time(e) <= at).sort((a, b) => time(b) - time(a) || b.odometer_km - a.odometer_km)[0];
    const after = others.filter((e) => time(e) > at).sort((a, b) => time(a) - time(b) || a.odometer_km - b.odometer_km)[0];
    // LPG'li araçta aynı durakta iki yakıt alınabilir (sunucudaki kural)
    const here = others.filter((e) => e.odometer_km === row.odometer_km);
    const atNeighbor = row.odometer_km === before?.odometer_km || row.odometer_km === after?.odometer_km;
    if (atNeighbor && row.fuel_sub_type && here.some((e) => e.fuel_sub_type === row.fuel_sub_type)) throw new Refused(400, 'Bu kilometrede bu yakıtla dolum zaten var.');
    const step = atNeighbor && row.fuel_sub_type && here.every((e) => e.fuel_sub_type) ? 0 : 1;
    if (before && row.odometer_km < before.odometer_km + step) throw new Refused(400, `Girilen kilometre (${row.odometer_km}), önceki kayıttan (${before.odometer_km}) büyük olmalıdır.`);
    if (after && row.odometer_km > after.odometer_km - step) throw new Refused(400, `Girilen kilometre (${row.odometer_km}), sonraki tarihli kayıttan (${after.odometer_km}) küçük olmalıdır.`);
  }

  return function answer(method: string, path: string, body: Row = {}): Row {
    const [route, query] = path.split('?');
    if (CLOSED.includes(route)) throw new Refused(403, 'Örnek hesapta bu işlem kapalı.');
    if (route === '/auth/login') {
      if (String(body.email).trim().toLowerCase() !== sample.user.email || body.password !== sample.password) throw new Refused(401, 'E-posta adresi veya şifre hatalı.');
      state.signedIn = true; keep();
      return { user: sample.user };
    }
    if (route === '/auth/logout') { state.signedIn = false; keep(); return {}; }
    if (!state.signedIn) throw new Refused(401, 'Oturum geçersiz veya süresi dolmuş.', 'session_expired');
    if (route === '/auth/me') return { user: sample.user };

    const [, kind, id, part] = route.split('/');
    if (part === 'glovebox') {
      need(of('vehicles', id), 'Araç bulunamadı.');
      const old = t.glovebox.find((g) => g.vehicle_id === id) ?? null;
      if (method === 'GET') return { glovebox: old };
      t.glovebox = [...t.glovebox.filter((g) => g !== old), { ...toRow(body), vehicle_id: id, owner_id: sample.user.id, updated_at: new Date(clock()).toISOString() }];
      keep();
      return { updated: true };
    }
    const list = LISTS[kind];
    if (!list) throw new Refused(404, 'Uç nokta bulunamadı.');
    const { table, key, order } = list;
    if (part === 'image') return { imageBase64: need(of(table, id)?.photo ? of(table, id) : undefined, 'Görsel bulunamadı.').photo };
    if (method === 'GET') {
      const q = new URLSearchParams(query);
      const from = Number(q.get('offset') ?? 0);
      const rows = t[table].toSorted(order).slice(from, from + Number(q.get('limit') ?? 500));
      return { [key]: rows.map(({ photo, ...r }) => (table === 'fuel' ? { ...r, driver_name: r.driver_id ? of('drivers', r.driver_id)?.full_name ?? null : null } : r)) };
    }
    if (method === 'DELETE') {
      need(of(table, id), 'Kayıt bulunamadı.');
      t[table] = t[table].filter((r) => r.id !== id);
      if (table === 'vehicles') for (const child of ['fuel', 'expenses', 'reminders', 'glovebox']) t[child] = t[child].filter((r) => r.vehicle_id !== id);
      if (table === 'drivers') for (const e of t.fuel) if (e.driver_id === id) e.driver_id = null;
      keep();
      return { deleted: true };
    }
    const row = toRow(body);
    if (method === 'PUT') {
      const old = need(of(table, id), 'Kayıt bulunamadı.');
      if (table === 'fuel') { chronology(old.vehicle_id, row, id); row.image_captured_at ??= old.image_captured_at; }
      if (table === 'vehicles' && t.fuel.some((e) => e.vehicle_id === id && e.odometer_km < row.initial_km)) throw new Refused(400, 'Başlangıç kilometresi ilk yakıt kaydının kilometresinden büyük olamaz.');
      Object.assign(old, row, { id, created_at: old.created_at, ...(old.vehicle_id && { vehicle_id: old.vehicle_id }) });
      keep();
      return { updated: true };
    }
    if (row.vehicle_id !== undefined) need(of('vehicles', row.vehicle_id), 'Araç bulunamadı.');
    if (table === 'fuel') chronology(row.vehicle_id, row, null);
    const added: Row = { ...(table === 'reminders' && { is_completed: 0 }), ...(table === 'vehicles' && { vehicle_type: 'car' }), ...row, id: crypto.randomUUID(), owner_id: sample.user.id, created_at: new Date(clock()).toISOString() };
    t[table].push(added);
    keep();
    return table === 'vehicles' ? { vehicle: added } : { id: added.id };
  };
}

let ready: Promise<ReturnType<typeof createLocalApi>> | null = null;
export async function localAnswer(method: string, path: string, body?: object): Promise<Row> {
  ready ??= fetch('sample.json').then((r) => r.json()).then((sample: Sample) => {
    let storage: Storage | null = null;
    try { storage = sessionStorage; } catch { /* gizli pencere */ }
    return createLocalApi(sample, storage);
  });
  const answer = await ready.catch((e) => { ready = null; throw e; });
  // Yanıt kopyadır: ekran değiştirse de kayıt değişmez
  return structuredClone(answer(method, path, body as Row));
}
