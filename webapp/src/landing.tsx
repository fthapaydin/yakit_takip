import { useEffect, useMemo, useState, type ReactNode } from 'react';
import { LineChart, MonthChart } from './charts';
import { core, fmt, parseDecimal, parseInteger, tr, type Catalog, type VehicleView } from './core';
import './landing.css';
import { Count, RollingOdometer, useSeen } from './motion';
import { FillRow } from './overview';
import { calculate } from './reports';
import { demo } from './start';
import { useStore } from './store';
import { BrandMark, Dial, Icon, Line, Meter, NumberField, Odometer, Plate, Tabs } from './ui';
import type { YearView } from './year';

/** Karşılama sayfası (spec 20 §6, spec 26): yalnızca uygulamada çalışan özellikler anlatılır. */

/** Google Play'deki sürüm. 1.3.0 yayına girince burada da yükseltilir: aşağıdaki yeni özellikler ancak o zaman anlatılır. */
const STORE_VERSION: string = '1.2.0';
const NEW = STORE_VERSION !== '1.2.0';

const DAY = 86_400_000;
/** gün önce, km, litre, birim fiyat; son dördü "Dolum ekle" düğmesiyle gelir. */
const FILLS = [
  [160, 41980, 40.2, 43.9], [138, 42640, 38.1, 44.3], [117, 43350, 41.6, 44.8], [95, 44010, 36.9, 45.1], [74, 44760, 42.8, 45.6], [52, 45430, 37.2, 46.1], [31, 46140, 38.8, 46.4], [9, 46820, 36.4, 46.9],
  [6, 47510, 35.1, 46.9], [4, 48230, 38.6, 47.1], [2, 48890, 36.2, 47.1], [0, 49640, 37.4, 47.2],
];
const EXTRA = 4;
const TYRES_AT = 45200;

/** Örnek aracın kayıtları bugüne göre üretilir; sayıları uygulamanın kendisi hesaplar. */
function sampleView(catalog: Catalog, extra: number): { view: VehicleView; year: YearView | null } {
  const at = (days: number) => new Date(Date.now() - days * DAY).toISOString();
  const base = { vehicle_id: 'ornek', owner_id: 'ornek' };
  const vehicle = { id: 'ornek', owner_id: 'ornek', name: 'Renault Clio', plate: '34ABC123', fuel_type: 'diesel', initial_km: 41000, tank_capacity_liters: 50, monthly_budget: 6000, created_at: at(200) };
  const stations = [tr('Çevre yolu'), tr('Merkez'), tr('Sahil yolu')];
  const drivers = ['Ayşe', 'Mehmet', 'Deniz'];
  const entries = FILLS.slice(0, FILLS.length - EXTRA + extra).map(([days, km, liters, price], i) => ({
    ...base, id: `f${i}`, driver_id: `d${i % 3}`, driver_name: drivers[i % 3], odometer_km: km, liters, price_per_liter: price, total_cost: Math.round(liters * price * 100) / 100, is_full_tank: 1, is_reserve_light_on: 0,
    is_utts_verified: i % 2 ? 1 : 0, driving_condition: i % 2 ? 'highway' : 'city', recorded_at: at(days), created_at: at(days), station_name: stations[(i >> 1) % 3], has_image: 0,
  }));
  const stored = (list: { code: string; storedTitle: string }[], code: string) => list.find((x) => x.code === code)!.storedTitle;
  const expense = (id: string, days: number, category: string, amount: number) => ({ ...base, id, category, title: stored(catalog.expenseCategories, category), amount, odometer_km: null, notes: null, recorded_at: at(days), created_at: at(days), has_image: 0 });
  const reminder = (id: string, type: string, days: number | null, km: number | null) => ({ ...base, id, type, title: stored(catalog.reminderTypes, type), target_km: km, target_date: days === null ? null : at(-days), interval_km: null, interval_months: null, is_completed: 0, notes: null, created_at: at(90) });
  const rows = {
    vehicle, entries, expenses: [expense('e2', 40, 'tire', 1250), expense('e1', 102, 'maintenance', 2400)],
    reminders: [reminder('r1', 'tuvturk_inspection', 7, null), reminder('r2', 'traffic_insurance', 26, null), reminder('r3', 'periodic_service', null, 51500), reminder('r4', 'tire_change', 91, null)],
  };
  const view = core<VehicleView>('view', rows);
  return { view, year: core<YearView | null>('year', { ...rows, year: view.years[0] }) };
}

