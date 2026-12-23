import { core, RuleError, tr, trServer, UserError, type Row } from './core';

/** Oturum düştüğünde çağrılır; `store.tsx` giriş sayfasına döner. */
export const session = { onExpired: () => {}, onActivity: () => {} };

export class ApiError extends UserError {
  constructor(readonly status: number, message: string) { super(message); }
}

const wait = (ms: number) => new Promise((done) => setTimeout(done, ms));

/**
 * Oturum HttpOnly çerezdedir, sayfa jetonu hiç görmez. `X-Kontak-Client`
 * başlığını başka site ekleyemez; sunucu çerezi yalnızca onunla kabul eder.
 */
export async function api<T = Row>(method: string, path: string, body?: object): Promise<T> {
  // Sunucusuz deneme yayını; asıl derlemede bu bölüm dosyaya hiç girmez
  if (import.meta.env.MODE === 'pages') {
    const { localAnswer, Refused } = await import('./local_api');
    try {
      const data = await localAnswer(method, path, body);
      if (path !== '/auth/me') session.onActivity();
      return data as T;
    } catch (e) {
      if (!(e instanceof Refused)) throw new UserError(tr('Sunucuya ulaşılamadı. Bağlantınızı kontrol edin.'));
      if (e.code === 'session_expired' && path !== '/auth/me') session.onExpired();
      throw new ApiError(e.status, trServer(e.message));
    }
  }
  for (let attempt = 0; ; attempt++) {
    let res: Response;
    try {
      res = await fetch(`/api/v1${path}`, {
        method,
        credentials: 'same-origin',
        headers: { 'Content-Type': 'application/json', 'X-Kontak-Client': 'web' },
        body: body ? JSON.stringify(body) : undefined,
        signal: AbortSignal.timeout(20_000),
      });
    } catch {
      throw new UserError(tr('Sunucuya ulaşılamadı. Bağlantınızı kontrol edin.'));
    }
    const retry = Number(res.headers.get('Retry-After'));
    if (res.status === 429 && retry && attempt < 2) {
      await wait(Math.min(retry, 60) * 1000);
      continue;
    }
    const data = await res.json().catch(() => ({}));
    if (res.ok) { if (path !== '/auth/me') session.onActivity(); return data as T; }
    if (data.code === 'session_expired' && path !== '/auth/me') session.onExpired();
    throw new ApiError(res.status, data.error ? trServer(data.error) : tr('İşlem tamamlanamadı. Tekrar deneyin.'));
  }
}

/** Kaydı göndermeden önce telefonla ortak kurallardan geçirir (spec 20 §2). */
export type RecordKind = 'vehicle' | 'driver' | 'fuel' | 'expense' | 'reminder' | 'glovebox';
export const send = async <T = Row>(kind: RecordKind, method: 'POST' | 'PUT', path: string, body: object): Promise<T> =>
  api<T>(method, path, checked(kind, body));
function checked(kind: RecordKind, body: object): Row {
  try {
    return core<Row>('record', { kind, body });
  } catch (e) {
    throw e instanceof UserError ? new RuleError(e.message) : e;
  }
}

const PAGE = 500;
async function all(path: string, key: string): Promise<Row[]> {
  const rows: Row[] = [];
  for (let offset = 0; offset < PAGE * 40; offset += PAGE) {
    const page = (await api(`GET`, `${path}?limit=${PAGE}&offset=${offset}`))[key] as Row[];
    rows.push(...page);
    if (page.length < PAGE) break;
  }
  return rows;
}

export interface FleetData {
  vehicles: Row[]; drivers: Row[]; entries: Row[]; expenses: Row[]; reminders: Row[];
}
export async function loadFleet(): Promise<FleetData> {
  const [vehicles, drivers, entries, expenses, reminders] = await Promise.all([
    api('GET', '/vehicles').then((r) => r.vehicles as Row[]),
    api('GET', '/drivers').then((r) => r.drivers as Row[]),
    all('/fuel-entries', 'entries'),
    all('/expenses', 'expenses'),
    all('/reminders', 'reminders'),
  ]);
  return { vehicles, drivers, entries, expenses, reminders };
}

export async function loadPhoto(kind: 'fuel-entries' | 'expenses', id: string): Promise<string> {
  return `data:image/jpeg;base64,${(await api('GET', `/${kind}/${id}/image`)).imageBase64}`;
}
