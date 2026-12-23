import { useEffect, useState } from 'react';
import { Landing } from './landing';
import { Forgot, SignIn, SignUp } from './start';
import { fmt, tr } from './core';
import { FuelForm, VehicleForm } from './forms';
import { Garage } from './garage';
import { History, Overview } from './overview';
import { Reports } from './reports';
import { useStore } from './store';
import { BrandMark, Dialog, Empty, Icon, Notice, Plate } from './ui';
import { Upkeep } from './upkeep';
import type { Fill, Vehicle } from './core';

/** Adres çubuğundaki `#/gecmis` gibi yol; tarayıcının geri düğmesi çalışır. */
export function useRoute(): [string, (to: string) => void] {
  const read = () => location.hash.replace(/^#\/?/, '');
  const [route, setRoute] = useState(read);
  useEffect(() => {
    const on = () => setRoute(read());
    addEventListener('hashchange', on);
    return () => removeEventListener('hashchange', on);
  }, []);
  return [route, (to) => { location.hash = `/${to}`; }];
}

const TABS = [['', 'gauge'], ['gecmis', 'receipt'], ['bakim', 'wrench'], ['rapor', 'chart'], ['garaj', 'garage']] as const;
const tabNames = () => [tr('Özet'), tr('Geçmiş'), tr('Bakım'), tr('Rapor'), tr('Garaj')];

export function App() {
  const { ready, user, message } = useStore();
  const [route, go] = useRoute();
  return (
    <>
      {!ready ? <div className="splash"><BrandMark size={58} /></div> : user ? <Home route={route} go={go} /> : (
        <>
          <Landing go={go} />
          {route === 'giris' && <SignIn go={go} />}
          {route === 'kayit' && <SignUp go={go} />}
          {route === 'sifre' && <Forgot go={go} />}
        </>
      )}
      <Toast message={message} />
    </>
  );
}

/** Açık pencerenin üstünde de görünsün diye `popover` katmanında durur. */
function Toast({ message }: { message: string | null }) {
  const [node, setNode] = useState<HTMLDivElement | null>(null);
  useEffect(() => {
    if (!node) return;
    if (node.matches(':popover-open')) node.hidePopover();
    if (message) node.showPopover();
  }, [node, message]);
  return <div ref={setNode} popover="manual" className="toast" role="status">{message}</div>;
}

export type Editing = { vehicle: Vehicle; fill?: Fill } | null;

function Home({ route, go }: { route: string; go: (to: string) => void }) {
  const { vehicle, vehicles, view, data, error, refresh, recoveryKey, dismissRecoveryKey, toast, fleetMode, catalog, seenVersion, markSeen } = useStore();
  const [editing, setEditing] = useState<Editing>(null);
  const [picker, setPicker] = useState(false);
  const [addVehicle, setAddVehicle] = useState(false);
  const [refreshing, setRefreshing] = useState(false);
  const index = Math.max(0, TABS.findIndex(([r]) => r === route));
  const names = tabNames();
  const onHero = index === 0 && !!vehicle;
  const titles = ['Kontak', names[1], tr('Bakım ve gider'), names[3], names[4]];
  useEffect(() => { document.title = index ? `${titles[index]} · Kontak` : 'Kontak'; });
  useEffect(() => { scrollTo(0, 0); }, [index]);

  const openFuel = (v: Vehicle | null = vehicle, fill?: Fill) => (v ? setEditing({ vehicle: v, fill }) : setAddVehicle(true));
  return (
    <div className="shell">
      <nav aria-label="Kontak">
        <div className="brand"><BrandMark /><b>Kontak</b></div>
        {TABS.map(([r, icon], i) => (
          <a key={r} href={`#/${r}`} aria-current={i === index ? 'page' : undefined}><Icon name={icon} size={22} /><span>{names[i]}</span></a>
        ))}
      </nav>
      <div className="page">
        <header className={onHero ? 'top hero-top' : 'top'}>
          {onHero ? (fleetMode ? <h1>{tr('Tüm filo, {0} araç', [vehicles.length])}</h1> : <h1><Plate large>{vehicle.plate}</Plate><span>{vehicle.name}</span></h1>) : <h1>{titles[index]}</h1>}
          {vehicle && <button type="button" className="icon-button" aria-label={tr('Yenile')} title={tr('Yenile')} aria-busy={refreshing} onClick={async () => { setRefreshing(true); await refresh(); setRefreshing(false); }}><Icon name="refresh" /></button>}
          {vehicle && index !== 4 && <button type="button" className="picker" aria-label={tr('Araç seç')} onClick={() => setPicker(true)}>{!onHero && <Plate>{vehicle.plate}</Plate>}<Icon name="swap" /></button>}
        </header>
        <main>
          {recoveryKey && <RecoveryKey value={recoveryKey} toast={toast} onDone={dismissRecoveryKey} />}
          {error && data && <Notice onClick={() => void refresh()}>{tr('{0} Tekrar denemek için dokunun.', [error])}</Notice>}
          {!data ? (error ? <Empty title={tr('Veriler yüklenemedi')} text={error} action={[tr('Tekrar dene'), () => void refresh()]} /> : <div className="loading" role="status" aria-label={tr('Bekleyin')} />)
            : index === 4 ? <Garage go={go} />
            : !vehicle || !view ? <Empty title={index ? tr('Araç yok') : tr('Aracınızı ekleyin')} text={index ? null : tr('Plaka ve güncel kilometre yeterli.')} action={[tr('Araç ekle'), () => setAddVehicle(true)]} />
            : index === 0 ? <Overview go={go} openFuel={openFuel} />
            : index === 1 ? <History key={vehicle.id} openFuel={openFuel} />
            : index === 2 ? <Upkeep key={vehicle.id} />
            : <Reports key={vehicle.id} />}
        </main>
      </div>
      {editing && <FuelForm {...editing} onClose={() => setEditing(null)} />}
      {addVehicle && <VehicleForm onClose={(id) => { setAddVehicle(false); if (id && index === 0) toast(tr('Araç eklendi.')); }} />}
      {picker && <VehiclePicker showFleet={index === 0} onClose={() => setPicker(false)} onAdd={() => { setPicker(false); setAddVehicle(true); }} />}
      {seenVersion && seenVersion !== catalog.version && <WhatsNew onClose={markSeen} since={seenVersion} />}
      {!seenVersion && <Remember onDone={markSeen} />}
    </div>
  );
}

/** İlk girişte sürüm notu gösterilmez, yalnızca sürüm yazılır. */
function Remember({ onDone }: { onDone: () => void }) {
  useEffect(onDone, []);
  return null;
}

export function WhatsNew({ onClose, since }: { onClose: () => void; since?: string }) {
  const { catalog } = useStore();
  const upTo = since ? catalog.releases.findIndex((r) => r.version === since) : -1;
  const list = upTo > 0 ? catalog.releases.slice(0, upTo) : since ? catalog.releases.slice(0, 1) : catalog.releases;
  return (
    <Dialog title={tr('Yenilikler')} onClose={onClose}>
      <div className="form-body flush">
        {list.map((r) => (
          <section className="section" key={r.version}>
            <header><h2>{tr('Sürüm {0}', [r.version])}</h2><small>{fmt.shortDate(r.date)}</small></header>
            <div className="ledger">{r.changes.map(([title, text]) => <div className="line" key={title}><span className="grow"><b>{title}</b><small>{text}</small></span></div>)}</div>
          </section>
        ))}
      </div>
    </Dialog>
  );
}

function RecoveryKey({ value, toast, onDone }: { value: string; toast: (m: string) => void; onDone: () => void }) {
  const copy = async () => {
    try {
      await navigator.clipboard.writeText(value);
      toast(tr('Kopyalandı. Pano 60 sn sonra temizlenir.'));
      setTimeout(() => void clearClipboard(value), 60_000);
    } catch { toast(tr('Kopyalanamadı, elle yazın.')); }
  };
  return (
    <section className="recovery">
      <h2>{tr('Kurtarma anahtarı')}</h2>
      <p>{tr('Şifrenizi unutursanız gerekir, bir yere yazın.')}</p>
      <code>{value}</code>
      <div className="actions"><button type="button" className="link" onClick={copy}>{tr('Kopyala')}</button><button type="button" className="link" onClick={onDone}>{tr('Yazdım')}</button></div>
    </section>
  );
}
/** Sayfa arkada kaldıysa tarayıcı panoya yazdırmaz; öne gelince denenir. */
async function clearClipboard(value: string): Promise<void> {
  if (!document.hasFocus()) { addEventListener('focus', () => void clearClipboard(value), { once: true }); return; }
  try {
    // Kullanıcı bu arada başka bir şey kopyaladıysa ona dokunulmaz
    const now = await navigator.clipboard.readText().catch(() => value);
    if (now === value) await navigator.clipboard.writeText('');
  } catch { /* izin yok */ }
}

function VehiclePicker({ showFleet, onClose, onAdd }: { showFleet: boolean; onClose: () => void; onAdd: () => void }) {
  const { vehicles, vehicle, fleetMode, setFleetMode, select } = useStore();
  const all = showFleet && fleetMode;
  const option = (key: string, on: boolean, pick: () => void, body: React.ReactNode) => (
    <button type="button" className="line" key={key} aria-pressed={on} onClick={() => { pick(); onClose(); }}><span className="grow row">{body}</span>{on && <Icon name="check" />}</button>
  );
  return (
    <Dialog title={tr('Araç seç')} onClose={onClose} aside={<button type="button" className="link" onClick={onAdd}>{tr('Araç ekle')}</button>}>
      <div className="form-body flush"><div className="ledger">
        {showFleet && vehicles.length > 1 && option('all', all, () => setFleetMode(true), <b>{tr('Tüm filo ({0})', [vehicles.length])}</b>)}
        {vehicles.map((v) => option(v.id, !all && v.id === vehicle?.id, () => select(v.id), <><Plate>{v.plate}</Plate><span className="cut">{v.name}</span></>))}
      </div></div>
    </Dialog>
  );
}
