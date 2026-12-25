import { api, ApiError, send, type FleetData, type RecordKind } from './api';
import { core, RuleError, tr, UserError, type Row } from './core';

/** İçe aktarma; aynı kayıt ikinci kez eklenmez (mobildeki kuralla aynı). */
interface Counts { imported: number; duplicates: number; rejected: number }

export async function readTextFile(file: File, megabytes = 5): Promise<string> {
  if (file.size > megabytes * 1024 * 1024) throw new UserError(tr('Dosya çok büyük (en fazla {0} MB).', [megabytes]));
  const text = await file.text();
  // Resim, arşiv veya program: tablo ve yedek dosyasında sıfır baytı olmaz
  if (text.includes('\0')) throw new UserError(tr('Bu dosya okunamadı. CSV veya Kontak yedeği seçin.'));
  return text;
}

/** Kurala uymayan satır sayılır; bağlantı, oturum veya hesap sınırı sorunu işi durdurur. */
async function post(kind: RecordKind, path: string, body: object, counts: Counts, method: 'POST' | 'PUT' = 'POST'): Promise<Row | null> {
  try {
    const answer = await send(kind, method, path, body);
    counts.imported++;
    return answer;
  } catch (e) {
    if (!refused(e)) throw e;
    counts.rejected++;
    return null;
  }
}
const refused = (e: unknown) => (e instanceof ApiError ? e.status === 400 : e instanceof RuleError);
const iso = (local: string | null) => (local ? new Date(local).toISOString() : null);
const summary = (counts: Counts, format: string) => core<string>('importSummary', { ...counts, format });
/** Türü yazılmamış kayıt her yakıtla çakışır; LPG'li araçta aynı durakta iki yakıt alınabilir (telefondaki `FilledStops`). */
class FilledStops {
  private fuels = new Map<number, (string | null)[]>();
  constructor(entries: Row[]) { for (const e of entries) this.add(e.odometer_km, e.fuel_sub_type); }
  add(km: number, fuel?: string | null) { this.fuels.set(km, [...(this.fuels.get(km) ?? []), fuel ?? null]); }
  has(km: number, fuel?: string | null) { return (this.fuels.get(km) ?? []).some((f) => !f || !fuel || f === fuel); }
}
const stopsOf = (data: FleetData, vehicleId: string) => new FilledStops(data.entries.filter((e) => e.vehicle_id === vehicleId));

async function addFills(rows: Row[], vehicleId: string, seen: FilledStops, counts: Counts): Promise<void> {
  for (const row of rows) {
    if (seen.has(row.odometerKm, row.fuelSubType)) { counts.duplicates++; continue; }
    if (await post('fuel', '/fuel-entries', { ...row, vehicleId }, counts)) seen.add(row.odometerKm, row.fuelSubType);
  }
}

export async function importCsv(text: string, vehicleId: string, data: FleetData): Promise<string> {
  const parsed = core<{ format: string; skipped: number; rows: Row[] }>('parseCsv', { text, fuelType: data.vehicles.find((v) => v.id === vehicleId)?.fuel_type });
  if (!parsed.rows.length) throw new UserError(tr('Geçerli yakıt satırı bulunamadı. Fuelio/Drivvo CSV dosyası veya Tarih;KM;Litre;Birim Fiyat;Tutar;İstasyon biçimi desteklenir.'));
  const counts = { imported: 0, duplicates: 0, rejected: parsed.skipped };
  await addFills(parsed.rows, vehicleId, stopsOf(data, vehicleId), counts);
  return summary(counts, parsed.format);
}

export const expenseKey = (category: string, amount: number, when: string): string => {
  const d = new Date(when);
  return `${category}|${amount.toFixed(2)}|${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()}`;
};
const plateKey = (plate: string) => plate.replaceAll(' ', '').toUpperCase();

const nameKey = (name: string) => name.trim().toLocaleLowerCase('tr');
/** Hesapta zaten olan kayıtlar. Aynı gün aynı tutarda iki gider olabilir: her biri dosyadaki bir kaydı karşılar. */
function existing(keys: string[]): (key: string) => boolean {
  const left = new Map<string, number>();
  for (const k of keys) left.set(k, (left.get(k) ?? 0) + 1);
  return (key) => {
    const n = left.get(key) ?? 0;
    if (n) left.set(key, n - 1);
    return n > 0;
  };
}

export const BACKUP_MB = 20;
const glovebox = (vehicleId: string) => api('GET', `/vehicles/${vehicleId}/glovebox`).then((r) => (r.glovebox ?? null) as Row | null);