/** Mağaza bağlantısı; `from` yalnızca bağlantının sayfadaki yerini söyler. */
function StoreButton({ from, className, short }: { from: string; className: string; short?: boolean }) {
  const { catalog } = useStore();
  return <a className={className} href={`${catalog.storeUrl}&referrer=${encodeURIComponent(`utm_source=site&utm_content=${from}`)}`} target="_blank" rel="noopener"><Icon name="download" size={20} />{short ? tr('İndir') : tr('Google Play’den indir')}</a>;
}
const tryRoute = demo ? 'giris' : 'kayit';
const tryLabel = () => (demo ? tr('Örnek hesapla dene') : tr('Tarayıcıda hesap oluştur'));

const Sample = () => <small className="sample">{tr('ÖRNEK')}</small>;

/** Göstergenin arkasındaki kadran çizgileri. */
const per100 = (v: number) => fmt.per100(v, 'L');

function Gauge({ view, extra, addFill }: { view: VehicleView; extra: number; addFill: () => void }) {
  const s = view.summary, last = view.analyzed.at(-1)!;
  return (
    <div className="gauge" id="ornek">
      <Dial />
      <div className="gauge-top"><Plate large>34ABC123</Plate><span>Renault Clio</span><Sample /></div>
      <RollingOdometer km={view.currentKm} />
      <dl>
        <div><dt>{tr('Ortalama tüketim')}</dt><dd><Count value={s.consumption ?? 0} format={(v) => fmt.per100(v, 'L')} /></dd></div>
        <div><dt>{tr('Km maliyeti')}</dt><dd><Count value={s.ownershipPerKm ?? 0} format={(v) => fmt.costPerKm(v)} /></dd></div>
        <div><dt>{tr('Toplam gider')}</dt><dd><Count value={s.fuelCost + s.expenseCost} format={(v) => fmt.money(v)} /></dd></div>
      </dl>
      <div className="gauge-last" key={last.id}><span><small>{tr('Son dolum')}</small>{last.stationName}, {fmt.volume(last.liters, 'L')}</span><b>{fmt.money(last.totalCost)}</b></div>
      <button type="button" onClick={addFill}><Icon name={extra < EXTRA ? 'plus' : 'refresh'} size={18} />{extra < EXTRA ? tr('Örneğe dolum ekle') : tr('Örneği başa al')}</button>
    </div>
  );
}

const VIEWS = [['overview', 'gauge'], ['history', 'receipt'], ['service', 'wrench'], ['reports', 'chart'], ['garage', 'garage']] as const;
type View = (typeof VIEWS)[number][0];
const viewNames = () => [tr('Özet'), tr('Geçmiş'), tr('Bakım'), tr('Rapor'), tr('Garaj')];

