import { useEffect, useMemo, useState } from 'react';
import { api } from './api';
import { MonthChart } from './charts';
import { fmt, searchKey, tr, type Fill, type Reminder, type Vehicle } from './core';
import { Count, RollingOdometer } from './motion';
import { useStore } from './store';
import { Board, CATEGORY_ICONS, Confirm, DateStub, Dial, Empty, Expand, Icon, IconTile, Line, Meter, Notice, Plate, Section, ServerPhoto, Tabs } from './ui';

type OpenFuel = (vehicle?: Vehicle | null, fill?: Fill) => void;

const Search = ({ value, onChange, label }: { value: string; onChange: (v: string) => void; label: string }) => (
  <label className="search"><Icon name="search" /><input type="search" value={value} placeholder={label} aria-label={label} onChange={(e) => onChange(e.target.value)} /></label>
);

export function FillRow({ fill, unit, onEdit, onDelete }: { fill: Fill; unit: string; onEdit?: () => void; onDelete?: () => void }) {
  const { catalog } = useStore();
  const [detail, setDetail] = useState<Fill['anomalies'][number] | null>(null);
  const worst = fill.anomalies.some((a) => a.critical) ? 'danger' : fill.anomalies.length ? 'warning' : null;
  const when = new Date(fill.recordedAt);
  const dc = fill.consumptionDelta;
  const mark = fill.isBaseline ? tr('ilk kayıt') : null;
  return (
    <Expand header={<>
      <DateStub iso={fill.recordedAt} />
      <span className="grow">
        <span>{fill.stationName?.trim() || fmt.km(fill.odometerKm)}</span>
        <small>{[fmt.volume(fill.liters, unit), fill.distanceDeltaKm ? `+${fmt.km(fill.distanceDeltaKm)}` : null, mark, fill.isFullTank ? null : fill.isReserveLightOn ? tr('Yedekte') : tr('Kısmi')].filter(Boolean).join(', ')}</small>
      </span>
      {worst && <span className={`flag ${worst}`} role="img" aria-label={fill.anomalies[0].title}><Icon name="alert" size={17} /></span>}
      <span className="value two"><b>{fmt.money(fill.totalCost)}</b>{fill.consumption !== null && <small>{fmt.per100(fill.consumption, unit)}</small>}</span>
    </>}>
      {fill.anomalies.map((a) => <Notice key={a.title} level={a.critical ? 'danger' : 'warning'} onClick={() => setDetail(a)}>{a.title}</Notice>)}
      <Line dense label={tr('Sayaç')} value={fmt.km(fill.odometerKm)} />
      <Line dense label={tr('Birim fiyat')} value={fmt.unitPrice(fill.pricePerLiter, unit)} />
      {!fill.isBaseline && fill.costPerKm !== null && <Line dense label={tr('Km maliyeti')} value={fmt.costPerKm(fill.costPerKm)} />}
      {fill.costDelta !== null && <Line dense label={tr('Önceki dolumla fark')} value={(fill.costDelta > 0 ? '+' : '') + fmt.money(fill.costDelta)} />}
      {dc !== null && Math.abs(dc) >= 0.01 && <Line dense label={tr('Tüketim farkı')} value={(dc > 0 ? '+' : '') + fmt.per100(dc, unit)} tone={dc <= 0 ? 'positive' : 'danger'} />}
      {fill.fuelSubTypeLabel && <Line dense label={tr('Yakıt')} value={fill.fuelSubTypeLabel} />}
      {!fill.isFullTank && <Line dense label={tr('Dolum')} value={fill.isReserveLightOn ? tr('Kısmi, ışık yanıkken') : tr('Kısmi')} />}
      {fill.drivingCondition !== 'mixed' && <Line dense label={tr('Yol')} value={catalog.drivingConditions.find((c) => c.code === fill.drivingCondition)?.label} />}
      {fill.driverName && <Line dense label={tr('Sürücü')} value={fill.driverName} />}
      {fill.isUttsVerified && <Line dense label="UTTS" value={tr('Var')} />}
      {(when.getHours() !== 0 || when.getMinutes() !== 0) && <Line dense label={tr('Saat')} value={fmt.dateTime(fill.recordedAt).split(' • ').at(-1)} />}
      {fill.notes?.trim() && <Line dense label={tr('Not')} value={fill.notes.trim()} />}
      {fill.hasPhoto && <ServerPhoto kind="fuel-entries" id={fill.id} alt={tr('Fiş veya sayaç fotoğrafı')} />}
      {(onEdit || onDelete) && <div className="actions">{onEdit && <button type="button" className="link" onClick={onEdit}>{tr('Düzenle')}</button>}{onDelete && <button type="button" className="link danger" onClick={onDelete}>{tr('Sil')}</button>}</div>}
      {detail && <Confirm title={detail.title} text={detail.detail} confirm={tr('Tamam')} danger={false} onConfirm={() => {}} onClose={() => setDetail(null)} />}
    </Expand>
  );
}

