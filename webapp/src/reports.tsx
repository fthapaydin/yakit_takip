import { useRef, useState, type ReactNode } from 'react';
import { MonthChart, LineChart } from './charts';
import { core, fmt, parseDecimal, parseInteger, tr, UserError } from './core';
import { download, downloadPdf } from './photo';
import { useStore } from './store';
import { fileStem, importCsv, readTextFile, restoreBackup } from './transfer';
import { Dialog, Empty, Field, Form, Line, NumberField, Section, Select, Switch, Tabs } from './ui';

export function Reports() {
  const [tab, setTab] = useState<'charts' | 'calculator' | 'transfer'>('charts');
  return (
    <>
      <Tabs kind="page" value={tab} onChange={setTab} options={[['charts', tr('Grafikler')], ['calculator', tr('Hesapla')], ['transfer', tr('Aktar')]]} />
      {tab === 'charts' ? <Charts /> : tab === 'calculator' ? <Calculator /> : <Transfer />}
    </>
  );
}

function Charts() {
  const { view, unit } = useStore();
  const { summary: s, months, trend, stations, drivers, analyzed, expenses } = view!;
  if (!analyzed.length && !expenses.length) return <Empty title={tr('Henüz kayıt yok')} />;
  const split = [
    s.cityConsumption !== null && <Line key="c" label={tr('Şehir içi')} value={fmt.per100(s.cityConsumption, unit)} />,
    s.highwayConsumption !== null && <Line key="h" label={tr('Uzun yol')} value={fmt.per100(s.highwayConsumption, unit)} />,
    s.uttsCost > 0 && <Line key="u" label={tr('UTTS indirilebilir KDV')} value={fmt.money(s.uttsVat)} />,
  ].filter(Boolean);
  return (
    <>
      <div className="charts"><Section title={tr('Aylık gider')}><MonthChart months={months} /></Section>
      {analyzed.length > 0 && <Section title={tr('Tüketim')}><LineChart points={trend} unit={unit} average={s.consumption} />{split}</Section>}</div>
      {stations.length > 0 && <Section title={tr('İstasyonlar')}>{stations.map((x) => <Line key={x.name} label={x.name} note={tr('{0} dolum, ort. {1}', [x.fills, fmt.unitPrice(x.unitPrice, unit)])} value={x.consumption === null ? null : fmt.per100(x.consumption, unit)} />)}</Section>}
      {(drivers.length > 1 || (drivers.length === 1 && drivers[0].name !== tr('Şahsi (Kendim)'))) && <Section title={tr('Sürücüler')}>{drivers.map((d) => <Line key={d.name} label={d.name} note={[fmt.km(d.distanceKm), d.consumption !== null ? fmt.per100(d.consumption, unit) : null].filter(Boolean).join(', ')} value={fmt.money(d.cost)} />)}</Section>}
    </>
  );
}

type Mode = 'trip' | 'range' | 'fill' | 'hike' | 'job';
const NAMES = ['cons', 'price', 'tank', 'distance', 'budget', 'hike', 'start', 'end', 'extra', 'revenue'] as const;
type Name = (typeof NAMES)[number];

export function calculate(mode: Mode, d: Record<Name, number>, passengers: number, percent: number, unit: string): [string, string] | null {
  const missing = d.tank * (100 - percent) / 100;
  const qty = (v: number) => fmt.volume(v, unit);
  if (mode === 'trip') {
    const l = d.distance * d.cons / 100, cost = l * d.price;
    if (cost <= 0) return null;
    return [fmt.money(cost), passengers > 1 ? tr('{0}, kişi başı {1}', [qty(l), fmt.money(cost / passengers)]) : qty(l)];
  }
  if (mode === 'range') return d.cons > 0 && d.price > 0 && d.budget > 0 ? [fmt.km(Math.round(d.budget / d.price / d.cons * 100)), qty(d.budget / d.price)] : null;
  if (mode === 'fill') return missing > 0 && d.price > 0 ? [fmt.money(missing * d.price), qty(missing)] : null;
  if (mode === 'hike') return missing > 0 && d.hike > 0 ? [fmt.money(missing * d.hike), tr('Zamdan önce {0} alırsanız', [qty(missing)])] : null;
  const km = d.end - d.start;
  if (km <= 0 || d.cons <= 0 || d.price <= 0) return null;
  const fuel = km * d.cons / 100 * d.price;
  return [fmt.money(d.revenue - fuel - d.extra), tr('{0}, yakıt {1}', [fmt.km(km), fmt.money(fuel)])];
}

