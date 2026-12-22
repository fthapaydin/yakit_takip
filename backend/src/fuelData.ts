/**
 * V7 — Bölgesel fiyat ve yakın istasyon proxy katmanı.
 *
 * - İl fiyatları: CollectAPI (benzin, motorin, LPG) → normalize DTO, il başına 6 saat önbellek.
 * - Yakın istasyonlar: OpenStreetMap Overpass API (amenity=fuel) → ~1 km ızgara başına 24 saat önbellek.
 *
 * Hiçbir koşulda uydurma/sabit fiyat üretilmez: kaynak yoksa `available: false` döner.
 */

export type FetchLike = (input: string, init?: RequestInit) => Promise<Response>;

export interface DistributorPrice {
  brand: string;
  brandKey: string;
  gasoline: number | null;
  diesel: number | null;
  lpg: number | null;
}

export interface ProvincePriceFeed {
  available: boolean;
  source: 'collectapi_live' | 'unavailable';
  city: string;
  asOf: string | null;
  prices: DistributorPrice[];
}

export interface NearbyStation {
  id: string;
  name: string;
  brand: string | null;
  brandKey: string | null;
  lat: number;
  lng: number;
  distanceKm: number;
}

/** Türkiye'nin 81 ili (CollectAPI `city` parametresiyle uyumlu ASCII slug). */
export const PROVINCE_SLUGS: ReadonlySet<string> = new Set([
  'adana', 'adiyaman', 'afyon', 'agri', 'aksaray', 'amasya', 'ankara', 'antalya',
  'ardahan', 'artvin', 'aydin', 'balikesir', 'bartin', 'batman', 'bayburt', 'bilecik',
  'bingol', 'bitlis', 'bolu', 'burdur', 'bursa', 'canakkale', 'cankiri', 'corum',
  'denizli', 'diyarbakir', 'duzce', 'edirne', 'elazig', 'erzincan', 'erzurum', 'eskisehir',
  'gaziantep', 'giresun', 'gumushane', 'hakkari', 'hatay', 'igdir', 'isparta', 'istanbul',
  'izmir', 'kahramanmaras', 'karabuk', 'karaman', 'kars', 'kastamonu', 'kayseri', 'kilis',
  'kirikkale', 'kirklareli', 'kirsehir', 'kocaeli', 'konya', 'kutahya', 'malatya', 'manisa',
  'mardin', 'mersin', 'mugla', 'mus', 'nevsehir', 'nigde', 'ordu', 'osmaniye', 'rize',
  'sakarya', 'samsun', 'sanliurfa', 'siirt', 'sinop', 'sirnak', 'sivas', 'tekirdag',
  'tokat', 'trabzon', 'tunceli', 'usak', 'van', 'yalova', 'yozgat', 'zonguldak',
]);

const TR_ASCII: Record<string, string> = {
  ç: 'c', ğ: 'g', ı: 'i', i: 'i', ö: 'o', ş: 's', ü: 'u', â: 'a', î: 'i', û: 'u',
};

/** "Şanlıurfa" → "sanliurfa", "İstanbul (Avrupa)" → "istanbul". */
export function toProvinceSlug(raw: string): string {
  const lowered = raw.replace(/İ/g, 'i').replace(/I/g, 'ı').toLowerCase();
  let out = '';
  for (const ch of lowered) out += TR_ASCII[ch] ?? ch;
  const slug = out.split('(')[0].replace(/[^a-z]/g, '');
  return slug === 'afyonkarahisar' ? 'afyon' : slug;
}

const BRAND_ALIASES: Record<string, string> = {
  po: 'petrolofisi',
  petrolofisi: 'petrolofisi',
  tp: 'turkiyepetrolleri',
  turkiyepetrolleri: 'turkiyepetrolleri',
  total: 'totalenergies',
  totalenergies: 'totalenergies',
  totaloil: 'totalenergies',
  moil: 'moil',
  bp: 'bp',
  shell: 'shell',
  shellturcas: 'shell',
  opet: 'opet',
  aytemiz: 'aytemiz',
  lukoil: 'lukoil',
  alpet: 'alpet',
  kadoil: 'kadoil',
  socar: 'socar',
  sunpet: 'sunpet',
  go: 'go',
};