/** Sayaç her araçta ilk açılışta sıfırdan, sonra en son gösterdiği yerden döner. */
const shownKm = new Map<string, number>();

/** Türünün simgesi, kalan süre ve aralığın dolan kısmı. */
export function ReminderHead({ reminder: r }: { reminder: Reminder }) {
  const [main, ...rest] = r.status.split(' • ');
  const tone = r.isCompleted ? '' : r.overdue ? 'danger' : r.dueSoon ? 'warning' : '';
  return (
    <>
      <IconTile name={CATEGORY_ICONS[r.type] ?? 'bell'} tone={tone} />
      <span className="grow">
        <span className="split top-line"><b>{r.displayTitle}</b>{r.isCompleted ? <span className="positive"><Icon name="check" /></span> : <b className={`status ${tone}`}>{main}</b>}</span>
        {!r.isCompleted && (r.progress !== null || rest.length > 0) && <span className="split">{r.progress !== null ? <Meter value={r.progress} tone={tone || 'calm'} /> : <span />}{rest.length > 0 && <small>{rest.join(', ')}</small>}</span>}
      </span>
    </>
  );
}

export function Overview({ go, openFuel, openExpense }: { go: (to: string) => void; openFuel: OpenFuel; openExpense: () => void }) {
  const { vehicle, view, unit, fleetMode } = useStore();
  const id = vehicle!.id, km = view!.currentKm;
  useEffect(() => { shownKm.set(id, km); }, [id, km]);
  if (fleetMode) return <Fleet openFuel={openFuel} />;
  const { summary: s, analyzed, reminders, months, pace, rangeKm, budget } = view!;
  const latest = analyzed.at(-1);
  const recent = analyzed.slice(-6).reverse();
  const flagged = analyzed.filter((a) => a.anomalies.length).length;
  const active = reminders.filter((r) => !r.isCompleted);
  const figure = (label: string, value: number, format: (v: number) => string, note?: string | null) => <div key={label}><dt>{label}</dt><dd><Count value={value} format={format} duration={900} /></dd>{note && <dd className="note">{note}</dd>}</div>;
  const figures = [
    s.consumption !== null && figure(tr('Ortalama tüketim'), s.consumption, (v) => fmt.per100(v, unit), s.estimated ? tr('Yaklaşık, tam dolum yok') : rangeKm === null ? null : tr('Dolu depoyla {0}', [fmt.km(rangeKm)])),
    s.ownershipPerKm !== null && figure(tr('Km maliyeti'), s.ownershipPerKm, fmt.costPerKm, tr('Yakıt ve giderler')),
    pace && figure(tr('Bu ay'), pace.current, fmt.money, tr('Geçen ay bugüne dek {0}', [fmt.money(pace.previous)])),
  ].filter(Boolean);
  return (
    <>
      <div className="hero cockpit">
        <Dial />
        <div className="cockpit-km">
          <RollingOdometer key={id} km={km} start={shownKm.get(id) ?? 0} />
          {latest && <p>{[fmt.shortDate(latest.recordedAt), !latest.isBaseline && latest.distanceDeltaKm !== null ? tr('önceki dolumdan beri {0}', [fmt.km(latest.distanceDeltaKm)]) : null].filter(Boolean).join(', ')}</p>}
          <div className="cockpit-do">
            <button type="button" className="primary" onClick={() => openFuel(vehicle)}><Icon name="fuel" />{tr('Yakıt ekle')}</button>
            <button type="button" className="on-petrol" onClick={openExpense}><Icon name="plus" />{tr('Gider ekle')}</button>
          </div>
        </div>
        {figures.length > 0 && <dl>{figures}</dl>}
      </div>
      {flagged > 0 && <Notice onClick={() => go('gecmis')}>{tr('{0} kayıtta uyarı var', [flagged])}</Notice>}
      <Board
        left={<>
          {budget && (
            <Section order={2} title={tr('Aylık bütçe')}>
              <div className="budget"><span className="split"><b className={budget.level === 'over' ? 'danger' : ''}>{budget.headline}</b><small>{tr('{0} üzerinden', [fmt.money(budget.amount)])}</small></span><Meter value={Math.min(1, budget.ratio)} tone={{ calm: 'calm', near: 'warning', over: 'danger' }[budget.level]} /></div>
            </Section>
          )}
          {(s.entries > 0 || s.expenseCost > 0) && <Section order={2} title={tr('Aylık gider')} action={[tr('Rapor'), () => go('rapor')]}><MonthChart months={months} /></Section>}
          {recent.length > 0
            ? <Section order={3} title={tr('Son dolumlar')} action={analyzed.length > recent.length ? [tr('Tümü'), () => go('gecmis')] : null}>{recent.map((f) => <FillRow key={f.id} fill={f} unit={unit} onEdit={() => openFuel(vehicle, f)} />)}</Section>
            : <Section order={3} title={tr('Son dolumlar')}><Line icon="fuel" label={tr('İlk dolumu ekleyin')} note={tr('Tüketim ikinci dolu depodan sonra hesaplanır.')} onClick={() => openFuel(vehicle)} /></Section>}
        </>}
        right={<>
          <Section order={1} title={tr('Yaklaşan işler')} action={active.length ? [tr('Tümü'), () => go('bakim')] : null}>
            {active.slice(0, 3).map((r) => <button type="button" className="line" key={r.id} onClick={() => go('bakim')}><ReminderHead reminder={r} /></button>)}
            {!active.length && <Line icon="bell" label={tr('Hatırlatıcı ekle')} note={tr('Bakım, muayene, sigorta')} onClick={() => go('bakim')} />}
          </Section>
          {(s.entries > 0 || s.expenseCost > 0) && (
            <Section order={4} title={tr('Toplamlar')}>
              {s.distanceKm > 0 && <Line icon="road" label={tr('Yol')} value={fmt.km(s.distanceKm)} />}
              {s.entries > 0 && <Line icon="fuel" label={tr('Yakıt')} note={fmt.volume(s.liters, unit)} value={fmt.money(s.fuelCost)} />}
              {s.expenseCost > 0 && <Line icon="wrench" label={tr('Bakım ve gider')} value={fmt.money(s.expenseCost)} />}
            </Section>
          )}
        </>}
      />
    </>
  );
}