function Screen({ tab, view, small }: { tab: View; view: VehicleView; small?: boolean }) {
  const s = view.summary;
  const totals = (
    <div className="ledger">
      <Line label={tr('Ortalama tüketim')} value={s.consumption === null ? null : fmt.per100(s.consumption, 'L')} />
      <Line label={tr('Km maliyeti')} value={s.ownershipPerKm === null ? null : fmt.costPerKm(s.ownershipPerKm)} />
      <Line label={tr('Yakıt')} note={fmt.volume(s.liters, 'L')} value={fmt.money(s.fuelCost)} />
      <Line label={tr('Bakım ve gider')} value={fmt.money(s.expenseCost)} />
    </div>
  );
  const fills = (count: number) => <div className="ledger">{view.analyzed.slice(-count).reverse().map((f) => <FillRow key={f.id} fill={f} unit="L" />)}</div>;
  const reminders = (count: number) => <div className="ledger">{view.reminders.slice(0, count).map((r) => <Line key={r.id} label={r.displayTitle} value={r.status.replaceAll(' • ', ', ')} tone={r.overdue ? 'danger' : r.dueSoon ? 'warning' : ''} />)}</div>;
  if (tab === 'overview') return <><div className="screen-km"><Odometer km={view.currentKm} /></div>{small ? <>{reminders(2)}{totals}</> : <div className="screen-pair"><div>{reminders(2)}{totals}</div>{fills(5)}</div>}</>;
  if (tab === 'history') return fills(small ? 7 : 6);
  if (tab === 'service') return <div className={small ? '' : 'screen-pair'}>{reminders(4)}{<div className="ledger">{view.expenses.map((e) => <Line key={e.id} label={e.displayTitle} note={fmt.shortDate(e.recordedAt)} value={fmt.money(e.amount)} />)}</div>}</div>;
  if (tab === 'reports') return <div className={small ? '' : 'screen-pair'}><MonthChart months={view.months} /><LineChart name={tr('Tüketim')} points={view.trend} format={per100} average={s.consumption} /></div>;
  return (
    <div className="ledger">
      <Line label={<Plate>34ABC123</Plate>} note="Renault Clio" value={fmt.km(view.currentKm)} />
      <Line label={tr('Torpido')} note={tr('Lastik, yağ, poliçe')} />
      <Line label={tr('Km karnesi')} note={tr('{0} kayıt', [view.passport.logs])} />
      <Line label={tr('Sürücüler')} note="Ayşe, Mehmet, Deniz" />
    </div>
  );
}

const places = (): [string, string, string][] => [
  [tr('Kayıtların yeri'), tr('Telefonun içinde'), demo ? tr('Bu sekmede, kapatınca silinir') : tr('Sunucuda')],
  [tr('Hesap'), NEW ? tr('Gerekmez') : tr('Telefonun içinde açılır'), demo ? tr('Örnek hesap hazır') : tr('Gerekir')],
  [tr('Fiş okuma'), tr('Telefonun içinde'), tr('Tarayıcının içinde')],
  [tr('Yaklaşan bakım'), tr('Bildirim gelir'), tr('Özet sayfasının üstünde görünür')],
  [tr('Tablo, yedek, PDF'), tr('Paylaşım menüsünden'), tr('Dosya olarak iner')],
  [tr('İnternet'), tr('Gerekmez'), tr('Gerekir')],
];

/** Aynı kayıt iki ekranda; sekme ikisini birlikte değiştirir. */
function Devices({ view }: { view: VehicleView }) {
  const [tab, setTab] = useState<View>('overview');
  const names = viewNames();
  const tabs = (size: number) => VIEWS.map(([id, icon], i) => <button type="button" key={id} aria-pressed={tab === id} onClick={() => setTab(id)}><Icon name={icon} size={size} />{names[i]}</button>);
  return (
    <section className="devices" id="telefon">
      <div className="intro"><h2>{tr('Telefonda ve tarayıcıda')}</h2><p>{demo ? tr('Telefonda kayıtlarınız telefonunuzda durur. Buradaki deneme sürümünde aynı ekranları örnek kayıtlarla gezersiniz.') : tr('Aynı ekranlar iki tarafta da var. Birinden aldığınız yedek dosyası diğerinde açılır.')}</p></div>
      <div className="stage">
        <div className="browser">
          <div className="side"><div className="side-brand"><BrandMark size={28} /><b>Kontak</b></div>{tabs(20)}</div>
          <div className="view"><header><b>{names[VIEWS.findIndex(([id]) => id === tab)]}</b><Plate>34ABC123</Plate><Sample /></header><Screen tab={tab} view={view} /></div>
        </div>
        <div className="phone">
          <header><Plate>34ABC123</Plate><Sample /></header>
          <div className="view"><Screen tab={tab} view={view} small /></div>
          <div className="dock">{tabs(20)}</div>
        </div>
      </div>
      <table>
        <thead><tr><td /><th>{tr('Telefon')}</th><th>{tr('Tarayıcı')}</th></tr></thead>
        <tbody>{places().map(([name, phone, web]) => <tr key={name}><th scope="row">{name}</th><td data-label={tr('Telefon')}>{phone}</td><td data-label={tr('Tarayıcı')}>{web}</td></tr>)}</tbody>
      </table>
    </section>
  );
}

