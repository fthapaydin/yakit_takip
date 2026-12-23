import { useMemo, useState } from 'react';
import { api } from './api';
import { fmt, searchKey, tr, type Fill, type Vehicle } from './core';
import { useStore } from './store';
import { Confirm, DateStub, Empty, Expand, Icon, Line, Notice, Odometer, Plate, Section, ServerPhoto, Tabs } from './ui';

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

export function Overview({ go, openFuel }: { go: (to: string) => void; openFuel: OpenFuel }) {
  const { vehicle, view, unit, fleetMode } = useStore();
  if (fleetMode) return <Fleet openFuel={openFuel} />;
  const { summary: s, analyzed, currentKm, reminders } = view!;
  const latest = analyzed.at(-1);
  const recent = analyzed.slice(-6).reverse();
  const flagged = analyzed.filter((a) => a.anomalies.length).length;
  const next = reminders.find((r) => !r.isCompleted);
  const status = next?.status.replaceAll(' • ', ', ');
  return (
    <>
      <div className="hero">
        <Odometer km={currentKm} />
        {latest && <p>{[fmt.shortDate(latest.recordedAt), !latest.isBaseline && latest.distanceDeltaKm !== null ? tr('önceki dolumdan beri {0}', [fmt.km(latest.distanceDeltaKm)]) : null].filter(Boolean).join(', ')}</p>}
        <button type="button" className="primary" onClick={() => openFuel(vehicle)}>{tr('Yakıt ekle')}</button>
      </div>
      {flagged > 0 && <Notice onClick={() => go('gecmis')}>{tr('{0} kayıtta uyarı var', [flagged])}</Notice>}
      {next && (next.overdue || next.dueSoon
        ? <Notice level={next.overdue ? 'danger' : 'warning'} onClick={() => go('bakim')}>{next.displayTitle}: {status}</Notice>
        : <div className="ledger alone"><Line label={next.displayTitle} note={status} onClick={() => go('bakim')} /></div>)}
      <div className="columns">
        {(s.entries > 0 || s.expenseCost > 0) && (
          <Section title={tr('Toplamlar')}>
            {s.consumption !== null && <Line label={tr('Ortalama tüketim')} value={fmt.per100(s.consumption, unit)} />}
            {s.ownershipPerKm !== null && <Line label={tr('Km maliyeti')} value={fmt.costPerKm(s.ownershipPerKm)} />}
            {s.distanceKm > 0 && <Line label={tr('Yol')} value={fmt.km(s.distanceKm)} />}
            {s.entries > 0 && <Line label={tr('Yakıt')} note={fmt.volume(s.liters, unit)} value={fmt.money(s.fuelCost)} />}
            {s.expenseCost > 0 && <Line label={tr('Bakım ve gider')} value={fmt.money(s.expenseCost)} />}
          </Section>
        )}
        {recent.length > 0 && (
          <Section title={tr('Son dolumlar')} action={analyzed.length > recent.length ? [tr('Tümü'), () => go('gecmis')] : null}>
            {recent.map((f) => <FillRow key={f.id} fill={f} unit={unit} onEdit={() => openFuel(vehicle, f)} />)}
          </Section>
        )}
      </div>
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
  return (
    <>
      <div className="hero"><strong className="big">{fmt.money(sum((r) => r.fuelCost + r.expenseCost))}</strong><p>{tr('{0} yol, {1} dolum', [fmt.km(sum((r) => r.distanceKm)), data!.entries.length])}</p></div>
      {late > 0 && <Notice level="danger">{tr('{0} araçta gecikmiş bakım var', [late])}</Notice>}
      {fleet.length >= 6 && <Search value={query} onChange={setQuery} label={tr('Plaka, araç veya sürücü')} />}
      <Section title={tr('Araçlar')}>
        {rows.map((r) => (
          <div className="fleet-row" key={r.v.id}>
            <button type="button" className="line" onClick={() => select(r.v.id)}>
              <span className="grow"><span className="row"><Plate>{r.v.plate}</Plate><span className="cut">{r.v.name}</span></span>
                <small>{[fmt.km(r.km), r.consumption !== null ? fmt.per100(r.consumption, catalog.fuelTypes.find((f) => f.code === r.v.fuel_type)?.unit) : null, r.driver].filter(Boolean).join(', ')}</small>
                {r.overdue > 0 && <small className="danger">{tr('Bakım gecikti')}</small>}</span>
              <span className="value">{fmt.money(r.fuelCost + r.expenseCost)}</span>
            </button>
            <button type="button" className="link" onClick={() => openFuel(r.v)}>{tr('Yakıt ekle')}</button>
          </div>
        ))}
      </Section>
      {!rows.length && <Empty title={tr('Eşleşen kayıt yok')} />}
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
  if (!view!.analyzed.length) return <Empty title={tr('Kayıt yok')} action={[tr('Yakıt ekle'), () => openFuel(vehicle)]} />;
  let shown = 0;
  return (
    <>
      <div className="toolbar"><Search value={query} onChange={setQuery} label={tr('Ara')} /><button type="button" className="primary" onClick={() => openFuel(vehicle)}>{tr('Yakıt ekle')}</button></div>
      {drivers.length > 0 && <div className="inset"><Tabs kind="chips" value={driver} onChange={setDriver} options={[['', tr('Tüm sürücüler')], ...drivers.map((d) => [d.id, d.full_name] as const)]} /></div>}
      {!months.size && <Empty title={tr('Eşleşen kayıt yok')} />}
      {[...months].map(([month, fills]) => {
        if (shown >= limit) return null;
        shown += fills.length;
        return <Section key={month} title={month} trailing={fmt.money(fills.reduce((a, f) => a + f.totalCost, 0))}>{fills.map((f) => <FillRow key={f.id} fill={f} unit={unit} onEdit={() => openFuel(vehicle, f)} onDelete={() => setDeleting(f)} />)}</Section>;
      })}
      {shown >= limit && [...months.values()].flat().length > shown && <button type="button" className="link more" onClick={() => setLimit(limit + 200)}>{tr('Daha eski kayıtlar')}</button>}
      {deleting && <Confirm title={tr('Kaydı sil')} text={tr('{0}, {1}. Geri alınamaz.', [fmt.shortDate(deleting.recordedAt), fmt.money(deleting.totalCost)])} confirm={tr('Sil')} onClose={() => setDeleting(null)}
        onConfirm={async () => { await api('DELETE', `/fuel-entries/${deleting.id}`); await refresh(); toast(tr('Kayıt silindi.')); }} />}
    </>
  );
}
