import crypto from 'node:crypto';
import http from 'node:http';
import net from 'node:net';
import type { DatabaseSync } from 'node:sqlite';
import { AuthGuard } from './auth_guard.ts';
import { decodeJpeg } from './jpeg.ts';
import { createStaticSite } from './static_site.ts';
import {
  DUMMY_HASH,
  generateRecoveryKey,
  hashSecret,
  normalizeRecoveryKey,
  signJwt,
  validatePasswordPolicy,
  verifyJwt,
  verifySecret,
} from './security.ts';

interface RateWindow {
  count: number;
  resetAt: number;
}

export interface ApiServerOptions {
  db: DatabaseSync;
  jwtSecret: string;
  /** Virgülle ayrılmış izinli origin listesi; boşsa CORS başlığı gönderilmez (mobil istemci için gerekmez). */
  allowedOrigins?: string;
  /**
   * Sunucunun önündeki güvenilir ters proxy sayısı (yoksa 0). X-Forwarded-For
   * sağdan bu kadar adım okunur; soldaki değerleri istemci uydurabilir.
   */
  trustedProxies?: number;
  /** Hesap başına toplam görsel alanı (bayt). */
  imageQuotaBytes?: number;
  /** Uygulamaya bildirilen sürümler (spec 18); verilmezse sürüm kontrolü etkisizdir. */
  appVersions?: AppVersions;
  /** Derlenmiş web uygulamasının klasörü (`webapp/dist`); verilmezse yalnızca API sunulur. */
  webRoot?: string;
  /** Doğrulama kodunu e-postayla gönderir; verilmezse hesap doğrulamasız açılır. */
  sendCode?: (email: string, code: string, language: 'tr' | 'en') => Promise<void>;
}

/** Kayıt kodunun ömrü ve deneme hakkı (spec 23 §1). */
export const CODE_MINUTES = 15;
const CODE_ATTEMPTS = 5;
const RESEND_WAIT_MS = 60_000;

export interface AppVersions {
  latest: string | null;
  minimum: string | null;
}

/** Beklenen (istemciye gösterilebilir) hatalar. Diğer her şey 500 + sunucu logu. */
class HttpError extends Error {
  readonly status: number;
  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}

const EMAIL_RE = /^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$/;
const MAX_IMAGE_BYTES = 1024 * 1024;
const DEFAULT_IMAGE_QUOTA_BYTES = 500 * 1024 * 1024;
const MAX_BODY_BYTES = 64 * 1024;
/** Base64 görsel (4/3 oranında büyür) + kayıt alanları. */
const MAX_IMAGE_BODY_BYTES = Math.ceil((MAX_IMAGE_BYTES * 4) / 3) + MAX_BODY_BYTES;
/** Sınırı aşan gövde bu boyuta kadar saklanmadan okunur, sonra bağlantı kesilir. */
const MAX_DRAIN_BYTES = 8 * 1024 * 1024;
const MAX_LIST_LIMIT = 500;
const TIRE_SEASONS = ['summer', 'winter', 'all_season'];
const FUEL_TYPES = ['diesel', 'gasoline', 'lpg', 'lpg_gasoline', 'hybrid', 'electric'];
const VEHICLE_TYPES = ['car', 'motorcycle', 'commercial'];
// Mobil istemcideki ExpenseCategory / ReminderType kodlarıyla birebir aynı olmalıdır
const EXPENSE_CATEGORIES = [
  'maintenance', 'repair', 'tire', 'inspection', 'mtv', 'traffic_insurance',
  'kasko', 'toll', 'wash_parking', 'other',
];
const REMINDER_TYPES = [
  'periodic_service', 'tuvturk_inspection', 'traffic_insurance', 'kasko', 'mtv',
  'timing_belt', 'tire_change', 'custom',
];
const FUEL_SUB_TYPES = ['lpg', 'gasoline', 'electric'];
const PLATE_RE = /^[\p{L}\p{N}][\p{L}\p{N} -]{2,14}[\p{L}\p{N}]$/u;
const PHONE_RE = /^[0-9+()\-./ ]+$/;
/** Bir hesaptaki kayıt sayısı (`InputLimits.records` ile aynı, spec 20 §3). */
const ACCOUNT_LIMITS = {
  vehicles: { max: 200, error: 'En fazla 200 araç eklenebilir.' },
  drivers: { max: 200, error: 'En fazla 200 sürücü eklenebilir.' },
  fuel_entries: { max: 20000, error: 'En fazla 20000 yakıt kaydı tutulabilir. Eski kayıtları yedekleyip silin.' },
  vehicle_expenses: { max: 20000, error: 'En fazla 20000 gider tutulabilir. Eski kayıtları yedekleyip silin.' },
  service_reminders: { max: 1000, error: 'En fazla 1000 hatırlatıcı tutulabilir. Tamamlananları silin.' },
};
const DRIVING_CONDITIONS = ['mixed', 'city', 'highway'];
const FUEL_ENTRY_COLUMNS = `id, vehicle_id, owner_id, driver_id, odometer_km, liters,
  price_per_liter, total_cost, is_full_tank, fuel_sub_type, station_name, notes,
  is_reserve_light, is_utts_verified, driving_condition, image_captured_at,
  recorded_at, created_at, (odometer_image_base64 IS NOT NULL) AS has_image,
  (SELECT d.full_name FROM drivers d WHERE d.id = fuel_entries.driver_id) AS driver_name`;

// ---- Doğrulama yardımcıları -------------------------------------------------

/** Görünmeyen denetim ve yazı yönü karakterleri: ekranda başka metin gibi görünmeyi sağlar. */
const HIDDEN = /[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F-\u009F\u200B\u200E\u200F\u202A-\u202E\u2060-\u2069\uFEFF]/g;

/** Kurallar `lib/core/validators/record_rules.dart` ile aynıdır (spec 20 §2). */
function cleanText(value: unknown, multiline = false): string {
  if (value == null) return '';
  if (typeof value !== 'string') throw new HttpError(400, 'Geçersiz metin.');
  const visible = value.replace(HIDDEN, '');
  return (multiline ? visible.replace(/\r\n/g, '\n') : visible.replace(/[\r\n\t\u2028\u2029]+/g, ' ')).trim();
}

/** Sayı metin olarak kabul edilmez; eksik değer NaN olur ve aralık denetimine takılır. */
const num = (value: unknown): number => (typeof value === 'number' ? value : NaN);

function optText(value: unknown, max: number, field: string, multiline = false): string | null {
  const s = cleanText(value, multiline);
  if (s.length > max) throw new HttpError(400, `${field} en fazla ${max} karakter olabilir.`);
  return s || null;
}

function strictBool(value: unknown, fallback: boolean): boolean {
  if (value === undefined || value === null) return fallback;
  if (typeof value === 'boolean') return value;
  if (value === 1 || value === 'true' || value === '1') return true;
  if (value === 0 || value === 'false' || value === '0') return false;
  throw new HttpError(400, 'Geçersiz mantıksal (true/false) değer.');
}

function parseDate(value: unknown, field: string, allowFutureHours = 24): string {
  if (value == null || value === '') return new Date().toISOString();
  const d = new Date(typeof value === 'string' ? value : NaN);
  if (Number.isNaN(d.getTime())) throw new HttpError(400, `${field} geçerli bir tarih değil.`);
  if (d.getTime() > Date.now() + allowFutureHours * 3_600_000) {
    throw new HttpError(400, `${field} gelecekte olamaz.`);
  }
  if (d.getUTCFullYear() < 1980) throw new HttpError(400, `${field} çok eski.`);
  return d.toISOString();
}

function optInt(value: unknown, min: number, max: number, field: string): number | null {
  if (value == null || value === '') return null;
  const n = num(value);
  if (!Number.isInteger(n) || n < min || n > max) {
    throw new HttpError(400, `${field} ${min} ile ${max} arasında tam sayı olmalıdır.`);
  }
  return n;
}

interface VehicleInput {
  name: string;
  plate: string;
  fuelType: string;
  /** undefined: istemci araç türünü bilmiyor, kayıtlı değer korunur. */
  vehicleType: string | undefined;
  initialKm: number;
  tankCapacity: number | null;
  /** undefined: istemci bütçeyi bilmiyor, kayıtlı değer korunur. */
  monthlyBudget: number | null | undefined;
}

