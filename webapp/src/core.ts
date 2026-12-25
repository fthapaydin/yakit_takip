/** `core/core.dart` köprüsü: hesap, biçim ve çeviri kuralları mobil uygulamayla aynıdır. */
interface CoreBridge {
  call(name: string, payload: string): string;
  tr(text: string, args: string[]): string;
  trServer(text: string): string;
  number(kind: string, value: number, unit: string | null): string;
  date(kind: string, iso: string): string;
  parse(kind: string, raw: string): number | null;
  setLanguage(code: string): void;
  plate(raw: string): string;
  searchKey(raw: string): string;
}
declare global {
  interface Window { kontakCore: CoreBridge }
}

export type Language = 'tr' | 'en';
export type Row = Record<string, any>;
export interface Option { code: string; label: string }

export class UserError extends Error {}
/** Kayıt kuralına uymayan değer; sunucuya gönderilmez. */
export class RuleError extends UserError {}

const bridge = () => window.kontakCore;

export function core<T>(name: string, payload: object = {}): T {
  const result = JSON.parse(bridge().call(name, JSON.stringify(payload)));
  if (result.error) throw new UserError(result.error);
  return result.ok as T;
}

let limits: Record<Limit, number> | undefined;
/** Alan uzunlukları mobil uygulamayla ve sunucuyla aynıdır. */
export const limit = (field: Limit): number => (limits ??= core<Catalog>('catalog').limits)[field];

export const tr = (text: string, args: unknown[] = []): string => bridge().tr(text, args.map(String));
export const trServer = (text: string): string => bridge().trServer(text);
export const setCoreLanguage = (code: Language): void => bridge().setLanguage(code);

/** Sayı ile birimi ayrı satırlara düşmesin diye aradaki boşluk bölünmezdir. */
const n = (kind: string) => (value: number, unit?: string) => bridge().number(kind, value, unit ?? null).replaceAll(' ', '\u00a0');
const d = (kind: string) => (iso: string) => bridge().date(kind, iso);
export const fmt = {
  integer: n('integer'), km: n('km'), money: n('money'), unitPrice: n('unitPrice'), volume: n('volume'),
  per100: n('per100'), costPerKm: n('costPerKm'), decimal: n('decimal'), whole: n('whole'),
  dateTime: d('dateTime'), date: d('date'), shortDate: d('shortDate'), shortMonth: d('shortMonth'), month: d('month'),
};
export const plateText = (raw: string): string => bridge().plate(raw);
export const searchKey = (raw: string): string => bridge().searchKey(raw);
export const parseInteger = (raw: string): number | null => bridge().parse('integer', raw) ?? null;
export const parseDecimal = (raw: string): number | null => bridge().parse('decimal', raw) ?? null;

export interface Vehicle {
  id: string; owner_id: string; name: string; plate: string; vehicle_type?: string; fuel_type: string;
  initial_km: number; tank_capacity_liters: number | null; monthly_budget?: number | null; created_at: string;
}
export interface Driver { id: string; full_name: string; phone: string | null; note: string | null }
export interface Anomaly { title: string; detail: string; critical: boolean }
export interface Fill {
  id: string; vehicleId: string; driverId: string | null; driverName: string | null; odometerKm: number;
  liters: number; pricePerLiter: number; totalCost: number; isFullTank: boolean; isReserveLightOn: boolean;
  isUttsVerified: boolean; drivingCondition: string; imageCapturedAt: string | null; fuelSubType: string | null;
  fuelSubTypeLabel: string | null; stationName: string | null; notes: string | null; recordedAt: string;
  hasPhoto: boolean; isBaseline: boolean; distanceDeltaKm: number | null; consumption: number | null;
  consumptionDelta: number | null; costDelta: number | null; costPerKm: number | null; anomalies: Anomaly[];
}
export interface Expense {
  id: string; category: string; categoryLabel: string; title: string; displayTitle: string; amount: number;
  odometerKm: number | null; notes: string | null; recordedAt: string; hasPhoto: boolean;
}
export interface Reminder {
  id: string; type: string; displayTitle: string; targetKm: number | null; targetDate: string | null;
  intervalKm: number | null; intervalMonths: number | null; isCompleted: boolean; status: string;
  overdue: boolean; dueSoon: boolean; progress: number | null;
}
export interface CostShare { category: string | null; label: string; amount: number; share: number }
export interface Summary {
  entries: number; distanceKm: number; liters: number; fuelCost: number; expenseCost: number;
  uttsCost: number; uttsVat: number; consumption: number | null; estimated: boolean; cityConsumption: number | null;
  highwayConsumption: number | null; costPerKm: number | null; ownershipPerKm: number | null;
}
export interface VehicleView {
  currentKm: number; summary: Summary; analyzed: Fill[]; expenses: Expense[]; reminders: Reminder[];
  months: { date: string; fuel: number; expense: number }[];
  trend: { label: string; km: number; value: number }[];
  prices: { label: string; value: number }[];
  budget: { amount: number; ratio: number; level: 'calm' | 'near' | 'over'; headline: string } | null;
  years: number[];
  pace: { current: number; previous: number } | null;
  shares: CostShare[];
  rangeKm: number | null;
  stations: { name: string; fills: number; liters: number; unitPrice: number; consumption: number | null }[];
  drivers: { name: string; fills: number; distanceKm: number; liters: number; cost: number; consumption: number | null }[];
  passport: { logs: number; photoPercent: number; ordered: boolean; cleanPercent: number; firstKm: number | null; lastKm: number | null; spanKm: number; maintenance: number };
}
export interface FleetRow {
  vehicleId: string; km: number; distanceKm: number; liters: number; fuelCost: number; expenseCost: number;
  consumption: number | null; overdue: number;
}
export type Limit = 'email' | 'password' | 'personName' | 'vehicleName' | 'plate' | 'phone' | 'driverNote' | 'station' | 'title' | 'notes' | 'glovebox' | 'gloveboxNotes';
export interface Catalog {
  version: string;
  limits: Record<Limit, number>;
  releases: { version: string; date: string; changes: [string, string][] }[];
  storeUrl: string;
  vehicleTypes: Option[];
  fuelTypes: (Option & { unit: string; dual: boolean })[];
  drivingConditions: Option[];
  expenseCategories: (Option & { storedTitle: string })[];
  reminderTypes: (Option & { storedTitle: string; intervalKm: number | null; intervalMonths: number | null })[];
  tireSeasons: Option[];
}