function Calculator() {
  const { vehicle, view, unit } = useStore();
  const { summary, analyzed, currentKm } = view!;
  const dec = (v: number | null | undefined) => (v == null ? '' : fmt.decimal(v));
  const [mode, setMode] = useState<Mode>('trip');
  const [f, setF] = useState<Record<Name, string>>(() => ({
    cons: dec(summary.consumption), price: dec(analyzed.at(-1)?.pricePerLiter), tank: dec(vehicle!.tank_capacity_liters), start: analyzed.length ? fmt.integer(currentKm) : '',
    distance: '', budget: '', hike: '', end: '', extra: '', revenue: '',
  }));
  const [passengers, setPassengers] = useState('1');
  const [percent, setPercent] = useState(25);
  const field = (name: Name, label: string, suffix: string, digits = 4, decimals = 2) => <NumberField key={name} label={label} value={f[name]} onChange={(v) => setF({ ...f, [name]: v })} suffix={suffix} digits={digits} decimals={decimals} />;
  const whole = (name: Name, label: string) => field(name, label, 'km', 7, 0);
  const pair = (a: ReactNode, b: ReactNode) => <div className="pair">{a}{b}</div>;
  const cons = field('cons', tr('Tüketim'), `${unit}/100`, 3), price = field('price', tr('Birim fiyat'), `₺/${unit}`), tank = field('tank', tr('Depo'), unit);
  const slider = <label className="slider">{tr('Depoda %{0} var', [percent])}<input type="range" min={0} max={95} step={5} value={percent} onChange={(e) => setPercent(Number(e.target.value))} /></label>;
  const values = Object.fromEntries(NAMES.map((n) => [n, (['distance', 'start', 'end'].includes(n) ? parseInteger(f[n]) : parseDecimal(f[n])) ?? 0])) as Record<Name, number>;
  const result = calculate(mode, values, Number(passengers), percent, unit);
  return (
    <div className="calculator">
      <Tabs kind="chips" value={mode} onChange={setMode} options={[['trip', tr('Yolculuk')], ['range', tr('Menzil')], ['fill', tr('Depo')], ['hike', tr('Zam farkı')], ['job', tr('Sefer kârı')]]} />
      {mode === 'trip' && <>{whole('distance', tr('Mesafe'))}{pair(cons, price)}<Select label={tr('Kişi')} value={passengers} onChange={setPassengers} options={[1, 2, 3, 4, 5, 6, 7, 8].map((n) => [String(n), String(n)] as const)} /></>}
      {mode === 'range' && <>{field('budget', tr('Bütçe'), '₺', 7)}{pair(cons, price)}</>}
      {mode === 'fill' && <>{pair(tank, price)}{slider}</>}
      {mode === 'hike' && <>{pair(tank, field('hike', tr('Beklenen zam'), `₺/${unit}`, 3))}{slider}</>}
      {mode === 'job' && <>{pair(whole('start', tr('Çıkış')), whole('end', tr('Varış')))}{pair(cons, price)}{pair(field('revenue', tr('Gelir'), '₺', 7), field('extra', tr('HGS ve diğer'), '₺', 7))}</>}
      <output aria-live="polite">{result && <><b>{result[0]}</b><small>{result[1]}</small></>}</output>
    </div>
  );
}