/** Fişin satırları; `field` olanlar formdaki alanı doldurur, `hidden` olanlar karartılır. */
const RECEIPT = [
  { text: 'VKN 1234567890', hidden: true }, { text: 'PLAKA 34 ABC 123' },
  { text: 'MOTORİN', value: '42,50 L', field: 0 }, { text: 'BİRİM FİYAT', value: '46,90', field: 1 },
  { text: 'KDV %20', value: '332,21' }, { text: 'TOPLAM', value: '1.993,25', field: 2 }, { text: 'KART 4543 12** **** 3456', hidden: true },
] as const;

/** Ekrana girince satırlar sırayla okunur ve form dolar; sonra satıra gelince fişteki yeri işaretlenir. */
function FromReceipt() {
  const rows = [[tr('Miktar'), fmt.volume(42.5)], [tr('Birim fiyat'), fmt.unitPrice(46.9)], [tr('Tutar'), fmt.money(1993.25)]];
  const [ref, seen] = useSeen<HTMLElement>();
  const [run, setRun] = useState(0);
  const [read, setRead] = useState(0);
  const [picked, setPicked] = useState<number | null>(null);
  useEffect(() => {
    if (!seen) return;
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) { setRead(rows.length); return; }
    setRead(0); setPicked(null);
    const timers = rows.map((_, i) => setTimeout(() => setRead(i + 1), 700 + i * 800));
    return () => timers.forEach(clearTimeout);
  }, [seen, run]);
  const active = picked ?? Math.max(0, read - 1);
  return (
    <section className="band reading" id="fis" ref={ref}>
      <div>
        <h2>{tr('Fiş fotoğrafından yakıt kaydı')}</h2>
        <ol>
          <li>{tr('Fişin fotoğrafını çekin veya seçin.')}</li>
          <li>{tr('Miktar, birim fiyat, tutar ve istasyon forma yazılır.')}</li>
          <li>{tr('Kontrol edip kaydedin. Değerler birbirini tutmuyorsa uyarı çıkar.')}</li>
        </ol>
        <p>{tr('Silik fişte fotoğrafı atlayıp değerleri elle yazabilirsiniz.')}</p>
        <button type="button" className="outline" onClick={() => setRun(run + 1)}>{tr('Yeniden oku')}</button>
      </div>
      <div className={seen && read < rows.length ? 'receipt scanning' : 'receipt'} role="img" aria-label={tr('Örnek fiş')}>
        <h3>{tr('ÖRNEK FİŞ')}</h3>
        {RECEIPT.map((r) => (
          <div key={r.text} className={['hidden' in r ? 'hidden' : '', read > 0 && 'field' in r && r.field === active ? 'active' : '', r.text === 'TOPLAM' ? 'total' : ''].join(' ')}>
            <span>{r.text}</span>{'value' in r && <b>{r.value}</b>}
          </div>
        ))}
      </div>
      <div className="sheet">
        <header><b>{tr('Yakıt ekle')}</b><Sample /></header>
        {rows.map(([label, value], i) => (
          <button type="button" className={read > 0 && i === active ? 'line active' : 'line'} key={label} aria-pressed={i === active} onClick={() => setPicked(i)} onPointerEnter={() => { if (read === rows.length) setPicked(i); }}>
            <span className="grow">{label}</span><span className={i < read ? 'value typed' : 'value waiting'}>{value}</span>
          </button>
        ))}
        <p className="aside"><span className="bar" />{tr('Kart ve vergi numarası kaydedilmeden önce karartılır.')}</p>
      </div>
    </section>
  );
}

function Tile({ title, text, size = '', children }: { title: string; text: string; size?: string; children: ReactNode }) {
  return <article className={`tile ${size}`}><h3>{title}</h3><p>{text}</p><div className="tile-body">{children}</div></article>;
}

