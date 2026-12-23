import { ApiError, send, type FleetData, type RecordKind } from './api';
import { core, RuleError, tr, UserError, type Row } from './core';

/** İçe aktarma; aynı kayıt ikinci kez eklenmez (mobildeki kuralla aynı). */
const MAX = 5 * 1024 * 1024;
interface Counts { imported: number; duplicates: number; rejected: number }

export async function readTextFile(file: File): Promise<string> {
  if (file.size > MAX) throw new UserError(tr('Dosya çok büyük (en fazla 5 MB).'));
  const text = await file.text();
  // Resim, arşiv veya program: tablo ve yedek dosyasında sıfır baytı olmaz
  if (text.includes('\0')) throw new UserError(tr('Bu dosya okunamadı. CSV veya Kontak yedeği seçin.'));
  return text;
}

/** Kurala uymayan satır sayılır; bağlantı, oturum veya hesap sınırı sorunu işi durdurur. */
async function post(kind: RecordKind, path: string, body: object, counts: Counts): Promise<boolean> {
  try {
    await send(kind, 'POST', path, body);
    counts.imported++;
    return true;
  } catch (e) {
    const rejected = e instanceof ApiError ? e.status === 400 : e instanceof RuleError;
    if (!rejected) throw e;
    counts.rejected++;
    return false;
  }
}
const iso = (local: string | null) => (local ? new Date(local).toISOString() : null);
const summary = (counts: Counts, format: string) => core<string>('importSummary', { ...counts, format });
const kms = (data: FleetData, vehicleId: string) => new Set(data.entries.filter((e) => e.vehicle_id === vehicleId).map((e) => e.odometer_km as number));

async function addFills(rows: Row[], vehicleId: string, seen: Set<number>, counts: Counts): Promise<void> {
  for (const row of rows) {
    if (seen.has(row.odometerKm)) { counts.duplicates++; continue; }
    if (await post('fuel', '/fuel-entries', { ...row, vehicleId }, counts)) seen.add(row.odometerKm);
  }
}

export async function importCsv(text: string, vehicleId: string, data: FleetData): Promise<string> {
  const parsed = core<{ format: string; skipped: number; rows: Row[] }>('parseCsv', { text });
  if (!parsed.rows.length) throw new UserError(tr('Geçerli yakıt satırı bulunamadı. Fuelio/Drivvo CSV dosyası veya Tarih;KM;Litre;Birim Fiyat;Tutar;İstasyon biçimi desteklenir.'));
  const counts = { imported: 0, duplicates: 0, rejected: parsed.skipped };
  await addFills(parsed.rows, vehicleId, kms(data, vehicleId), counts);
  return summary(counts, parsed.format);
}

export const expenseKey = (category: string, amount: number, when: string): string => {
  const d = new Date(when);
  return `${category}|${amount.toFixed(2)}|${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()}`;
};
const plateKey = (plate: string) => plate.replaceAll(' ', '').toUpperCase();

/** Kimlikler yeniden üretilir; dosyadaki sahip ve fotoğraf alanları yok sayılır. */
export async function restoreBackup(text: string, data: FleetData): Promise<{ message: string; vehicleId: string }> {
  const b = core<{ vehicle: Row; entries: Row[]; expenses: Row[]; reminders: Row[]; invalid: number }>('parseBackup', { text });
  const known = data.vehicles.find((v) => plateKey(v.plate) === plateKey(b.vehicle.plate));
  const { name, plate, fuelType, initialKm, tankCapacityLiters, monthlyBudget } = b.vehicle;
  const vehicleId: string = known?.id ?? (await send('vehicle', 'POST', '/vehicles', { name, plate, fuelType, initialKm, tankCapacityLiters, monthlyBudget })).vehicle.id;
  const counts = { imported: 0, duplicates: 0, rejected: b.invalid };

  const mine = (rows: Row[]) => rows.filter((r) => r.vehicle_id === vehicleId);
  await addFills(b.entries.map((e) => ({
    odometerKm: e.odometerKm, liters: e.liters, pricePerLiter: e.pricePerLiter, totalCost: e.totalCost, isFullTank: e.isFullTank, recordedAt: iso(e.recordedAt),
    isReserveLightOn: e.isReserveLightOn, isUttsVerified: e.isUttsVerified, drivingCondition: e.drivingCondition, fuelSubType: e.fuelSubType, stationName: e.stationName, notes: e.notes,
  })), vehicleId, kms(data, vehicleId), counts);

  const expenses = new Set(mine(data.expenses).map((x) => expenseKey(x.category, x.amount, x.recorded_at)));
  for (const x of b.expenses) {
    const key = expenseKey(x.category, x.amount, x.recordedAt);
    if (expenses.has(key)) { counts.duplicates++; continue; }
    expenses.add(key);
    await post('expense', '/expenses', { vehicleId, category: x.category, title: x.title, amount: x.amount, recordedAt: iso(x.recordedAt), odometerKm: x.odometerKm, notes: x.notes }, counts);
  }
  const reminders = new Set(mine(data.reminders).map((r) => `${r.type}|${r.title}`));
  for (const r of b.reminders) {
    const key = `${r.type}|${r.title}`;
    if (r.isCompleted || reminders.has(key)) { counts.duplicates++; continue; }
    reminders.add(key);
    await post('reminder', '/reminders', { vehicleId, type: r.type, title: r.title, targetKm: r.targetKm, targetDate: iso(r.targetDate), intervalKm: r.intervalKm, intervalMonths: r.intervalMonths, notes: r.notes }, counts);
  }
  return { message: summary(counts, 'backup'), vehicleId };
}

export const fileStem = (plate: string): string => plate.toUpperCase().replace(/[^A-Z0-9]+/g, '_').replace(/^_+|_+$/g, '') || 'arac';