function Fleet({ openFuel }: { openFuel: OpenFuel }) {
  const { fleet, vehicles, select, data, catalog } = useStore();
  const [query, setQuery] = useState('');
  const sum = (f: (r: (typeof fleet)[number]) => number) => fleet.reduce((a, r) => a + f(r), 0);
  const late = fleet.filter((r) => r.overdue).length;
  const q = searchKey(query);
  const rows = fleet.map((r) => {
    const v = vehicles.find((x) => x.id === r.vehicleId)!;
    return { ...r, v, driver: (data!.entries.findLast((e) => e.vehicle_id === v.id && e.driver_name)?.driver_name as string | undefined) ?? '' };
  }).filter((r) => !q || [r.v.plate, r.v.name, r.driver].some((x) => searchKey(x).includes(q)));
  const total = (r: (typeof fleet)[number]) => r.fuelCost + r.expenseCost;
  const most = Math.max(...fleet.map(total), 1);
  return (
    <>
      <div className="hero cockpit fleet-hero">
        <Dial />
        <div className="cockpit-km"><strong className="big"><Count value={sum(total)} format={fmt.money} duration={900} /></strong><p>{tr('{0} yol, {1} dolum', [fmt.km(sum((r) => r.distanceKm)), data!.entries.length])}</p></div>
        <dl>
          <div><dt>{tr('Yakıt')}</dt><dd>{fmt.money(sum((r) => r.fuelCost))}</dd></div>
          <div><dt>{tr('Bakım ve gider')}</dt><dd>{fmt.money(sum((r) => r.expenseCost))}</dd></div>
        </dl>
      </div>
      {late > 0 && <Notice level="danger">{tr('{0} araçta gecikmiş bakım var', [late])}</Notice>}
      {fleet.length >= 6 && <Search value={query} onChange={setQuery} label={tr('Plaka, araç veya sürücü')} />}
      {rows.length > 0 && <Section title={tr('Araçlar')}>
        {rows.map((r) => (
          <div className="fleet-row" key={r.v.id}>
            <button type="button" className="line" onClick={() => select(r.v.id)}>
              <span className="grow"><span className="split"><span className="row"><Plate>{r.v.plate}</Plate><span className="cut">{r.v.name}</span></span><b className="status">{fmt.money(total(r))}</b></span>
                <Meter value={total(r) / most} />
                <small>{[fmt.km(r.km), r.consumption !== null ? fmt.per100(r.consumption, catalog.fuelTypes.find((f) => f.code === r.v.fuel_type)?.unit) : null, r.driver].filter(Boolean).join(', ')}{r.overdue > 0 && <b className="danger"> {tr('Bakım gecikti')}</b>}</small></span>
            </button>
            <button type="button" className="icon-button" aria-label={`${tr('Yakıt ekle')}, ${r.v.plate}`} title={tr('Yakıt ekle')} onClick={() => openFuel(r.v)}><Icon name="fuel" /></button>
          </div>
        ))}
      </Section>}
      {!rows.length && <Empty icon="search" title={tr('Eşleşen kayıt yok')} />}
    </>
  );
}