function Features({ view, year }: { view: VehicleView; year: YearView | null }) {
  const s = view.summary, p = view.passport;
  return (
    <section className="band shade" id="ozellikler">
      <div className="intro"><h2>{tr('Kayıtlarınızdan çıkanlar')}</h2><p>{tr('Buradaki bütün sayılar yukarıdaki örnek araçtan hesaplanır. Örneğe dolum eklerseniz onlar da değişir.')}</p></div>
      <div className="tiles">
        <Tile size="wide" title={tr('Tüketim')} text={tr('Her dolu depoda hesaplanır, kısmi dolumlar ortalamayı bozmaz.')}><LineChart name={tr('Tüketim')} points={view.trend} format={per100} average={s.consumption} /></Tile>
        <Tile size="wide" title={tr('Aylık gider')} text={tr('Yakıt, bakım, sigorta, vergi ve otoyol bir arada.')}><MonthChart months={view.months} /></Tile>
      </div>
      <div className="tiles more" tabIndex={0} role="group" aria-label={tr('Diğer özellikler')}>
        {view.budget && <Tile size="wide" title={tr('Aylık bütçe')} text={tr('Ay bitmeden ne kadar kaldığını gösterir, sınıra yaklaşınca haber verir.')}><div className="budget"><span className="split"><b>{view.budget.headline}</b><small>{tr('{0} üzerinden', [fmt.money(view.budget.amount)])}</small></span><Meter value={Math.min(1, view.budget.ratio)} tone={{ calm: 'calm', near: 'warning', over: 'danger' }[view.budget.level]} /></div></Tile>}
        {year && <Tile size="wide" title={tr('Yıl özeti')} text={tr('Yılın yolu ve gideri tek kartta, görsel olarak paylaşılır. Görselde plaka yoktur.')}><Line label={tr('{0} yılında', [year.year])} value={`${fmt.km(year.distanceKm)}, ${fmt.money(year.totalCost)}`} /></Tile>}
        <Tile title={tr('Yaklaşan bakım')} text={tr('Tarihe veya kilometreye göre hatırlatır, tamamlanınca sıradakini kurar.')}>{view.reminders.slice(0, 3).map((r) => <Line key={r.id} label={r.displayTitle} value={r.status.replaceAll(' • ', ', ')} tone={r.overdue ? 'danger' : r.dueSoon ? 'warning' : ''} />)}</Tile>
        <Tile title={tr('İstasyonlar')} text={tr('Hangi istasyonda litreyi kaça aldığınız ve o yakıtla ne yaktığınız.')}>{view.stations.slice(0, 3).map((x) => <Line key={x.name} label={x.name} note={fmt.unitPrice(x.unitPrice, 'L')} value={x.consumption === null ? null : fmt.per100(x.consumption, 'L')} />)}</Tile>
        <Tile title={tr('Sürücüler')} text={tr('Aracı kullanan herkesin yolu, tüketimi ve tutarı ayrı görünür.')}>{view.drivers.slice(0, 3).map((d) => <Line key={d.name} label={d.name} note={[fmt.km(d.distanceKm), d.consumption === null ? null : fmt.per100(d.consumption, 'L')].filter(Boolean).join(', ')} value={fmt.money(d.cost)} />)}</Tile>
        <Tile title={tr('Torpido')} text={tr('Lastik ölçüsü, yağ, poliçe ve yol yardım numarası')}><Line label={tr('Lastik')} value="205/55 R16" /><Line label={tr('Motor yağı')} value="5W-30" /><Line label={tr('Takılı lastiklerle gidilen yol')} value={fmt.km(view.currentKm - TYRES_AT)} /></Tile>
        <Tile title="UTTS" text={tr('Faturalı dolumları işaretleyin, indirilecek KDV toplansın.')}><Line label={tr('Faturalı dolum')} value={fmt.integer(view.analyzed.filter((f) => f.isUttsVerified).length)} /><Line label={tr('Faturalı yakıt')} value={fmt.money(s.uttsCost)} /><Line label={tr('UTTS indirilebilir KDV')} value={fmt.money(s.uttsVat)} /></Tile>
        <Tile title={tr('Km karnesi')} text={tr('Aracı satarken gösterebileceğiniz kilometre ve bakım dökümü.')}><Line label={tr('Kayıt sayısı')} value={fmt.integer(p.logs)} /><Line label={tr('Kayıtlı yol')} value={fmt.km(p.spanKm)} /><Line label={tr('Kilometre sırası')} value={p.ordered ? tr('Tutarlı') : tr('Tutarsız')} tone={p.ordered ? 'positive' : 'danger'} /></Tile>
      </div>
    </section>
  );
}