function Transfer() {
  const { user, vehicle, vehicles, rowsOf, data, language, toast, refresh } = useStore();
  const [period, setPeriod] = useState<'thisMonth' | 'lastMonth' | 'year'>('lastMonth');
  const [all, setAll] = useState(true);
  const [includeLines, setLines] = useState(true);
  const [maskPlates, setMask] = useState(false);
  const [busy, setBusy] = useState(false);
  const working = useRef(false);
  const [pasting, setPasting] = useState(false);
  const [text, setText] = useState('');
  const csvInput = useRef<HTMLInputElement>(null);
  const backupInput = useRef<HTMLInputElement>(null);
  const run = async (work: () => Promise<void> | void, failure = tr('İşlem tamamlanamadı. Tekrar deneyin.')) => {
    if (working.current) return;
    working.current = true;
    setBusy(true);
    try { await work(); } catch (e) { toast(e instanceof UserError ? e.message : failure); } finally { working.current = false; setBusy(false); }
  };
  const payload = { vehicle, ...rowsOf(vehicle!.id) };
  const stem = fileStem(vehicle!.plate);
  const csv = async (raw: string) => { try { toast(await importCsv(raw, vehicle!.id, data!)); } finally { await refresh(vehicle!.id); } };
  const pdf = () => run(() => downloadPdf({
    vehicles: (all ? vehicles : [vehicle!]).map((v) => ({ vehicle: v, ...rowsOf(v.id) })), period, ownerName: user!.fullName, includeLines, maskPlates,
  }, language), tr('PDF raporu oluşturulamadı.'));
  const input = (ref: typeof csvInput, accept: string, use: (t: string) => Promise<void>) => (
    <input ref={ref} type="file" hidden accept={accept} onChange={(e) => { const file = e.target.files?.[0]; e.target.value = ''; if (file) void run(async () => use(await readTextFile(file))); }} />
  );
  return (
    <>
      {busy && <div className="progress" role="status" aria-label={tr('Bekleyin')} />}
      <Section title={tr('PDF rapor')}>
        <div className="stack">
          <Tabs value={period} onChange={setPeriod} options={[['thisMonth', tr('Bu ay')], ['lastMonth', tr('Geçen ay')], ['year', tr('Bu yıl')]]} />
          {vehicles.length > 1 && <Switch label={tr('Tüm araçlar')} value={all} onChange={setAll} />}
          <Switch label={tr('Dolumları tek tek listele')} value={includeLines} onChange={setLines} />
          <Switch label={tr('Plakayı gizle')} value={maskPlates} onChange={setMask} />
          <button type="button" className="primary" disabled={busy} onClick={pdf}>{tr('PDF indir')}</button>
        </div>
      </Section>
      <Section title={tr('Dışarı aktar')}>
        <Line label={tr('Excel tablosu')} onClick={() => run(() => download(`kontak_rapor_${stem}.csv`, `\uFEFF${core<string>('csv', payload)}`, 'text/csv'))} />
        <Line label={tr('Yedek dosyası')} onClick={() => run(() => download(`kontak_yedek_${stem}.json`, core<string>('backup', payload), 'application/json'))} />
      </Section>
      <Section title={tr('İçeri aktar')}>
        <Line label={tr('Fuelio, Drivvo veya Excel (CSV)')} onClick={() => csvInput.current!.click()} />
        <Line label={tr('Kontak yedeği')} onClick={() => backupInput.current!.click()} />
        <Line label={tr('Metin yapıştır')} onClick={() => setPasting(true)} />
      </Section>
      {input(csvInput, '.csv,.txt,text/csv,text/plain', csv)}
      {input(backupInput, '.json,application/json', async (raw) => { let id: string | undefined; try { const r = await restoreBackup(raw, data!); id = r.vehicleId; toast(r.message); } finally { await refresh(id); } })}
      {pasting && (
        <Dialog title={tr('Metinden aktar')} onClose={() => setPasting(false)}>
          <Form submit={tr('Aktar')} onSubmit={async () => { await csv(text); setText(''); setPasting(false); }}><Field label={tr('Tarih;Km;Litre;Birim fiyat;Tutar;İstasyon')} rows={7} value={text} onChange={setText} /></Form>
        </Dialog>
      )}
    </>
  );
}