/** Hesaptaki bütün araçlar, kayıtları, torpido bilgileri ve sürücüler. */
export async function buildBackup(data: FleetData): Promise<string> {
  const vehicles: Row[] = [];
  for (const vehicle of data.vehicles) {
    const own = (rows: Row[]) => rows.filter((r) => r.vehicle_id === vehicle.id);
    vehicles.push({ vehicle, entries: own(data.entries), expenses: own(data.expenses), reminders: own(data.reminders), glovebox: await glovebox(vehicle.id) });
  }
  return core<string>('backup', { drivers: data.drivers, vehicles });
}

/** Kimlikler yeniden üretilir; dosyadaki sahip ve fotoğraf alanları yok sayılır (mobildeki kuralla aynı). */
export async function restoreBackup(text: string, data: FleetData): Promise<{ message: string; vehicleId: string }> {
  const b = core<{ drivers: Row[]; vehicles: { vehicle: Row; entries: Row[]; expenses: Row[]; reminders: Row[]; glovebox: Row | null }[]; invalid: number }>('parseBackup', { text });
  const counts = { imported: 0, duplicates: 0, rejected: b.invalid };

  const driverByName = new Map(data.drivers.map((d) => [nameKey(d.full_name), d.id as string]));
  const driverIds = new Map<string, string>();
  for (const d of b.drivers) {
    const key = nameKey(d.fullName);
    if (!driverByName.has(key)) {
      const made = await post('driver', '/drivers', { fullName: d.fullName, phone: d.phone, note: d.note }, counts);
      if (made) driverByName.set(key, made.driver.id);
    }
    const id = driverByName.get(key);
    if (id) driverIds.set(d.id, id);
  }

  const byPlate = new Map(data.vehicles.map((v) => [plateKey(v.plate), v.id as string]));
  let first: string | undefined;
  for (const source of b.vehicles) {
    const { name, plate, vehicleType, fuelType, initialKm, tankCapacityLiters, monthlyBudget } = source.vehicle;
    let vehicleId = byPlate.get(plateKey(plate));
    if (!vehicleId) {
      try {
        vehicleId = (await send('vehicle', 'POST', '/vehicles', { name, plate, vehicleType, fuelType, initialKm, tankCapacityLiters, monthlyBudget })).vehicle.id as string;
      } catch (e) {
        // Tek araçlık dosyada nedeni söylenir, filoda diğer araçlar sürer
        if (b.vehicles.length === 1 || !refused(e)) throw e;
        counts.rejected += 1 + source.entries.length + source.expenses.length;
        continue;
      }
      byPlate.set(plateKey(plate), vehicleId);
    }
    first ??= vehicleId;

    const mine = (rows: Row[]) => rows.filter((r) => r.vehicle_id === vehicleId);
    await addFills(source.entries.map((e) => ({
      odometerKm: e.odometerKm, liters: e.liters, pricePerLiter: e.pricePerLiter, totalCost: e.totalCost, isFullTank: e.isFullTank, recordedAt: iso(e.recordedAt), driverId: driverIds.get(e.driverId) ?? null,
      isReserveLightOn: e.isReserveLightOn, isUttsVerified: e.isUttsVerified, drivingCondition: e.drivingCondition, fuelSubType: e.fuelSubType, stationName: e.stationName, notes: e.notes,
    })), vehicleId, stopsOf(data, vehicleId), counts);

    const hasExpense = existing(mine(data.expenses).map((x) => expenseKey(x.category, x.amount, x.recorded_at)));
    for (const x of source.expenses) {
      if (hasExpense(expenseKey(x.category, x.amount, x.recordedAt))) { counts.duplicates++; continue; }
      await post('expense', '/expenses', { vehicleId, category: x.category, title: x.title, amount: x.amount, recordedAt: iso(x.recordedAt), odometerKm: x.odometerKm, notes: x.notes }, counts);
    }
    const hasReminder = existing(mine(data.reminders).map((r) => `${r.type}|${r.title}`));
    for (const r of source.reminders) {
      if (r.isCompleted) continue;
      if (hasReminder(`${r.type}|${r.title}`)) { counts.duplicates++; continue; }
      await post('reminder', '/reminders', { vehicleId, type: r.type, title: r.title, targetKm: r.targetKm, targetDate: iso(r.targetDate), intervalKm: r.intervalKm, intervalMonths: r.intervalMonths, notes: r.notes }, counts);
    }
    if (source.glovebox && !(await glovebox(vehicleId))) {
      const { vehicle_id, owner_id, updated_at, ...fields } = source.glovebox;
      await post('glovebox', `/vehicles/${vehicleId}/glovebox`, fields, counts, 'PUT');
    }
  }
  return { message: summary(counts, 'backup'), vehicleId: first! };
}

export const fileStem = (plate: string): string => plate.toUpperCase().replace(/[^A-Z0-9]+/g, '_').replace(/^_+|_+$/g, '') || 'arac';
