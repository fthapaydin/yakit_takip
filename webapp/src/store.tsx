import { createContext, use, useCallback, useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { api, ApiError, loadFleet, session, type FleetData } from './api';
import {
  core, setCoreLanguage, tr, UserError,
  type Catalog, type Driver, type FleetRow, type Language, type Vehicle, type VehicleView,
} from './core';

export type Theme = 'light' | 'dark' | 'system';
export interface User { id: string; fullName: string; email: string }

const saved = (key: string) => { try { return localStorage.getItem(`kontak.${key}`); } catch { return null; } };
/** 30 dakika işlem yoksa oturum kapanır (spec 20 §5). Süre bütün sekmelerde ortaktır. */
const IDLE_LIMIT = 30 * 60_000;
let lastActive = Number(saved('active')) || Date.now();
const idleFor = () => Date.now() - Math.max(lastActive, Number(saved('active')) || 0);
function touch() {
  if (Date.now() - lastActive < 10_000) return;
  lastActive = Date.now();
  save('active', String(lastActive));
}

const save = (key: string, value: string) => { try { localStorage.setItem(`kontak.${key}`, value); } catch { /* gizli pencere */ } };

export function deviceLanguage(): Language {
  const chosen = saved('language');
  if (chosen === 'tr' || chosen === 'en') return chosen;
  return navigator.language.toLowerCase().startsWith('tr') ? 'tr' : 'en';
}

export interface Ticket { ticket: string; email: string; minutes: number }

interface Store {
  ready: boolean; user: User | null; recoveryKey: string | null; dismissRecoveryKey(): void;
  signIn(email: string, password: string): Promise<void>;
  /** Sunucu e-posta doğruluyorsa kod beklenir ve bilet döner. */
  signUp(fullName: string, email: string, password: string): Promise<Ticket | null>;
  verifyEmail(ticket: string, code: string): Promise<void>;
  signOut(): Promise<void>; forgetSession(): void;
  data: FleetData | null; error: string | null; refresh(select?: string, watchBudget?: boolean): Promise<void>;
  vehicles: Vehicle[]; drivers: Driver[]; vehicle: Vehicle | null; view: VehicleView | null; unit: string;
  fleet: FleetRow[]; fleetMode: boolean; setFleetMode(on: boolean): void; select(id: string): void;
  rowsOf(vehicleId: string): Omit<FleetData, 'vehicles' | 'drivers'>;
  catalog: Catalog; language: Language; setLanguage(l: Language): void; theme: Theme; setTheme(t: Theme): void;
  toast(message: string): void; message: string | null; seenVersion: string | null; markSeen(): void;
}
const Context = createContext<Store>(null!);
export const useStore = () => use(Context);

export function StoreProvider({ children }: { children: ReactNode }) {
  const [language, changeLanguage] = useState<Language>(() => { const l = deviceLanguage(); setCoreLanguage(l); return l; });
  const [theme, changeTheme] = useState<Theme>(() => (saved('theme') as Theme) ?? 'system');
  const [ready, setReady] = useState(false);
  const [user, setUser] = useState<User | null>(null);
  const [recoveryKey, setRecoveryKey] = useState<string | null>(null);
  const [data, setData] = useState<FleetData | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [selected, setSelected] = useState<string | null>(null);
  const [fleetMode, setFleetMode] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const [seenVersion, setSeen] = useState(() => saved('seenVersion'));
  const generation = useRef(0);
  const timer = useRef(0);

  const toast = useCallback((text: string) => {
    setMessage(text);
    clearTimeout(timer.current);
    timer.current = window.setTimeout(() => setMessage(null), 4500);
  }, []);

  /** Başka hesabın kaydı bir an bile görünmesin. */
  const forgetSession = useCallback(() => {
    generation.current++;
    save('session', '');
    setUser(null); setData(null); setSelected(null); setFleetMode(false); setRecoveryKey(null); setError(null);
  }, []);

  const enter = useCallback((next: User) => {
    lastActive = Date.now();
    save('active', String(lastActive));
    save('session', next.id);
    setUser(next);
  }, []);

  const latest = useRef<FleetData | null>(null);
  useEffect(() => { latest.current = data; }, [data]);
  const refresh = useCallback(async (select?: string, watchBudget = false) => {
    const mine = ++generation.current;
    try {
      const next = await loadFleet();
      if (mine !== generation.current) return;
      const before = latest.current;
      setData(next); setError(null);
      if (select) setSelected(select);
      const v = watchBudget && before && next.vehicles.find((x) => x.id === select);
      if (v) {
        const of = (d: FleetData) => ({ entries: d.entries.filter((e) => e.vehicle_id === v.id), expenses: d.expenses.filter((e) => e.vehicle_id === v.id) });
        const warning = core<string | null>('budgetWarning', { vehicle: v, before: of(before), after: of(next) });
        if (warning) toast(warning);
      }
    } catch (e) {
      if (mine === generation.current) setError(e instanceof UserError ? e.message : tr('Veriler yüklenirken bir sorun oluştu.'));
    }
  }, [toast]);

  useEffect(() => {
    session.onExpired = forgetSession;
    session.onActivity = touch;
    // Tarayıcı kapatılıp sonra açılırsa da süre işler
    const start = idleFor() > IDLE_LIMIT ? api('POST', '/auth/logout', {}).catch(() => {}) : Promise.resolve();
    start.then(() => api('GET', '/auth/me'))
      .then((r) => enter(r.user as User))
      .catch((e) => { if (!(e instanceof ApiError)) setError(e.message); })
      .finally(() => setReady(true));
  }, [forgetSession, enter]);
  const userId = user?.id;
  useEffect(() => {
    if (!userId) return;
    const signals = ['pointerdown', 'keydown', 'wheel', 'touchstart'] as const;
    signals.forEach((s) => addEventListener(s, touch, { passive: true }));
    let closing = false;
    const check = () => {
      if (closing || idleFor() <= IDLE_LIMIT) return;
      closing = true;
      api('POST', '/auth/logout', {}).catch(() => {});
      forgetSession();
      toast(tr('Uzun süre işlem yapılmadı, oturum kapatıldı.'));
    };
    /** Çerez bütün sekmelerde ortaktır: başka sekmede hesap değişirse bu sekme eski kayıtları göstermez. */
    const other = (e: StorageEvent) => {
      if (e.key !== 'kontak.session' || e.newValue === userId) return;
      if (e.newValue) location.reload(); else forgetSession();
    };
    const timer = setInterval(check, 15_000);
    document.addEventListener('visibilitychange', check);
    addEventListener('storage', other);
    return () => {
      clearInterval(timer);
      signals.forEach((s) => removeEventListener(s, touch));
      document.removeEventListener('visibilitychange', check);
      removeEventListener('storage', other);
    };
  }, [userId, forgetSession, toast]);
  useEffect(() => { if (user) void refresh(); }, [user, refresh]);

  useEffect(() => {
    document.documentElement.lang = language;
  }, [language]);
  useEffect(() => {
    if (theme === 'system') delete document.documentElement.dataset.theme;
    else document.documentElement.dataset.theme = theme;
  }, [theme]);

  const rowsOf = useCallback((id: string) => ({
    entries: data?.entries.filter((e) => e.vehicle_id === id) ?? [],
    expenses: data?.expenses.filter((e) => e.vehicle_id === id) ?? [],
    reminders: data?.reminders.filter((e) => e.vehicle_id === id) ?? [],
  }), [data]);

  // Metinler seçili dilde üretilir: dil değişince yeniden hesaplanır
  const catalog = useMemo(() => core<Catalog>('catalog'), [language]);
  const vehicles = (data?.vehicles ?? []) as Vehicle[];
  const vehicle = vehicles.find((v) => v.id === selected) ?? vehicles[0] ?? null;
  const view = useMemo(
    () => (vehicle ? core<VehicleView>('view', { vehicle, ...rowsOf(vehicle.id) }) : null),
    [vehicle, rowsOf, language],
  );
  const fleet = useMemo(
    () => core<FleetRow[]>('fleet', { vehicles: vehicles.map((v) => ({ vehicle: v, ...rowsOf(v.id) })) }),
    [data, language],
  );

  const value: Store = {
    ready, user, recoveryKey, dismissRecoveryKey: () => setRecoveryKey(null), forgetSession,
    signIn: async (email, password) => { enter((await api('POST', '/auth/login', { email, password })).user as User); },
    signUp: async (fullName, email, password) => {
      const r = await api('POST', '/auth/register', { fullName, email, password, language });
      if (r.verificationRequired) return r as Ticket;
      setRecoveryKey(r.recoveryKey); enter(r.user as User);
      return null;
    },
    verifyEmail: async (ticket, code) => {
      const r = await api('POST', '/auth/verify-email', { ticket, code });
      setRecoveryKey(r.recoveryKey); enter(r.user as User);
    },
    signOut: async () => { await api('POST', '/auth/logout', {}); forgetSession(); },
    data, error, refresh, vehicles, drivers: (data?.drivers ?? []) as Driver[], vehicle, view, rowsOf,
    unit: catalog.fuelTypes.find((f) => f.code === vehicle?.fuel_type)?.unit ?? 'L',
    fleet, fleetMode: fleetMode && vehicles.length > 1, setFleetMode,
    select: (id) => { setSelected(id); setFleetMode(false); },
    catalog, language, theme, toast, message, seenVersion,
    setLanguage: (l) => { setCoreLanguage(l); save('language', l); changeLanguage(l); },
    setTheme: (t) => { save('theme', t); changeTheme(t); },
    markSeen: () => { save('seenVersion', catalog.version); setSeen(catalog.version); },
  };
  return <Context value={value}>{children}</Context>;
}