function validateVehicle(body: Record<string, unknown>): VehicleInput {
  const name = cleanText(body.name);
  const plate = cleanText(body.plate).toUpperCase();
  const fuelType = String(body.fuelType ?? 'diesel');
  const initialKm = num(body.initialKm ?? 0);
  const tankCapacity = body.tankCapacityLiters != null ? num(body.tankCapacityLiters) : null;

  if (name.length < 2 || name.length > 60 || plate.length > 16 || !PLATE_RE.test(plate)) {
    throw new HttpError(400, 'Araç adı (2-60) ve plaka (4-16 karakter) zorunludur.');
  }
  const vehicleType = body.vehicleType == null ? undefined : String(body.vehicleType);
  if (vehicleType !== undefined && !VEHICLE_TYPES.includes(vehicleType)) throw new HttpError(400, 'Geçersiz araç türü.');
  if (!FUEL_TYPES.includes(fuelType)) throw new HttpError(400, 'Geçersiz yakıt türü.');
  if (!Number.isInteger(initialKm) || initialKm < 0 || initialKm > 9_999_999) {
    throw new HttpError(400, 'Başlangıç kilometresi 0 ile 9.999.999 arasında tam sayı olmalıdır.');
  }
  if (tankCapacity != null && (!Number.isFinite(tankCapacity) || tankCapacity < 2 || tankCapacity > 1500)) {
    throw new HttpError(400, 'Depo kapasitesi 2 ile 1.500 L arasında olmalıdır.');
  }
  const monthlyBudget = body.monthlyBudget == null ? (body.monthlyBudget as null | undefined) : num(body.monthlyBudget);
  if (monthlyBudget != null && (!Number.isFinite(monthlyBudget) || monthlyBudget < 1 || monthlyBudget > 10_000_000)) {
    throw new HttpError(400, 'Aylık bütçe 1,00 ₺ ile 10.000.000,00 ₺ arasında olmalıdır.');
  }
  return { name, plate, fuelType, vehicleType, initialKm, tankCapacity, monthlyBudget };
}

interface ExpenseInput {
  category: string;
  title: string;
  amount: number;
  odometerKm: number | null;
  notes: string | null;
  recordedAt: string;
}

const TEN_YEARS_MS = 10 * 365 * 24 * 3_600_000;

function validateExpense(body: Record<string, unknown>): ExpenseInput {
  const category = String(body.category ?? 'other');
  const title = cleanText(body.title);
  const amount = num(body.amount);
  const odometerKm = optInt(body.odometerKm, 0, 9_999_999, 'Kilometre');
  const notes = optText(body.notes, 500, 'Not', true);
  const recordedAt = parseDate(body.recordedAt, 'Masraf tarihi');

  if (!EXPENSE_CATEGORIES.includes(category)) throw new HttpError(400, 'Geçersiz masraf kategorisi.');
  if (!title || title.length > 80) throw new HttpError(400, 'Masraf başlığı 1-80 karakter olmalıdır.');
  if (!Number.isFinite(amount) || amount < 1 || amount > 10_000_000) {
    throw new HttpError(400, 'Tutar 1,00 ₺ ile 10.000.000,00 ₺ arasında olmalıdır.');
  }
  if (Date.parse(recordedAt) < Date.now() - TEN_YEARS_MS) {
    throw new HttpError(400, 'Masraf tarihi en fazla 10 yıl geriye girilebilir.');
  }
  return { category, title, amount, odometerKm, notes, recordedAt };
}

interface FuelEntryInput {
  odometerKm: number;
  liters: number;
  pricePerLiter: number;
  totalCost: number;
  isFullTank: number;
  fuelSubType: string | null;
  driverId: string | null;
  stationName: string | null;
  notes: string | null;
  isReserveLight: number;
  isUttsVerified: number;
  drivingCondition: string;
  imageCapturedAt: string | null;
  recordedAt: string;
}

/** Sınırı aşan adres hiçbir hesapla eşleşmez; deneme sayacında uzun anahtar olarak da yer tutmaz. */
function accountEmail(value: unknown): string {
  const email = String(value ?? '').trim().toLowerCase();
  return email.length > 254 ? '' : email;
}

/** POST ve PUT için ortak yakıt kaydı doğrulaması (NaN dahil tüm değerler kontrol edilir). */
function validateFuelEntry(body: Record<string, unknown>): FuelEntryInput {
  const odometerKm = num(body.odometerKm);
  const liters = num(body.liters);
  const pricePerLiter = num(body.pricePerLiter);
  const totalCost = num(body.totalCost);
  if (!Number.isInteger(odometerKm) || odometerKm < 0 || odometerKm > 9_999_999) {
    throw new HttpError(400, 'Kilometre 0 ile 9.999.999 arasında tam sayı olmalıdır.');
  }
  if (!Number.isFinite(liters) || liters < 0.5 || liters > 1500) {
    throw new HttpError(400, 'Yakıt miktarı 0,50 L ile 1.500,00 L arasında olmalıdır.');
  }
  if (!Number.isFinite(pricePerLiter) || pricePerLiter < 1 || pricePerLiter > 500) {
    throw new HttpError(400, 'Birim fiyat 1,00 ₺ ile 500,00 ₺ arasında olmalıdır.');
  }
  if (!Number.isFinite(totalCost) || totalCost < 1 || totalCost > 10_000_000) {
    throw new HttpError(400, 'Toplam tutar 1,00 ₺ ile 10.000.000,00 ₺ arasında olmalıdır.');
  }
  const fuelSubType = optText(body.fuelSubType, 32, 'Yakıt alt türü');
  if (fuelSubType && !FUEL_SUB_TYPES.includes(fuelSubType)) throw new HttpError(400, 'Geçersiz yakıt türü.');
  return {
    odometerKm,
    liters,
    pricePerLiter,
    totalCost,
    isFullTank: strictBool(body.isFullTank, true) ? 1 : 0,
    fuelSubType,
    driverId: optText(body.driverId, 64, 'Şoför'),
    stationName: optText(body.stationName, 80, 'İstasyon adı'),
    notes: optText(body.notes, 500, 'Not', true),
    isReserveLight: strictBool(body.isReserveLightOn, false) ? 1 : 0,
    isUttsVerified: strictBool(body.isUttsVerified, false) ? 1 : 0,
    drivingCondition: drivingCondition(body.drivingCondition),
    imageCapturedAt: body.imageCapturedAt ? parseDate(body.imageCapturedAt, 'Fotoğraf zamanı') : null,
    recordedAt: parseDate(body.recordedAt, 'Kayıt tarihi'),
  };
}

function drivingCondition(value: unknown): string {
  if (value == null || value === '') return 'mixed';
  const v = String(value);
  if (!DRIVING_CONDITIONS.includes(v)) throw new HttpError(400, 'Geçersiz sürüş koşulu.');
  return v;
}

/** IPv6'da bir abone 2^64 adres kullanabilir: sayaç adrese değil, ilk 64 bite bakar. */
export function clientNetwork(ip: string): string {
  const v4 = /^::ffff:(\d+\.\d+\.\d+\.\d+)$/i.exec(ip);
  if (v4) return v4[1];
  if (!net.isIPv6(ip)) return ip;
  const [head, tail = ''] = ip.split('%')[0].split('::');
  const left = head.split(':').filter(Boolean);
  const right = tail.split(':').filter(Boolean);
  const gap = ip.includes('::') ? Array<string>(Math.max(0, 8 - left.length - right.length)).fill('0') : [];
  const network = [...left, ...gap, ...right].slice(0, 4).map((p) => parseInt(p, 16).toString(16));
  return [...network, ':/64'].join(':');
}

/** TRUST_PROXY: boş/false → 0, true → 1, sayı → o kadar proxy. */
export function parseTrustedProxies(raw: string | undefined): number {
  const value = raw?.trim().toLowerCase() ?? '';
  if (value === '' || value === 'false') return 0;
  if (value === 'true') return 1;
  const hops = Number(value);
  if (!Number.isInteger(hops) || hops < 0 || hops > 5) {
    throw new Error('TRUST_PROXY true, false veya 0-5 arasında bir sayı olmalıdır.');
  }
  return hops;
}

/** APP_LATEST_VERSION / APP_MIN_VERSION. Yanlış değer kullanıcıları kilitleyebileceği için başlangıçta reddedilir. */
export function parseAppVersions(latestRaw: string | undefined, minimumRaw: string | undefined): AppVersions {
  const parse = (raw: string | undefined, name: string): string | null => {
    const value = raw?.trim() ?? '';
    if (value === '') return null;
    if (!/^\d{1,4}\.\d{1,4}\.\d{1,4}$/.test(value)) throw new Error(`${name} 1.2.0 biçiminde olmalıdır.`);
    return value;
  };
  const latest = parse(latestRaw, 'APP_LATEST_VERSION');
  const minimum = parse(minimumRaw, 'APP_MIN_VERSION');
  if (minimum && !latest) throw new Error('APP_MIN_VERSION için APP_LATEST_VERSION da gereklidir.');
  if (minimum && latest) {
    const a = minimum.split('.').map(Number);
    const b = latest.split('.').map(Number);
    const i = a.findIndex((n, k) => n !== b[k]);
    if (i >= 0 && a[i] > b[i]) throw new Error('APP_MIN_VERSION, APP_LATEST_VERSION değerinden büyük olamaz.');
  }
  return { latest, minimum };
}