function TripCost() {
  const { language } = useStore();
  const start = useMemo(() => ({ distance: fmt.integer(450), cons: fmt.decimal(6.5), price: fmt.decimal(46.9) }), [language]);
  const [f, setF] = useState(start);
  useEffect(() => { setF(start); }, [start]);
  const n = { cons: parseDecimal(f.cons) ?? 0, price: parseDecimal(f.price) ?? 0, distance: parseInteger(f.distance) ?? 0, tank: 0, budget: 0, hike: 0, start: 0, end: 0, extra: 0, revenue: 0 };
  const result = calculate('trip', n, 1, 0, 'L');
  return (
    <div className="trip" id="hesapla">
      <h2>{tr('Yol kaça gelir')}</h2>
      <p>{tr('Kendi değerlerinizi yazın. Uygulamada tüketim kayıtlarınızdan gelir.')}</p>
      <output aria-live="polite">{result ? <><b>{result[0]}</b><small>{result[1]}</small></> : <small>{tr('Üç değeri de yazın.')}</small>}</output>
      <input type="range" min={10} max={2000} step={10} value={n.distance} aria-label={tr('Mesafe, km')} onChange={(e) => setF({ ...f, distance: fmt.integer(Number(e.target.value)) })} />
      <NumberField label={tr('Mesafe')} value={f.distance} onChange={(distance) => setF({ ...f, distance })} suffix="km" digits={5} />
      <div className="pair">
        <NumberField label={tr('Tüketim')} value={f.cons} onChange={(cons) => setF({ ...f, cons })} suffix="L/100" digits={3} decimals={2} />
        <NumberField label={tr('Birim fiyat')} value={f.price} onChange={(price) => setF({ ...f, price })} suffix="₺/L" digits={3} decimals={2} />
      </div>
    </div>
  );
}

function Fleet() {
  const cars: [string, string, number][] = [['34ABC123', 'Renault Clio', 8420], ['06ABC123', 'Fiat Doblo', 14960], ['35ABC123', 'Ford Transit', 21310]];
  const max = Math.max(...cars.map((c) => c[2]));
  return (
    <div className="fleet">
      <h2>{tr('Birden çok araç')}</h2>
      <p>{tr('Her aracın kaydı ayrı tutulur. Filo görünümü toplamı verir, dönem raporu PDF olarak iner.')}</p>
      <div className="sheet">
        <header><b>{tr('Bu ay')}</b><Sample /></header>
        {cars.map(([plate, name, cost]) => (
          <div className="line" key={plate}><span className="grow"><span className="car"><Plate>{plate}</Plate>{name}</span><svg className="meter" viewBox="0 0 100 4" preserveAspectRatio="none" aria-hidden="true"><path d="M0 2H100" /><path d={`M0 2H${cost / max * 100}`} /></svg></span><span className="value">{fmt.money(cost)}</span></div>
        ))}
        <div className="line"><b className="grow">{tr('Toplam')}</b><b className="value">{fmt.money(cars.reduce((a, c) => a + c[2], 0))}</b></div>
      </div>
    </div>
  );
}

const protections = (): [string, string, string][] => [
  ['lock', tr('Kayıtlarınız'), tr('Telefon uygulamasında telefonunuzun içinde durur, bize gönderilmez.')],
  ['camera', tr('Fiş fotoğrafı'), tr('Telefonunuzda veya tarayıcınızda okunur. Yalnızca yakıt, tutar, tarih gibi satırlar açık kalır, gerisi karartılıp kaydedilir.')],
  ['pin', tr('Konum'), tr('Fotoğrafın içindeki konum ve cihaz bilgisi silinir.')],
  ['refresh', tr('Yedek'), NEW ? tr('Android’de telefonunuzun kendi Google yedeğine eklenir, isterseniz kapatırsınız. Dosya olarak da alabilirsiniz.') : tr('Bütün araçları tek dosyaya yedekler, yeni telefonunuzda geri yüklersiniz.')],
  ['block', tr('Reklam ve izleme'), tr('İkisi de yok. Verileriniz satılmaz.')],
  ['trash', tr('Silme'), tr('Araçlar, kayıtlar ve fotoğraflar Garaj sayfasından birlikte silinir.')],
];