export function History({ openFuel }: { openFuel: OpenFuel }) {
  const { vehicle, view, unit, drivers, refresh, toast } = useStore();
  const [query, setQuery] = useState('');
  const [driver, setDriver] = useState('');
  const [deleting, setDeleting] = useState<Fill | null>(null);
  const [limit, setLimit] = useState(100);
  const months = useMemo(() => {
    const q = searchKey(query);
    const list = view!.analyzed.filter((f) => (!driver || f.driverId === driver)
      && (!q || [f.stationName, f.notes, f.driverName].some((s) => s && searchKey(s).includes(q)) || String(f.odometerKm).includes(q.replaceAll(/[.,]/g, '') || '-'))).reverse();
    return Map.groupBy(list, (f) => fmt.month(f.recordedAt));
  }, [view, query, driver]);
  if (!view!.analyzed.length) return <Empty icon="fuel" title={tr('Kayıt yok')} action={[tr('Yakıt ekle'), () => openFuel(vehicle)]} />;
  let shown = 0;
  const found = [...months.values()].flat();
  const liters = found.reduce((a, f) => a + f.liters, 0), cost = found.reduce((a, f) => a + f.totalCost, 0);
  return (
    <>
      <div className="toolbar"><Search value={query} onChange={setQuery} label={tr('Ara')} /><button type="button" className="primary" onClick={() => openFuel(vehicle)}>{tr('Yakıt ekle')}</button></div>
      {drivers.length > 0 && <div className="inset"><Tabs kind="chips" value={driver} onChange={setDriver} options={[['', tr('Tüm sürücüler')], ...drivers.map((d) => [d.id, d.full_name] as const)]} /></div>}
      {months.size ? (
        <dl className="figures">
          <div><dt>{tr('Dolum')}</dt><dd>{fmt.integer(found.length)}</dd></div>
          <div><dt>{tr('Miktar')}</dt><dd>{fmt.volume(liters, unit)}</dd></div>
          <div><dt>{tr('Ort. fiyat')}</dt><dd>{fmt.unitPrice(cost / liters, unit)}</dd></div>
          <div><dt>{tr('Tutar')}</dt><dd>{fmt.money(cost)}</dd></div>
        </dl>
      ) : <Empty icon="search" title={tr('Eşleşen kayıt yok')} />}
      {[...months].map(([month, fills]) => {
        if (shown >= limit) return null;
        shown += fills.length;
        return <Section key={month} title={month} trailing={fmt.money(fills.reduce((a, f) => a + f.totalCost, 0))}>{fills.map((f) => <FillRow key={f.id} fill={f} unit={unit} onEdit={() => openFuel(vehicle, f)} onDelete={() => setDeleting(f)} />)}</Section>;
      })}
      {shown >= limit && found.length > shown && <button type="button" className="link more" onClick={() => setLimit(limit + 200)}>{tr('Daha eski kayıtlar')}</button>}
      {deleting && <Confirm title={tr('Kaydı sil')} text={tr('{0}, {1}. Geri alınamaz.', [fmt.shortDate(deleting.recordedAt), fmt.money(deleting.totalCost)])} confirm={tr('Sil')} onClose={() => setDeleting(null)}
        onConfirm={async () => { await api('DELETE', `/fuel-entries/${deleting.id}`); await refresh(); toast(tr('Kayıt silindi.')); }} />}
    </>
  );
}