function listLimit(url: URL, fallback = 200): { limit: number; offset: number } {
  const whole = (name: string): number => Math.trunc(Number(url.searchParams.get(name))) || 0;
  const limit = Math.min(Math.max(whole('limit') || fallback, 1), MAX_LIST_LIMIT);
  const offset = Math.min(Math.max(whole('offset'), 0), 1_000_000);
  return { limit, offset };
}

// ---- Sunucu ----------------------------------------------------------------

export function createApiServer(options: ApiServerOptions): http.Server {
  const { db, jwtSecret } = options;
  const allowedOrigins = new Set(
    (options.allowedOrigins ?? process.env.ALLOWED_ORIGINS ?? '')
      .split(',')
      .map((o) => o.trim())
      .filter((o) => o && o !== '*'),
  );
  const trustedProxies = options.trustedProxies ?? parseTrustedProxies(process.env.TRUST_PROXY);
  const appVersions =
    options.appVersions ?? parseAppVersions(process.env.APP_LATEST_VERSION, process.env.APP_MIN_VERSION);
  const imageQuotaBytes = options.imageQuotaBytes ?? DEFAULT_IMAGE_QUOTA_BYTES;

  const webRoot = options.webRoot ?? process.env.WEB_ROOT?.trim();
  const site = webRoot ? createStaticSite(webRoot) : null;

  const pageBuckets = new Map<string, RateWindow>();
  const generalBuckets = new Map<string, RateWindow>();
  const mailBuckets = new Map<string, RateWindow>();
  const authGuard = new AuthGuard();

  // Süresi dolmuş limit pencerelerini ve iptal edilmiş jetonları periyodik temizle
  const janitor = setInterval(() => {
    const now = Date.now();
    for (const buckets of [generalBuckets, pageBuckets, mailBuckets]) {
      for (const [k, v] of buckets) if (v.resetAt <= now) buckets.delete(k);
    }
    authGuard.sweep(now);
    db.prepare('DELETE FROM revoked_tokens WHERE expires_at < ?').run(Math.floor(now / 1000));
    db.prepare('DELETE FROM pending_registrations WHERE expires_at < ?').run(now);
  }, 5 * 60_000);
  janitor.unref();

  function setSecurityHeaders(req: http.IncomingMessage, res: http.ServerResponse): void {
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('X-Frame-Options', 'DENY');
    res.setHeader('Referrer-Policy', 'no-referrer');
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('Content-Security-Policy', "default-src 'none'; frame-ancestors 'none'");
    if (process.env.NODE_ENV === 'production') {
      res.setHeader('Strict-Transport-Security', 'max-age=31536000; includeSubDomains');
    }
    const origin = req.headers.origin;
    if (origin && allowedOrigins.has(origin)) {
      res.setHeader('Access-Control-Allow-Origin', origin);
      res.setHeader('Vary', 'Origin');
      res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, DELETE, OPTIONS');
      res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    }
  }

  function sendJson(res: http.ServerResponse, status: number, payload: Record<string, unknown>): void {
    res.statusCode = status;
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    res.end(JSON.stringify(payload));
  }

  function hit(map: Map<string, RateWindow>, key: string, max: number, windowMs: number): boolean {
    const now = Date.now();
    const current = map.get(key);
    if (!current || current.resetAt <= now) {
      map.set(key, { count: 1, resetAt: now + windowMs });
      return true;
    }
    current.count += 1;
    return current.count <= max;
  }

  function assertAllowed(allowed: boolean): void {
    if (!allowed) {
      throw new HttpError(429, 'Çok fazla deneme yapıldı. Lütfen 15 dakika sonra tekrar deneyiniz.');
    }
  }

  function clientIp(req: http.IncomingMessage): string {
    const socketIp = req.socket.remoteAddress ?? 'unknown';
    if (trustedProxies === 0) return clientNetwork(socketIp);
    const header = req.headers['x-forwarded-for'];
    const chain = (Array.isArray(header) ? header.join(',') : (header ?? '')).split(',');
    const candidate = chain.at(-trustedProxies)?.trim() ?? '';
    return clientNetwork(net.isIP(candidate) ? candidate : socketIp);
  }

  async function readJsonBody(
    req: http.IncomingMessage,
    maxBytes = MAX_BODY_BYTES,
  ): Promise<Record<string, unknown>> {
    if (!/^application\/json\b/i.test(req.headers['content-type'] ?? '')) {
      req.resume();
      throw new HttpError(415, 'İstek türü application/json olmalıdır.');
    }
    return new Promise((resolve, reject) => {
      const chunks: Buffer[] = [];
      let total = 0;
      req.on('data', (chunk: Buffer) => {
        total += chunk.length;
        if (total > maxBytes) {
          // Saklamadan okumaya devam et: hemen kapatılırsa istemci 413'ü göremez
          chunks.length = 0;
          if (total > MAX_DRAIN_BYTES) req.destroy();
          return;
        }
        chunks.push(chunk);
      });
      req.on('end', () => {
        if (total > maxBytes) {
          reject(new HttpError(413, 'İstek çok büyük.'));
          return;
        }
        if (chunks.length === 0) {
          resolve({});
          return;
        }
        try {
          const parsed = JSON.parse(Buffer.concat(chunks).toString('utf8'));
          if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
            resolve(parsed as Record<string, unknown>);
          } else {
            reject(new HttpError(400, 'Geçersiz JSON gövdesi.'));
          }
        } catch {
          reject(new HttpError(400, 'Geçersiz JSON formatı.'));
        }
      });
      req.on('error', reject);
      req.on('close', () => reject(new HttpError(400, 'İstek yarıda kesildi.')));
    });
  }

  function isWebClient(req: http.IncomingMessage): boolean {
    return req.headers['x-kontak-client'] === 'web';
  }

  function isLocalHost(req: http.IncomingMessage): boolean {
    const host = (req.headers.host ?? '').replace(/:\d+$/, '');
    return host === 'localhost' || host === '127.0.0.1';
  }

  /** `__Host-` öneki: çerezi başka alt alan adı yazamaz, HTTPS dışında kabul edilmez. */
  function sessionCookieName(req: http.IncomingMessage): string {
    return isLocalHost(req) ? 'kontak_session' : '__Host-kontak_session';
  }

  function sessionCookie(req: http.IncomingMessage): string | null {
    for (const part of (req.headers.cookie ?? '').split(';')) {
      const [name, ...value] = part.trim().split('=');
      if (name === sessionCookieName(req)) return value.join('=') || null;
    }
    return null;
  }

  function setSessionCookie(req: http.IncomingMessage, res: http.ServerResponse, token: string, maxAge: number): void {
    // Safari yerel adreste Secure çerezi saklamaz; geliştirme dışında hep Secure
    const secure = isLocalHost(req) ? '' : ' Secure;';
    res.setHeader(
      'Set-Cookie',
      `${sessionCookieName(req)}=${token}; HttpOnly;${secure} SameSite=Strict; Path=/; Max-Age=${maxAge}`,
    );
  }

  /** Web'e jeton yalnızca çerezle gider, telefona yanıtın içinde. */
  function issueToken(
    req: http.IncomingMessage,
    res: http.ServerResponse,
    signed: { token: string; exp: number },
  ): { token?: string } {
    if (!isWebClient(req)) return { token: signed.token };
    setSessionCookie(req, res, signed.token, signed.exp - Math.floor(Date.now() / 1000));
    return {};
  }

  function authenticate(req: http.IncomingMessage): {
    userId: string;
    email: string;
    jti: string;
    exp: number;
  } | null {
    const header = req.headers.authorization;
    // Çerez tarayıcı tarafından kendiliğinden gönderilir; yalnızca kendi
    // sayfamızın ekleyebildiği başlıkla birlikte kabul edilir (CSRF)
    const token = header?.startsWith('Bearer ')
      ? header.slice('Bearer '.length).trim()
      : isWebClient(req)
        ? sessionCookie(req)
        : null;
    if (!token) return null;
    const decoded = verifyJwt(token, jwtSecret);
    if (!decoded) return null;

    if (db.prepare('SELECT jti FROM revoked_tokens WHERE jti = ?').get(decoded.jti)) return null;
    const user = db
      .prepare('SELECT token_version FROM users WHERE id = ?')
      .get(decoded.sub) as { token_version: number } | undefined;
    // Kullanıcı silinmiş veya şifre değişmiş → eski jeton geçersiz
    if (!user || Number(user.token_version) !== decoded.ver) return null;

    return { userId: decoded.sub, email: decoded.email, jti: decoded.jti, exp: decoded.exp };
  }

  function assertOwnedVehicle(vehicleId: string, userId: string): void {
    if (!db.prepare('SELECT 1 FROM vehicles WHERE id = ? AND owner_id = ?').get(vehicleId, userId)) {
      throw new HttpError(404, 'Araç bulunamadı.');
    }
  }

  function assertOwnedDriver(driverId: string | null, userId: string): void {
    if (driverId && !db.prepare('SELECT 1 FROM drivers WHERE id = ? AND owner_id = ?').get(driverId, userId)) {
      throw new HttpError(404, 'Şoför bulunamadı.');
    }
  }

  /** Görseli doğrular; boyut sınırını ve hesabın kalan alanını denetler. */
  function parseImage(value: unknown): { base64: string; bytes: number } | null {
    if (value == null || value === '') return null;
    const decoded = typeof value === 'string' ? decodeJpeg(value) : null;
    if (!decoded) throw new HttpError(400, 'Fotoğraf geçerli bir JPEG olmalıdır.');
    if (decoded.length > MAX_IMAGE_BYTES) throw new HttpError(413, 'Fotoğraf en fazla 1 MB olabilir.');
    return { base64: decoded.toString('base64'), bytes: decoded.length };
  }

  /** Yazma işlemiyle aynı transaction içinde çağrılır ki paralel istekler kotayı aşamasın. */
  function assertImageQuota(userId: string, addedBytes: number): void {
    const row = db
      .prepare(
        `SELECT (SELECT COALESCE(SUM(image_bytes), 0) FROM fuel_entries WHERE owner_id = ?)
              + (SELECT COALESCE(SUM(image_bytes), 0) FROM vehicle_expenses WHERE owner_id = ?) AS used`,
      )
      .get(userId, userId) as { used: number };
    if (Number(row.used) + addedBytes > imageQuotaBytes) {
      throw new HttpError(413, 'Fotoğraf alanınız doldu. Eski fotoğraflı kayıtları silip tekrar deneyin.');
    }
  }

  /** Yazma işlemiyle aynı transaction içinde çağrılır. */
  function assertRoom(table: keyof typeof ACCOUNT_LIMITS, userId: string): void {
    const { n } = db.prepare(`SELECT COUNT(*) AS n FROM ${table} WHERE owner_id = ?`).get(userId) as { n: number };
    if (Number(n) >= ACCOUNT_LIMITS[table].max) throw new HttpError(403, ACCOUNT_LIMITS[table].error);
  }

  /** Kronolojik km kontrolü + yazma işlemini tek atomik işlemde yapar (yarış koşulunu önler). */
  function inTransaction<T>(fn: () => T): T {
    db.exec('BEGIN IMMEDIATE');
    try {
      const out = fn();
      db.exec('COMMIT');
      return out;
    } catch (err) {
      db.exec('ROLLBACK');
      throw err;
    }
  }

  /** Aynı kilometrede dolum varsa: `other` yalnızca başka yakıt (LPG'li araç), `same` aynı yakıt (spec 24 §6). */
  function sameStop(vehicleId: string, userId: string, input: FuelEntryInput, excludeId: string): 'none' | 'other' | 'same' {
    const rows = db
      .prepare('SELECT fuel_sub_type AS fuel FROM fuel_entries WHERE vehicle_id = ? AND owner_id = ? AND id != ? AND odometer_km = ?')
      .all(vehicleId, userId, excludeId, input.odometerKm) as { fuel: string | null }[];
    if (!input.fuelSubType || !rows.length) return 'none';
    if (rows.some((r) => r.fuel === input.fuelSubType)) return 'same';
    return rows.some((r) => !r.fuel) ? 'none' : 'other';
  }

  function assertChronology(
    vehicleId: string,
    userId: string,
    input: FuelEntryInput,
    excludeId: string,
  ): void {
    const prevRow = db
      .prepare(
        `SELECT odometer_km FROM fuel_entries
         WHERE vehicle_id = ? AND owner_id = ? AND id != ? AND recorded_at <= ?
         ORDER BY recorded_at DESC, odometer_km DESC LIMIT 1`,
      )
      .get(vehicleId, userId, excludeId, input.recordedAt) as { odometer_km: number } | undefined;
    const nextRow = db
      .prepare(
        `SELECT odometer_km FROM fuel_entries
         WHERE vehicle_id = ? AND owner_id = ? AND id != ? AND recorded_at > ?
         ORDER BY recorded_at ASC, odometer_km ASC LIMIT 1`,
      )
      .get(vehicleId, userId, excludeId, input.recordedAt) as { odometer_km: number } | undefined;
    const previous = prevRow && Number(prevRow.odometer_km);
    const next = nextRow && Number(nextRow.odometer_km);
    const stop = input.odometerKm === previous || input.odometerKm === next
      ? sameStop(vehicleId, userId, input, excludeId)
      : 'none';
    if (stop === 'same') throw new HttpError(400, 'Bu kilometrede bu yakıtla dolum zaten var.');
    if (previous !== undefined && (input.odometerKm < previous || (input.odometerKm === previous && stop !== 'other'))) {
      throw new HttpError(
        400,
        `Girilen kilometre (${input.odometerKm}), önceki kayıttan (${previous}) büyük olmalıdır.`,
      );
    }
    if (next !== undefined && (input.odometerKm > next || (input.odometerKm === next && stop !== 'other'))) {
      throw new HttpError(
        400,
        `Girilen kilometre (${input.odometerKm}), sonraki tarihli kayıttan (${next}) küçük olmalıdır.`,
      );
    }
  }

  function deleteOwned(res: http.ServerResponse, table: string, id: string, userId: string): void {
    const result = db.prepare(`DELETE FROM ${table} WHERE id = ? AND owner_id = ?`).run(id, userId);
    if (Number(result.changes) === 0) throw new HttpError(404, 'Kayıt bulunamadı.');
    sendJson(res, 200, { deleted: true });
  }

  const keyed = (value: string): string => crypto.createHmac('sha256', jwtSecret).update(`kayit:${value}`).digest('base64url');

  /** Bir adrese saatte 5, bir ağdan saatte 20 ileti: başkasının kutusu doldurulamaz. */
  function assertMailAllowed(ip: string, email: string): void {
    if (!hit(mailBuckets, `ip:${ip}`, 20, 3_600_000) || !hit(mailBuckets, `to:${email}`, 5, 3_600_000)) {
      throw new HttpError(429, 'Çok fazla kod istendi. Lütfen bir saat sonra tekrar deneyiniz.');
    }
  }

  async function mailCode(email: string, code: string, language: unknown): Promise<void> {
    try {
      await options.sendCode!(email, code, language === 'en' ? 'en' : 'tr');
    } catch (err) {
      console.error('[e-posta] kod gönderilemedi:', err instanceof Error ? err.message : err);
      throw new HttpError(502, 'Doğrulama e-postası gönderilemedi. Biraz sonra tekrar deneyin.');
    }
  }

  const newCode = (): string => String(crypto.randomInt(0, 1_000_000)).padStart(6, '0');
  const ACCOUNT_EXISTS = 'Bu e-posta adresi ile kayıtlı bir hesap zaten mevcut.';

  /** Hesabı açar ve oturum verir. Kurtarma anahtarı yalnızca bu yanıtta görünür. */
  async function openAccount(
    req: http.IncomingMessage,
    res: http.ServerResponse,
    ip: string,
    account: { fullName: string; email: string; passwordHash: string },
  ): Promise<void> {
    const { fullName, email, passwordHash } = account;
    const id = crypto.randomUUID();
    const recoveryKey = generateRecoveryKey();
    const recoveryHash = await hashSecret(normalizeRecoveryKey(recoveryKey));
    const createdAt = new Date().toISOString();
    // INSERT OR IGNORE: eşzamanlı aynı e-posta kaydında ham UNIQUE hatası sızmaz
    const result = db
      .prepare(
        `INSERT OR IGNORE INTO users (id, full_name, email, password_hash, recovery_hash, created_at)
         VALUES (?, ?, ?, ?, ?, ?)`,
      )
      .run(id, fullName, email, passwordHash, recoveryHash, createdAt);
    if (Number(result.changes) === 0) throw new HttpError(409, ACCOUNT_EXISTS);
    db.prepare('DELETE FROM pending_registrations WHERE email = ?').run(email);
    authGuard.succeed(ip, email);
    const signed = signJwt(id, email, jwtSecret, 0);
    sendJson(res, 201, { user: { id, fullName, email, createdAt }, ...issueToken(req, res, signed), recoveryKey });
  }

  const server = http.createServer(async (req, res) => {
    setSecurityHeaders(req, res);
    if (req.method === 'OPTIONS') {
      res.statusCode = 204;
      res.end();
      return;
    }

    const ip = clientIp(req);
    if (site && !(req.url ?? '').startsWith('/api/')) {
      // Sayfa dosyaları API'nin istek hakkını tüketmesin
      if (!hit(pageBuckets, ip, 600, 60_000)) {
        sendJson(res, 429, { error: 'Çok fazla istek gönderildi. Lütfen kısa bir süre bekleyiniz.' });
        return;
      }
      site(req, res);
      return;
    }
    if (!hit(generalBuckets, ip, 300, 60_000)) {
      // Dosya aktaran istemci satır atlamak yerine bu kadar bekleyip sürdürür
      const wait = Math.ceil(((generalBuckets.get(ip)?.resetAt ?? Date.now()) - Date.now()) / 1000);
      res.setHeader('Retry-After', String(Math.max(1, wait)));
      sendJson(res, 429, { error: 'Çok fazla istek gönderildi. Lütfen kısa bir süre bekleyiniz.' });
      return;
    }

    const method = req.method ?? 'GET';
    let pathname = '';

    try {
      // `//` gibi bozuk adreslerde URL hata fırlatır; try dışında süreci çökertiyordu
      const parsedUrl = URL.parse(req.url ?? '/', 'http://localhost');
      if (!parsedUrl) throw new HttpError(400, 'Geçersiz istek adresi.');
      pathname = parsedUrl.pathname;

      if (method === 'GET' && pathname === '/api/v1/health') {
        sendJson(res, 200, { status: 'ok', service: 'yakit-takip-api' });
        return;
      }

      if (method === 'GET' && pathname === '/api/v1/app-version') {
        sendJson(res, 200, { ...appVersions });
        return;
      }

      // 1. KAYIT OL
      if (method === 'POST' && pathname === '/api/v1/auth/register') {
        const body = await readJsonBody(req);
        const fullName = cleanText(body.fullName);
        const email = accountEmail(body.email);
        const password = String(body.password ?? '');
        assertAllowed(authGuard.allowRegistration(ip));

        if (fullName.length < 3 || fullName.length > 80) {
          throw new HttpError(400, 'Ad Soyad 3 ile 80 karakter arasında olmalıdır.');
        }
        if (!EMAIL_RE.test(email)) {
          throw new HttpError(400, 'Geçerli bir e-posta adresi giriniz.');
        }
        const pwErr = validatePasswordPolicy(password, email);
        if (pwErr) throw new HttpError(400, pwErr);

        if (!options.sendCode) {
          await openAccount(req, res, ip, { fullName, email, passwordHash: await hashSecret(password) });
          return;
        }
        if (db.prepare('SELECT 1 FROM users WHERE email = ?').get(email)) throw new HttpError(409, ACCOUNT_EXISTS);
        assertMailAllowed(ip, email);
        // Kod girilene kadar hesap yoktur: adres başkasınca tutulamaz, girilen şifre yalnızca bu bilete bağlıdır
        const ticket = crypto.randomBytes(32).toString('base64url');
        const code = newCode();
        const passwordHash = await hashSecret(password);
        await mailCode(email, code, body.language);
        const now = Date.now();
        db.prepare(
          `INSERT INTO pending_registrations (ticket_hash, email, full_name, password_hash, code_hash, sent_at, expires_at)
           VALUES (?, ?, ?, ?, ?, ?, ?)`,
        ).run(keyed(ticket), email, fullName, passwordHash, keyed(`${ticket}:${code}`), now, now + CODE_MINUTES * 60_000);
        sendJson(res, 202, { verificationRequired: true, ticket, email, minutes: CODE_MINUTES });
        return;
      }

      if (method === 'POST' && (pathname === '/api/v1/auth/verify-email' || pathname === '/api/v1/auth/resend-code')) {
        const body = await readJsonBody(req);
        assertAllowed(authGuard.allowRegistration(ip));
        const ticket = typeof body.ticket === 'string' && body.ticket.length === 43 ? body.ticket : '';
        const row = db
          .prepare('SELECT * FROM pending_registrations WHERE ticket_hash = ? AND expires_at > ?')
          .get(keyed(ticket), Date.now()) as Record<string, unknown> | undefined;
        if (!row || !options.sendCode) throw new HttpError(410, 'Kodun süresi doldu. Yeniden kayıt olun.');
        const email = String(row.email);

        if (pathname.endsWith('/resend-code')) {
          if (Date.now() - Number(row.sent_at) < RESEND_WAIT_MS) {
            throw new HttpError(429, 'Yeni kod için bir dakika bekleyin.');
          }
          assertMailAllowed(ip, email);
          const code = newCode();
          await mailCode(email, code, body.language);
          const now = Date.now();
          db.prepare('UPDATE pending_registrations SET code_hash = ?, attempts = 0, sent_at = ?, expires_at = ? WHERE ticket_hash = ?')
            .run(keyed(`${ticket}:${code}`), now, now + CODE_MINUTES * 60_000, String(row.ticket_hash));
          sendJson(res, 200, { sent: true, minutes: CODE_MINUTES });
          return;
        }

        // Hak karşılaştırmadan önce düşer: aynı anda gelen istekler sınırı aşamaz
        const counted = db
          .prepare('UPDATE pending_registrations SET attempts = attempts + 1 WHERE ticket_hash = ? AND attempts < ?')
          .run(String(row.ticket_hash), CODE_ATTEMPTS);
        if (Number(counted.changes) === 0) throw new HttpError(429, 'Çok fazla hatalı kod girildi. Yeni kod isteyin.');
        const given = Buffer.from(keyed(`${ticket}:${String(body.code ?? '').replace(/\s/g, '')}`));
        if (!crypto.timingSafeEqual(given, Buffer.from(String(row.code_hash)))) {
          throw new HttpError(400, 'Kod hatalı. E-postanızdaki 6 haneyi yazın.');
        }
        await openAccount(req, res, ip, { fullName: String(row.full_name), email, passwordHash: String(row.password_hash) });
        return;
      }

      // 2. GİRİŞ YAP — var olan/olmayan hesap ayırt edilemez (aynı süre, aynı yanıt)
      if (method === 'POST' && pathname === '/api/v1/auth/login') {
        const body = await readJsonBody(req);
        const email = accountEmail(body.email);
        const password = String(body.password ?? '');
        assertAllowed(await authGuard.allow(ip, email));

        const row = db.prepare('SELECT * FROM users WHERE email = ?').get(email) as
          | Record<string, unknown>
          | undefined;
        const ok = await verifySecret(password, row ? String(row.password_hash) : DUMMY_HASH);
        if (!row || !ok) throw new HttpError(401, 'E-posta adresi veya şifre hatalı.');
        authGuard.succeed(ip, email);

        const signed = signJwt(String(row.id), String(row.email), jwtSecret, Number(row.token_version ?? 0));
        sendJson(res, 200, {
          user: { id: row.id, fullName: row.full_name, email: row.email, createdAt: row.created_at },
          ...issueToken(req, res, signed),
        });
        return;
      }

      // 3. ŞİFREMİ UNUTTUM (Kurtarma Anahtarı ile Güvenli Sıfırlama)
      if (method === 'POST' && pathname === '/api/v1/auth/forgot-password') {
        const body = await readJsonBody(req);
        const email = accountEmail(body.email);
        const recoveryKey = normalizeRecoveryKey(String(body.recoveryKey ?? ''));
        const newPassword = String(body.newPassword ?? '');
        assertAllowed(await authGuard.allow(ip, email));

        const pwErr = validatePasswordPolicy(newPassword, email);
        if (pwErr) throw new HttpError(400, pwErr);

        const row = db.prepare('SELECT * FROM users WHERE email = ?').get(email) as
          | Record<string, unknown>
          | undefined;
        const ok = await verifySecret(recoveryKey, row ? String(row.recovery_hash) : DUMMY_HASH);
        if (!row || !ok) throw new HttpError(401, 'E-posta veya kurtarma anahtarı doğrulanamadı.');
        authGuard.succeed(ip, email);

        // Kurtarma anahtarı tek kullanımlıktır: yenisi üretilir; tüm eski oturumlar kapanır
        const nextRecoveryKey = generateRecoveryKey();
        const [nextPwHash, nextRecoveryHash] = await Promise.all([
          hashSecret(newPassword),
          hashSecret(normalizeRecoveryKey(nextRecoveryKey)),
        ]);
        // Aynı anda gelen ikinci istek eski anahtarla bir daha geçemez
        const reset = db.prepare(
          `UPDATE users SET password_hash = ?, recovery_hash = ?, failed_attempts = 0,
             locked_until = NULL, token_version = token_version + 1 WHERE id = ? AND recovery_hash = ?`,
        ).run(nextPwHash, nextRecoveryHash, String(row.id), String(row.recovery_hash));
        if (Number(reset.changes) === 0) throw new HttpError(401, 'E-posta veya kurtarma anahtarı doğrulanamadı.');

        sendJson(res, 200, {
          message: 'Şifreniz başarıyla güncellendi. Yeni kurtarma anahtarınızı saklayınız.',
          recoveryKey: nextRecoveryKey,
        });
        return;
      }

      // Bundan sonraki uç noktalar JWT doğrulaması gerektirir
      const auth = authenticate(req);
      if (!auth) {
        sendJson(res, 401, { error: 'Oturum geçersiz veya süresi dolmuş.', code: 'session_expired' });
        return;
      }

      if (method === 'GET' && pathname === '/api/v1/auth/me') {
        const row = db.prepare('SELECT id, full_name, email, created_at FROM users WHERE id = ?').get(auth.userId) as
          Record<string, unknown>;
        sendJson(res, 200, {
          user: { id: row.id, fullName: row.full_name, email: row.email, createdAt: row.created_at },
        });
        return;
      }

      if (method === 'POST' && pathname === '/api/v1/auth/logout') {
        db.prepare('INSERT OR IGNORE INTO revoked_tokens (jti, expires_at) VALUES (?, ?)').run(
          auth.jti,
          auth.exp,
        );
        if (isWebClient(req)) setSessionCookie(req, res, '', 0);
        sendJson(res, 200, { message: 'Güvenli çıkış yapıldı.' });
        return;
      }

      if (method === 'POST' && pathname === '/api/v1/auth/change-password') {
        const body = await readJsonBody(req);
        const currentPassword = String(body.currentPassword ?? '');
        const newPassword = String(body.newPassword ?? '');
        assertAllowed(authGuard.allowReauth(ip, auth.userId));

        const row = db.prepare('SELECT * FROM users WHERE id = ?').get(auth.userId) as
          | Record<string, unknown>
          | undefined;
        if (!row || !(await verifySecret(currentPassword, String(row.password_hash)))) {
          throw new HttpError(401, 'Mevcut şifreniz hatalı.');
        }
        const pwErr = validatePasswordPolicy(newPassword, auth.email);
        if (pwErr) throw new HttpError(400, pwErr);
        if (currentPassword === newPassword) {
          throw new HttpError(400, 'Yeni şifreniz mevcut şifrenizle aynı olamaz.');
        }
        const changed = db
          .prepare('UPDATE users SET password_hash = ?, token_version = token_version + 1 WHERE id = ? AND password_hash = ?')
          .run(await hashSecret(newPassword), auth.userId, String(row.password_hash));
        if (Number(changed.changes) === 0) throw new HttpError(401, 'Mevcut şifreniz hatalı.');
        const signed = signJwt(auth.userId, auth.email, jwtSecret, Number(row.token_version ?? 0) + 1);
        sendJson(res, 200, { message: 'Şifreniz güncellendi.', ...issueToken(req, res, signed) });
        return;
      }

      if (method === 'GET' && pathname === '/api/v1/drivers') {
        const rows = db
          .prepare('SELECT * FROM drivers WHERE owner_id = ? ORDER BY created_at ASC LIMIT ?')
          .all(auth.userId, MAX_LIST_LIMIT);
        sendJson(res, 200, { drivers: rows });
        return;
      }

      if (method === 'POST' && pathname === '/api/v1/drivers') {
        const body = await readJsonBody(req);
        const fullName = cleanText(body.fullName);
        const phone = optText(body.phone, 20, 'Telefon');
        if (phone && !PHONE_RE.test(phone)) {
          throw new HttpError(400, 'Telefon yalnızca rakam, boşluk ve + ( ) - . / içerebilir.');
        }
        const note = optText(body.note, 300, 'Not');
        if (fullName.length < 2 || fullName.length > 80) {
          throw new HttpError(400, 'Şoför adı 2 ile 80 karakter arasında olmalıdır.');
        }
        const id = crypto.randomUUID();
        const createdAt = new Date().toISOString();
        inTransaction(() => {
          assertRoom('drivers', auth.userId);
          db.prepare(
            'INSERT INTO drivers (id, owner_id, full_name, phone, note, created_at) VALUES (?, ?, ?, ?, ?, ?)',
          ).run(id, auth.userId, fullName, phone, note, createdAt);
        });
        sendJson(res, 201, { driver: { id, ownerId: auth.userId, fullName, phone, note, createdAt } });
        return;
      }

      if (method === 'DELETE' && pathname.startsWith('/api/v1/drivers/')) {
        deleteOwned(res, 'drivers', pathname.slice('/api/v1/drivers/'.length), auth.userId);
        return;
      }

      if (method === 'DELETE' && pathname.startsWith('/api/v1/fuel-entries/')) {
        deleteOwned(res, 'fuel_entries', pathname.slice('/api/v1/fuel-entries/'.length), auth.userId);
        return;
      }

      const gloveboxMatch = /^\/api\/v1\/vehicles\/([^/]+)\/glovebox$/.exec(pathname);
      if (method === 'GET' && gloveboxMatch) {
        assertOwnedVehicle(gloveboxMatch[1], auth.userId);
        const row = db
          .prepare('SELECT * FROM vehicle_glovebox WHERE vehicle_id = ? AND owner_id = ?')
          .get(gloveboxMatch[1], auth.userId);
        sendJson(res, 200, { glovebox: row ?? null });
        return;
      }

      if (method === 'PUT' && gloveboxMatch) {
        const body = await readJsonBody(req);
        assertOwnedVehicle(gloveboxMatch[1], auth.userId);
        const season = String(body.active_tire_season ?? 'summer');
        if (!TIRE_SEASONS.includes(season)) throw new HttpError(400, 'Geçersiz lastik türü.');
        const text = (key: string, max = 200): string | null => optText(body[key], max, 'Torpido bilgisi', key === 'part_codes_notes');
        db.prepare(
          `INSERT OR REPLACE INTO vehicle_glovebox
           (vehicle_id, owner_id, engine_oil_spec, oil_capacity_liters, tire_size_pressure, active_tire_season,
            tire_mounted_at_km, battery_install_date, insurance_policy_no, kasko_policy_no, roadside_phone,
            part_codes_notes, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
        ).run(
          gloveboxMatch[1], auth.userId, text('engine_oil_spec'), text('oil_capacity_liters'),
          text('tire_size_pressure'), season, optInt(body.tire_mounted_at_km, 0, 9_999_999, 'Kilometre'),
          text('battery_install_date'), text('insurance_policy_no'), text('kasko_policy_no'),
          text('roadside_phone'), text('part_codes_notes', 2000), new Date().toISOString(),
        );
        sendJson(res, 200, { updated: true });
        return;
      }

      if (method === 'GET' && pathname === '/api/v1/vehicles') {
        const rows = db
          .prepare('SELECT * FROM vehicles WHERE owner_id = ? ORDER BY created_at ASC LIMIT ?')
          .all(auth.userId, MAX_LIST_LIMIT);
        sendJson(res, 200, { vehicles: rows });
        return;
      }

      if (method === 'POST' && pathname === '/api/v1/vehicles') {
        const v = validateVehicle(await readJsonBody(req));
        const id = crypto.randomUUID();
        const createdAt = new Date().toISOString();
        inTransaction(() => {
          assertRoom('vehicles', auth.userId);
          db.prepare(
            `INSERT INTO vehicles (id, owner_id, name, plate, vehicle_type, fuel_type, initial_km, tank_capacity_liters, monthly_budget, created_at)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          ).run(id, auth.userId, v.name, v.plate, v.vehicleType ?? 'car', v.fuelType, v.initialKm, v.tankCapacity, v.monthlyBudget ?? null, createdAt);
        });

        sendJson(res, 201, {
          vehicle: {
            id, ownerId: auth.userId, name: v.name, plate: v.plate, vehicleType: v.vehicleType ?? 'car', fuelType: v.fuelType,
            initialKm: v.initialKm, tankCapacityLiters: v.tankCapacity, monthlyBudget: v.monthlyBudget ?? null, createdAt,
          },
        });
        return;
      }

      if (method === 'PUT' && pathname.startsWith('/api/v1/vehicles/')) {
        const vehicleId = pathname.slice('/api/v1/vehicles/'.length);
        const v = validateVehicle(await readJsonBody(req));
        inTransaction(() => {
          assertOwnedVehicle(vehicleId, auth.userId);
          const first = db
            .prepare('SELECT MIN(odometer_km) AS km FROM fuel_entries WHERE vehicle_id = ? AND owner_id = ?')
            .get(vehicleId, auth.userId) as { km: number | null } | undefined;
          if (first?.km != null && v.initialKm > first.km) {
            throw new HttpError(400, 'Başlangıç kilometresi ilk yakıt kaydının kilometresinden büyük olamaz.');
          }
          db.prepare(
            `UPDATE vehicles SET name = ?, plate = ?, vehicle_type = COALESCE(?, vehicle_type), fuel_type = ?, initial_km = ?, tank_capacity_liters = ?,
               monthly_budget = CASE WHEN ? THEN ? ELSE monthly_budget END
             WHERE id = ? AND owner_id = ?`,
          ).run(v.name, v.plate, v.vehicleType ?? null, v.fuelType, v.initialKm, v.tankCapacity, v.monthlyBudget === undefined ? 0 : 1, v.monthlyBudget ?? null, vehicleId, auth.userId);
        });
        sendJson(res, 200, { updated: true });
        return;
      }

      if (method === 'DELETE' && pathname.startsWith('/api/v1/vehicles/')) {
        deleteOwned(res, 'vehicles', pathname.slice('/api/v1/vehicles/'.length), auth.userId);
        return;
      }

      if (method === 'GET' && pathname === '/api/v1/fuel-entries') {
        const vehicleId = parsedUrl.searchParams.get('vehicleId');
        const { limit, offset } = listLimit(parsedUrl);
        // Kadran görselleri listeye dahil edilmez (yanıt boyutu); ayrı uç noktadan alınır
        const rows = vehicleId
          ? db
              .prepare(
                `SELECT ${FUEL_ENTRY_COLUMNS} FROM fuel_entries WHERE owner_id = ? AND vehicle_id = ?
                 ORDER BY recorded_at ASC, odometer_km ASC, id ASC LIMIT ? OFFSET ?`,
              )
              .all(auth.userId, vehicleId, limit, offset)
          : db
              .prepare(
                `SELECT ${FUEL_ENTRY_COLUMNS} FROM fuel_entries WHERE owner_id = ?
                 ORDER BY recorded_at ASC, odometer_km ASC, id ASC LIMIT ? OFFSET ?`,
              )
              .all(auth.userId, limit, offset);
        sendJson(res, 200, { entries: rows, limit, offset });
        return;
      }

      const imageMatch = /^\/api\/v1\/fuel-entries\/([^/]+)\/image$/.exec(pathname);
      if (method === 'GET' && imageMatch) {
        const row = db
          .prepare('SELECT odometer_image_base64 FROM fuel_entries WHERE id = ? AND owner_id = ?')
          .get(imageMatch[1], auth.userId) as { odometer_image_base64: string | null } | undefined;
        if (!row?.odometer_image_base64) throw new HttpError(404, 'Görsel bulunamadı.');
        sendJson(res, 200, { imageBase64: row.odometer_image_base64 });
        return;
      }

      if (method === 'POST' && pathname === '/api/v1/fuel-entries') {
        const body = await readJsonBody(req, MAX_IMAGE_BODY_BYTES);
        const vehicleId = String(body.vehicleId ?? '');
        const input = validateFuelEntry(body);
        const image = parseImage(body.odometerImageBase64);
        assertOwnedVehicle(vehicleId, auth.userId);
        assertOwnedDriver(input.driverId, auth.userId);

        const id = crypto.randomUUID();
        const createdAt = new Date().toISOString();
        inTransaction(() => {
          assertRoom('fuel_entries', auth.userId);
          assertChronology(vehicleId, auth.userId, input, id);
          if (image) assertImageQuota(auth.userId, image.bytes);
          db.prepare(
            `INSERT INTO fuel_entries (
              id, vehicle_id, owner_id, driver_id, odometer_km, liters,
              price_per_liter, total_cost, is_full_tank, fuel_sub_type,
              station_name, notes, is_reserve_light, is_utts_verified,
              driving_condition, image_captured_at, odometer_image_base64, image_bytes,
              recorded_at, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          ).run(
            id, vehicleId, auth.userId, input.driverId, input.odometerKm, input.liters,
            input.pricePerLiter, input.totalCost, input.isFullTank, input.fuelSubType,
            input.stationName, input.notes, input.isReserveLight, input.isUttsVerified,
            input.drivingCondition, input.imageCapturedAt, image?.base64 ?? null, image?.bytes ?? 0,
            input.recordedAt, createdAt,
          );
        });
        sendJson(res, 201, { id, recordedAt: input.recordedAt });
        return;
      }

      if (method === 'PUT' && pathname.startsWith('/api/v1/fuel-entries/')) {
        const entryId = pathname.slice('/api/v1/fuel-entries/'.length);
        const body = await readJsonBody(req, MAX_IMAGE_BODY_BYTES);
        const existing = db
          .prepare('SELECT id, vehicle_id FROM fuel_entries WHERE id = ? AND owner_id = ?')
          .get(entryId, auth.userId) as { id: string; vehicle_id: string } | undefined;
        if (!existing) throw new HttpError(404, 'Yakıt kaydı bulunamadı.');

        const input = validateFuelEntry(body);
        // Alan hiç gelmezse fotoğraf aynı kalır, null gelirse kaldırılır
        const changesImage = body.odometerImageBase64 !== undefined;
        const image = parseImage(body.odometerImageBase64);
        assertOwnedDriver(input.driverId, auth.userId);
        inTransaction(() => {
          assertChronology(existing.vehicle_id, auth.userId, input, entryId);
          if (changesImage) {
            db.prepare(
              'UPDATE fuel_entries SET odometer_image_base64 = NULL, image_bytes = 0 WHERE id = ? AND owner_id = ?',
            ).run(entryId, auth.userId);
          }
          if (image) {
            assertImageQuota(auth.userId, image.bytes);
            db.prepare(
              'UPDATE fuel_entries SET odometer_image_base64 = ?, image_bytes = ? WHERE id = ? AND owner_id = ?',
            ).run(image.base64, image.bytes, entryId, auth.userId);
          }
          db.prepare(
            `UPDATE fuel_entries
             SET driver_id = ?, odometer_km = ?, liters = ?, price_per_liter = ?,
                 total_cost = ?, is_full_tank = ?, fuel_sub_type = ?,
                 station_name = ?, notes = ?, is_reserve_light = ?, is_utts_verified = ?,
                 driving_condition = ?, image_captured_at = COALESCE(?, image_captured_at),
                 recorded_at = ?
             WHERE id = ? AND owner_id = ?`,
          ).run(
            input.driverId, input.odometerKm, input.liters, input.pricePerLiter,
            input.totalCost, input.isFullTank, input.fuelSubType, input.stationName,
            input.notes, input.isReserveLight, input.isUttsVerified, input.drivingCondition,
            input.imageCapturedAt, input.recordedAt, entryId, auth.userId,
          );
        });
        sendJson(res, 200, { updated: true });
        return;
      }

      if (method === 'GET' && pathname === '/api/v1/expenses') {
        const vehicleId = parsedUrl.searchParams.get('vehicleId');
        const { limit, offset } = listLimit(parsedUrl);
        const cols = 'id, vehicle_id, owner_id, category, title, amount, odometer_km, notes, recorded_at, created_at, (receipt_image_base64 IS NOT NULL) AS has_image';
        const rows = vehicleId
          ? db
              .prepare(
                `SELECT ${cols} FROM vehicle_expenses WHERE owner_id = ? AND vehicle_id = ?
                 ORDER BY recorded_at DESC, id ASC LIMIT ? OFFSET ?`,
              )
              .all(auth.userId, vehicleId, limit, offset)
          : db
              .prepare(
                `SELECT ${cols} FROM vehicle_expenses WHERE owner_id = ?
                 ORDER BY recorded_at DESC, id ASC LIMIT ? OFFSET ?`,
              )
              .all(auth.userId, limit, offset);
        sendJson(res, 200, { expenses: rows, limit, offset });
        return;
      }

      const receiptMatch = /^\/api\/v1\/expenses\/([^/]+)\/image$/.exec(pathname);
      if (method === 'GET' && receiptMatch) {
        const row = db
          .prepare('SELECT receipt_image_base64 FROM vehicle_expenses WHERE id = ? AND owner_id = ?')
          .get(receiptMatch[1], auth.userId) as { receipt_image_base64: string | null } | undefined;
        if (!row?.receipt_image_base64) throw new HttpError(404, 'Görsel bulunamadı.');
        sendJson(res, 200, { imageBase64: row.receipt_image_base64 });
        return;
      }

      if (method === 'POST' && pathname === '/api/v1/expenses') {
        const body = await readJsonBody(req, MAX_IMAGE_BODY_BYTES);
        const vehicleId = String(body.vehicleId ?? '');
        const x = validateExpense(body);
        const image = parseImage(body.receiptImageBase64);
        assertOwnedVehicle(vehicleId, auth.userId);

        const id = crypto.randomUUID();
        inTransaction(() => {
          assertRoom('vehicle_expenses', auth.userId);
          if (image) assertImageQuota(auth.userId, image.bytes);
          db.prepare(
            `INSERT INTO vehicle_expenses
             (id, vehicle_id, owner_id, category, title, amount, odometer_km, notes,
              receipt_image_base64, image_bytes, recorded_at, created_at)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          ).run(id, vehicleId, auth.userId, x.category, x.title, x.amount, x.odometerKm, x.notes,
            image?.base64 ?? null, image?.bytes ?? 0, x.recordedAt, new Date().toISOString());
        });
        sendJson(res, 201, { id });
        return;
      }

      if (method === 'PUT' && pathname.startsWith('/api/v1/expenses/')) {
        const expenseId = pathname.slice('/api/v1/expenses/'.length);
        const x = validateExpense(await readJsonBody(req));
        const result = db
          .prepare(
            `UPDATE vehicle_expenses
             SET category = ?, title = ?, amount = ?, odometer_km = ?, notes = ?, recorded_at = ?
             WHERE id = ? AND owner_id = ?`,
          )
          .run(x.category, x.title, x.amount, x.odometerKm, x.notes, x.recordedAt, expenseId, auth.userId);
        if (Number(result.changes) === 0) throw new HttpError(404, 'Masraf bulunamadı.');
        sendJson(res, 200, { updated: true });
        return;
      }

      if (method === 'DELETE' && pathname.startsWith('/api/v1/expenses/')) {
        deleteOwned(res, 'vehicle_expenses', pathname.slice('/api/v1/expenses/'.length), auth.userId);
        return;
      }

      if (method === 'GET' && pathname === '/api/v1/reminders') {
        const vehicleId = parsedUrl.searchParams.get('vehicleId');
        const { limit, offset } = listLimit(parsedUrl, MAX_LIST_LIMIT);
        const rows = vehicleId
          ? db
              .prepare(
                `SELECT * FROM service_reminders WHERE owner_id = ? AND vehicle_id = ?
                 ORDER BY is_completed ASC, created_at DESC, id ASC LIMIT ? OFFSET ?`,
              )
              .all(auth.userId, vehicleId, limit, offset)
          : db
              .prepare(
                `SELECT * FROM service_reminders WHERE owner_id = ?
                 ORDER BY is_completed ASC, created_at DESC, id ASC LIMIT ? OFFSET ?`,
              )
              .all(auth.userId, limit, offset);
        sendJson(res, 200, { reminders: rows });
        return;
      }

      if (method === 'POST' && pathname === '/api/v1/reminders') {
        const body = await readJsonBody(req);
        const vehicleId = String(body.vehicleId ?? '');
        const type = String(body.type ?? 'custom');
        const title = cleanText(body.title);
        const targetKm = optInt(body.targetKm, 0, 9_999_999, 'Hedef KM');
        const targetDate = body.targetDate ? parseDate(body.targetDate, 'Hedef tarih', 24 * 365 * 10) : null;
        const intervalKm = optInt(body.intervalKm, 100, 500_000, 'KM aralığı');
        const intervalMonths = optInt(body.intervalMonths, 1, 120, 'Ay aralığı');
        const notes = optText(body.notes, 500, 'Not', true);

        if (!REMINDER_TYPES.includes(type)) throw new HttpError(400, 'Geçersiz hatırlatıcı türü.');
        if (!title || title.length > 80 || (targetKm == null && targetDate == null)) {
          throw new HttpError(400, 'Hatırlatıcı başlığı ve hedef KM veya tarih zorunludur.');
        }
        assertOwnedVehicle(vehicleId, auth.userId);

        const id = crypto.randomUUID();
        inTransaction(() => {
          assertRoom('service_reminders', auth.userId);
          db.prepare(
            `INSERT INTO service_reminders
             (id, vehicle_id, owner_id, type, title, target_km, target_date, interval_km, interval_months, is_completed, notes, created_at)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?)`,
          ).run(id, vehicleId, auth.userId, type, title, targetKm, targetDate, intervalKm, intervalMonths, notes, new Date().toISOString());
        });
        sendJson(res, 201, { id });
        return;
      }

      // Tamamla / bir sonraki periyoda ilerlet: istemci yeni hedefleri hesaplar
      if (method === 'PUT' && pathname.startsWith('/api/v1/reminders/')) {
        const reminderId = pathname.slice('/api/v1/reminders/'.length);
        const body = await readJsonBody(req);
        const targetKm = optInt(body.targetKm, 0, 9_999_999, 'Hedef KM');
        const targetDate = body.targetDate
          ? parseDate(body.targetDate, 'Hedef tarih', 24 * 365 * 10)
          : null;
        const isCompleted = strictBool(body.isCompleted, false);
        if (!isCompleted && targetKm == null && targetDate == null) {
          throw new HttpError(400, 'Hedef KM veya tarih zorunludur.');
        }
        const result = db
          .prepare(
            `UPDATE service_reminders SET target_km = ?, target_date = ?, is_completed = ?
             WHERE id = ? AND owner_id = ?`,
          )
          .run(targetKm, targetDate, isCompleted ? 1 : 0, reminderId, auth.userId);
        if (Number(result.changes) === 0) throw new HttpError(404, 'Hatırlatıcı bulunamadı.');
        sendJson(res, 200, { updated: true });
        return;
      }

      if (method === 'DELETE' && pathname.startsWith('/api/v1/reminders/')) {
        deleteOwned(res, 'service_reminders', pathname.slice('/api/v1/reminders/'.length), auth.userId);
        return;
      }

      // KVKK: hesabı ve tüm verileri kalıcı silme (şifre teyidi zorunlu)
      if (method === 'DELETE' && pathname === '/api/v1/account') {
        // Şifre denemesi: çalınmış JWT ile kaba kuvvete ve PBKDF2 CPU yüküne karşı limit
        assertAllowed(authGuard.allowReauth(ip, auth.userId));
        const body = await readJsonBody(req);
        const row = db.prepare('SELECT password_hash FROM users WHERE id = ?').get(auth.userId) as
          | { password_hash: string }
          | undefined;
        if (!row || !(await verifySecret(String(body.password ?? ''), row.password_hash))) {
          throw new HttpError(401, 'Şifre doğrulanamadı.');
        }
        db.prepare('DELETE FROM users WHERE id = ?').run(auth.userId);
        if (isWebClient(req)) setSessionCookie(req, res, '', 0);
        sendJson(res, 200, { deleted: true });
        return;
      }

      sendJson(res, 404, { error: 'Uç nokta bulunamadı.' });
    } catch (err) {
      if (res.headersSent || res.destroyed) return;
      if (err instanceof HttpError) {
        sendJson(res, err.status, { error: err.message });
        return;
      }
      // Beklenmeyen hata ayrıntıları (SQL, stack) istemciye asla sızdırılmaz
      console.error('[api] beklenmeyen hata', method, pathname, err);
      sendJson(res, 500, { error: 'Sunucu hatası oluştu.' });
    }
  });

  // Yarım bırakılan istekler bağlantıları tüketmesin
  server.headersTimeout = 15_000;
  server.requestTimeout = 60_000;
  server.on('close', () => clearInterval(janitor));
  return server;
}