const questions = (): [string, string][] => [
  [tr('Uygulama ücretli mi?'), tr('Hayır. Bütün özellikler ücretsizdir. Reklam ve abonelik yoktur.')],
  NEW ? [tr('Hesap açmam gerekir mi?'), tr('Hayır. Uygulamayı açıp aracınızı ekleyin. İsterseniz sonradan hesap oluşturursunuz, kayıtlarınız yerinde kalır.')]
    : [tr('Şifremi unutursam ne olur?'), tr('Hesap açarken verilen kurtarma anahtarıyla yeni şifre belirlersiniz. Anahtar bir kez gösterilir, yazıp saklayın.')],
  [tr('Telefonum değişirse kayıtlarım kaybolur mu?'), NEW ? tr('Hayır. Otomatik yedek açıksa yeni telefona kurunca kayıtlarınızı geri yüklemeyi önerir. Rapor sayfasından yedek dosyası da alabilirsiniz.') : tr('Rapor sayfasından aldığınız yedek dosyasını yeni telefonunuzda geri yükleyin. Uygulamayı silmeden önce yedek alın.')],
  [tr('iPhone’da kullanabilir miyim?'), demo ? tr('iPhone uygulaması henüz yok. Buradaki deneme sürümü iPhone’un tarayıcısında da açılır.') : tr('iPhone uygulaması henüz yok. Bu sayfada hesap oluşturup tarayıcıdan kullanabilirsiniz.')],
  [tr('Başka uygulamadaki kayıtlarımı aktarabilir miyim?'), tr('Evet. Fuelio, Drivvo veya Excel’den aldığınız CSV dosyasını Rapor sayfasından yükleyin. Aynı kayıt iki kez eklenmez.')],
  [tr('Depoyu doldurmadan yakıt alırsam hesap bozulur mu?'), tr('Hayır. Dolumu “Kısmi” olarak işaretleyin, tüketim bir sonraki dolu depoda hesaplanır.')],
  NEW ? [tr('Hangi araçları ekleyebilirim?'), tr('Otomobil, motosiklet ve ticari araç; benzin, dizel, LPG, hibrit veya elektrik. LPG’li araçta iki yakıtın tüketimi ayrı hesaplanır.')]
    : [tr('LPG’li veya elektrikli araç ekleyebilir miyim?'), tr('Evet. LPG’li araçta hangi yakıtı aldığınızı seçersiniz, elektrikli araçta miktar kWh yazılır.')],
  [tr('Kayıt sayısında sınır var mı?'), tr('Bir hesapta 200 araç, 20.000 yakıt kaydı ve 20.000 gider tutulabilir.')],
];

/** Aynı anda bir yanıt açık kalır; açık soruya yeniden basınca kapanır. */
function Questions() {
  const [open, setOpen] = useState<number | null>(null);
  return (
    <section className="band faq" id="sorular">
      <h2>{tr('Sık sorulan sorular')}</h2>
      <div className="questions">
        {questions().map(([q, a], i) => (
          <details key={i} open={open === i}>
            <summary onClick={(e) => { e.preventDefault(); setOpen(open === i ? null : i); }}>{q}<Icon name="right" size={18} /></summary>
            <p>{a}</p>
          </details>
        ))}
      </div>
    </section>
  );
}

function Footer({ policy }: { policy: string }) {
  const { language, setLanguage, catalog } = useStore();
  const contact = useMemo(() => core<{ contact: string }>('policy').contact, []);
  return (
    <footer className="footer">
      <div className="footer-top">
        <div><div className="footer-brand"><BrandMark size={40} /><b>Kontak</b></div><p>{tr('Aracınızın yakıt ve masraf defteri')}</p></div>
        <div><h3>{tr('İletişim')}</h3><p>{tr('Soru, öneri veya hata bildirmek için yazın.')}</p><a className="mail" href={`mailto:${contact}`}>{contact}</a></div>
        <nav aria-label={tr('Sayfa bölümleri')}><h3>{tr('Sayfa')}</h3><a href="#ozellikler">{tr('Özellikler')}</a><a href="#telefon">{tr('Telefon ve tarayıcı')}</a><a href="#hesapla">{tr('Yol hesabı')}</a><a href="#sorular">{tr('Sorular')}</a></nav>
        <nav aria-label={tr('Uygulama')}><h3>{tr('Uygulama')}</h3><a href={catalog.storeUrl} target="_blank" rel="noopener">Google Play</a>{demo ? <a href="#/giris">{tr('Örnek hesapla dene')}</a> : <><a href="#/kayit">{tr('Hesap oluştur')}</a><a href="#/giris">{tr('Giriş yap')}</a><a href="#/sifre">{tr('Şifremi unuttum')}</a></>}<a href={policy}>{tr('Gizlilik politikası')}</a></nav>
      </div>
      <div className="footer-end"><span>© {new Date().getFullYear()} Kontak</span><span>{tr('Sürüm {0}', [catalog.version])}</span><Tabs value={language} onChange={setLanguage} options={[['tr', 'Türkçe'], ['en', 'English']]} /></div>
    </footer>
  );
}

