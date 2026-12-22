import { setTimeout as sleep } from 'node:timers/promises';

const WINDOW_MS = 15 * 60_000;
const KNOWN_CLIENT_MS = 30 * 24 * 3_600_000;

/** Bir IP'nin tüm hesaplardaki deneme hakkı. */
const MAX_PER_IP = 30;
/** Bir IP'nin tek hesaptaki deneme hakkı. */
const MAX_PER_ACCOUNT_AND_IP = 10;
/** Bir hesaba farklı IP'lerden gelen başarısız denemelerin toplam sınırı. */
const MAX_PER_ACCOUNT = 100;
/** Hesapta bu kadar hatadan sonra yanıtlar giderek gecikir. */
const FREE_FAILURES = 10;
const MAX_DELAY_MS = 4_000;

interface Window {
  count: number;
  resetAt: number;
}

/**
 * Giriş ve kurtarma denemelerini sınırlar.
 *
 * Yalnızca hesabı saymak, e-postayı bilen birinin sahibini dışarıda bırakmasına
 * yol açar. Bu yüzden sınır hesap + IP çiftinedir. Çok sayıda IP ile yapılan
 * dağıtık denemeye karşı hesabın ayrıca bir toplam sınırı vardır; daha önce bu
 * hesaba başarıyla girilmiş IP'ler ondan ve gecikmeden muaftır.
 */
export class AuthGuard {
  private readonly windows = new Map<string, Window>();
  private readonly knownClients = new Map<string, number>();

  /** Deneme hakkı yoksa false. Doğrulamadan ÖNCE çağrılır ki paralel istekler sayılsın. */
  async allow(ip: string, account: string): Promise<boolean> {
    // Sıra önemli: sınırı dolmuş bir IP hesabın toplam sayacını artıramaz
    if (!this.hit(`ip:${ip}`, MAX_PER_IP)) return false;
    if (!this.hit(`pair:${ip}|${account}`, MAX_PER_ACCOUNT_AND_IP)) return false;
    if ((this.knownClients.get(`${ip}|${account}`) ?? 0) > Date.now()) return true;

    if (!this.hit(`acct:${account}`, MAX_PER_ACCOUNT)) return false;
    const failures = (this.windows.get(`acct:${account}`)?.count ?? 1) - 1;
    if (failures >= FREE_FAILURES) {
      const step = Math.floor((failures - FREE_FAILURES) / 5);
      await sleep(Math.min(250 * 2 ** step, MAX_DELAY_MS));
    }
    return true;
  }

  /** Başarılı giriş: çiftin sayacı sıfırlanır, IP bu hesap için tanınır. */
  succeed(ip: string, account: string): void {
    const pair = `${ip}|${account}`;
    this.windows.delete(`pair:${pair}`);
    if ((this.knownClients.get(pair) ?? 0) <= Date.now()) {
      const total = this.windows.get(`acct:${account}`);
      if (total && total.count > 0) total.count -= 1;
    }
    this.knownClients.set(pair, Date.now() + KNOWN_CLIENT_MS);
  }

  /** Hesap açma: yalnızca IP sayılır, hedef e-postanın sahibi etkilenmez. */
  allowRegistration(ip: string): boolean {
    return this.hit(`ip:${ip}`, MAX_PER_IP);
  }

  /** Oturum açıkken şifre teyidi. Sayaca yalnızca geçerli jeton sahibi ulaşabilir. */
  allowReauth(ip: string, userId: string): boolean {
    return this.hit(`ip:${ip}`, MAX_PER_IP) && this.hit(`reauth:${userId}`, MAX_PER_ACCOUNT_AND_IP);
  }

  sweep(now = Date.now()): void {
    for (const [key, w] of this.windows) if (w.resetAt <= now) this.windows.delete(key);
    for (const [key, until] of this.knownClients) if (until <= now) this.knownClients.delete(key);
  }

  private hit(key: string, max: number): boolean {
    const now = Date.now();
    const current = this.windows.get(key);
    if (!current || current.resetAt <= now) {
      this.windows.set(key, { count: 1, resetAt: now + WINDOW_MS });
      return true;
    }
    if (current.count >= max) return false;
    current.count += 1;
    return true;
  }
}