/** Dağıtıcı adını karşılaştırılabilir anahtara indirger ("Petrol Ofisi A.Ş." → "petrolofisi"). */
export function normalizeBrandKey(raw: string | null | undefined): string | null {
  if (!raw) return null;
  const lowered = raw.replace(/İ/g, 'i').replace(/I/g, 'ı').toLowerCase();
  let ascii = '';
  for (const ch of lowered) ascii += TR_ASCII[ch] ?? ch;
  const compact = ascii
    .replace(/\b(a\.?s\.?|as|ltd|sti|petrolculuk|akaryakit|istasyonu?)\b/g, '')
    .replace(/[^a-z0-9]/g, '');
  if (!compact) return null;
  if (BRAND_ALIASES[compact]) return BRAND_ALIASES[compact];
  for (const [alias, key] of Object.entries(BRAND_ALIASES)) {
    if (alias.length >= 4 && compact.startsWith(alias)) return key;
  }
  return compact;
}

function parsePrice(value: unknown): number | null {
  if (value == null) return null;
  if (typeof value === 'number') return Number.isFinite(value) && value > 0 ? value : null;
  const s = String(value).trim().replace(/[^0-9.,]/g, '');
  if (!s) return null;
  // "1.234,56" veya "46,12" (TR) ya da "46.12" (EN) biçimlerini kabul et
  const normalized = s.includes(',') ? s.replace(/\./g, '').replace(',', '.') : s;
  const n = Number.parseFloat(normalized);
  return Number.isFinite(n) && n > 0 && n < 1000 ? n : null;
}