export function Landing({ go }: { go: (to: string) => void }) {
  const { language, setLanguage, catalog } = useStore();
  const [extra, setExtra] = useState(0);
  const { view, year } = useMemo(() => sampleView(catalog, extra), [catalog, extra]);
  const policy = `${import.meta.env.BASE_URL}${language === 'tr' ? 'gizlilik' : 'privacy'}.html`;
  useEffect(() => { document.title = `Kontak: ${tr('araç yakıt takip ve gider uygulaması')}`; }, [language]);
  return (
    <div className="landing">
      <header className="bar">
        <a className="bar-brand" href="#/" onClick={() => scrollTo({ top: 0 })}><BrandMark size={34} /><b>Kontak</b></a>
        <nav aria-label={tr('Sayfa bölümleri')}><a href="#ozellikler">{tr('Özellikler')}</a><a href="#hesapla">{tr('Hesapla')}</a><a href="#guvenlik">{tr('Güvenlik')}</a><a href="#sorular">{tr('Sorular')}</a></nav>
        <Tabs value={language} onChange={setLanguage} options={[['tr', 'TR'], ['en', 'EN']]} />
        <button type="button" className={demo ? 'bar-in extra' : 'bar-in'} onClick={() => go('giris')}>{demo ? tr('Dene') : tr('Giriş yap')}</button>
        <StoreButton from="ust" className="bar-get" short />
        <span className="road" aria-hidden="true" />
      </header>
      <section className="opening">
        <div>
          <h1>{tr('Aracınızın yakıt ve masraf defteri')}</h1>
          <p>{tr('Fişin fotoğrafını ekleyin, değerler forma yazılsın. Tüketimi, kilometre maliyetini ve yaklaşan bakımı tek yerde görün.')}</p>
          <div className="calls">
            <StoreButton from="acilis" className="primary" />
            <button type="button" className="on-petrol" onClick={() => go(tryRoute)}>{tryLabel()}</button>
          </div>
          <ul>{[tr('Ücretsiz'), tr('Reklam yok'), NEW ? tr('Hesap gerekmez') : tr('İnternetsiz çalışır')].map((x) => <li key={x}><Icon name="check" size={18} />{x}</li>)}</ul>
        </div>
        <Gauge view={view} extra={extra} addFill={() => setExtra(extra < EXTRA ? extra + 1 : 0)} />
      </section>
      <Devices view={view} />
      <FromReceipt />
      <Features view={view} year={year} />
      <section className="band halves"><TripCost /><Fleet /></section>
      <section className="safety" id="guvenlik">
        <h2>{tr('Gizlilik ve güvenlik')}</h2>
        <dl>{protections().map(([icon, title, text]) => <div key={title}><Icon name={icon} size={24} /><dt>{title}</dt><dd>{text}</dd></div>)}</dl>
        <a href={policy}>{tr('Gizlilik politikası')}</a>
      </section>
      <Questions />
      <section className="closing"><h2>{tr('Başlamak için plaka ve kilometre yeterli')}</h2><div className="get"><img src={`${import.meta.env.BASE_URL}web/qr.svg`} width={124} height={124} alt={tr('Google Play sayfasının QR kodu')} loading="lazy" /><span><StoreButton from="alt" className="dark" /><small>{tr('Telefonunuzun kamerasıyla kodu okutun.')}</small></span></div></section>
      <Footer policy={policy} />
    </div>
  );
}