export function haversineKm(lat1: number, lng1: number, lat2: number, lng2: number): number {
  const toRad = (d: number) => (d * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 6371 * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

/** Türkiye sınır kutusu (yaklaşık) — Overpass'a keyfi koordinat gönderilmesini engeller. */
export function isInsideTurkey(lat: number, lng: number): boolean {
  return lat >= 35.5 && lat <= 42.4 && lng >= 25.4 && lng <= 45.0;
}

interface CacheEntry<T> {
  value: T;
  expiresAt: number;
}

export interface FuelDataServiceOptions {
  collectApiKey?: string;
  fetchImpl?: FetchLike;
  overpassUrl?: string;
  userAgent?: string;
  now?: () => number;
}

export class FuelDataService {
  private readonly priceCache = new Map<string, CacheEntry<ProvincePriceFeed>>();
  private readonly stationCache = new Map<string, CacheEntry<NearbyStation[]>>();
  private readonly fetchImpl: FetchLike;
  private readonly now: () => number;

  static readonly PRICE_TTL_MS = 6 * 60 * 60 * 1000;
  static readonly STATION_TTL_MS = 24 * 60 * 60 * 1000;
  static readonly MAX_CACHE_ENTRIES = 2_000;

  private readonly options: FuelDataServiceOptions;

  constructor(options: FuelDataServiceOptions = {}) {
    this.options = options;
    this.fetchImpl = options.fetchImpl ?? ((url, init) => fetch(url, init));
    this.now = options.now ?? Date.now;
  }

  async provincePrices(citySlug: string): Promise<ProvincePriceFeed> {
    const cached = this.priceCache.get(citySlug);
    if (cached && cached.expiresAt > this.now()) return cached.value;

    const unavailable: ProvincePriceFeed = {
      available: false,
      source: 'unavailable',
      city: citySlug,
      asOf: null,
      prices: [],
    };
    const key = this.options.collectApiKey?.trim();
    if (!key) return unavailable;

    const products = ['turkeyGasoline', 'turkeyDiesel', 'turkeyLpg'] as const;
    const results = await Promise.all(
      products.map(async (product) => {
        try {
          const res = await this.fetchImpl(
            `https://api.collectapi.com/gasPrice/${product}?city=${encodeURIComponent(citySlug)}`,
            {
              headers: { 'content-type': 'application/json', authorization: `apikey ${key}` },
              signal: AbortSignal.timeout(6_000),
            },
          );
          if (!res.ok) return [];
          const body = (await res.json()) as { result?: unknown };
          return Array.isArray(body.result) ? (body.result as Record<string, unknown>[]) : [];
        } catch {
          return [];
        }
      }),
    );

    const byBrand = new Map<string, DistributorPrice>();
    const upsert = (row: Record<string, unknown>, field: 'gasoline' | 'diesel' | 'lpg', value: number | null) => {
      const brand = String(row.marka ?? row.brand ?? row.name ?? '').trim();
      const brandKey = normalizeBrandKey(brand);
      if (!brandKey || value == null) return;
      const current =
        byBrand.get(brandKey) ?? { brand, brandKey, gasoline: null, diesel: null, lpg: null };
      if (current[field] == null) current[field] = value;
      byBrand.set(brandKey, current);
    };
    for (const row of results[0]) upsert(row, 'gasoline', parsePrice(row.benzin ?? row.gasoline));
    for (const row of results[1]) upsert(row, 'diesel', parsePrice(row.dizel ?? row.diesel ?? row.motorin));
    for (const row of results[2]) upsert(row, 'lpg', parsePrice(row.lpg ?? row.otogaz));

    if (byBrand.size === 0) return unavailable; // hata durumunu önbelleğe alma

    const feed: ProvincePriceFeed = {
      available: true,
      source: 'collectapi_live',
      city: citySlug,
      asOf: new Date(this.now()).toISOString(),
      prices: [...byBrand.values()],
    };
    this.remember(this.priceCache, citySlug, feed, FuelDataService.PRICE_TTL_MS);
    return feed;
  }

  async nearbyStations(lat: number, lng: number, radiusKm: number): Promise<NearbyStation[]> {
    // ~1,1 km ızgara: komşu kullanıcılar aynı önbelleği paylaşır, kesin konum dış servise gitmez
    const gLat = Math.round(lat * 100) / 100;
    const gLng = Math.round(lng * 100) / 100;
    const cacheKey = `${gLat}:${gLng}:${radiusKm}`;
    const cached = this.stationCache.get(cacheKey);
    const raw = cached && cached.expiresAt > this.now() ? cached.value : null;

    let stations = raw;
    if (!stations) {
      const radiusM = Math.round(radiusKm * 1000);
      const query =
        `[out:json][timeout:15];(` +
        `node["amenity"="fuel"](around:${radiusM},${gLat},${gLng});` +
        `way["amenity"="fuel"](around:${radiusM},${gLat},${gLng});` +
        `);out center tags 80;`;
      const res = await this.fetchImpl(this.options.overpassUrl ?? 'https://overpass-api.de/api/interpreter', {
        method: 'POST',
        headers: {
          'content-type': 'application/x-www-form-urlencoded',
          'user-agent': this.options.userAgent ?? 'KontakFuelTracker/1.0 (backend proxy)',
        },
        body: `data=${encodeURIComponent(query)}`,
        signal: AbortSignal.timeout(18_000),
      });
      if (!res.ok) throw new UpstreamError('İstasyon verisi şu an alınamıyor.');
      const body = (await res.json()) as { elements?: Record<string, unknown>[] };
      stations = (body.elements ?? [])
        .map((el): NearbyStation | null => {
          const center = (el.center ?? el) as { lat?: number; lon?: number };
          const tags = (el.tags ?? {}) as Record<string, string>;
          if (typeof center.lat !== 'number' || typeof center.lon !== 'number') return null;
          const brand = tags.brand ?? tags.operator ?? null;
          return {
            id: `osm-${String(el.type)}-${String(el.id)}`,
            name: tags.name ?? brand ?? 'Akaryakıt İstasyonu',
            brand,
            brandKey: normalizeBrandKey(brand ?? tags.name),
            lat: center.lat,
            lng: center.lon,
            distanceKm: 0,
          };
        })
        .filter((s): s is NearbyStation => s != null);
      this.remember(this.stationCache, cacheKey, stations, FuelDataService.STATION_TTL_MS);
    }

    return stations
      .map((s) => ({ ...s, distanceKm: Math.round(haversineKm(lat, lng, s.lat, s.lng) * 100) / 100 }))
      .filter((s) => s.distanceKm <= radiusKm)
      .sort((a, b) => a.distanceKm - b.distanceKm);
  }

  private remember<T>(map: Map<string, CacheEntry<T>>, key: string, value: T, ttl: number): void {
    if (map.size >= FuelDataService.MAX_CACHE_ENTRIES) {
      const oldest = map.keys().next().value;
      if (oldest !== undefined) map.delete(oldest);
    }
    map.set(key, { value, expiresAt: this.now() + ttl });
  }
}

export class UpstreamError extends Error {}
