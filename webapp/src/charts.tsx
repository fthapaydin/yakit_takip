import { useState } from 'react';
import { fmt, tr, type CostShare, type VehicleView } from './core';
import { CATEGORY_ICONS, IconTile, Meter } from './ui';

const Headline = ({ value, caption }: { value: string; caption: string }) => <div className="headline" aria-live="polite"><b>{value}</b><small>{caption}</small></div>;

/** Ok tuşlarıyla da gezilir; değerler ekran okuyucu için tabloda durur. */
const step = (index: number, count: number, pick: (i: number) => void) => (e: React.KeyboardEvent) => {
  const next = e.key === 'ArrowLeft' ? index - 1 : e.key === 'ArrowRight' ? index + 1 : null;
  if (next === null) return;
  e.preventDefault();
  pick(Math.min(count - 1, Math.max(0, next)));
};
const at = (e: React.PointerEvent, side: number, slots: number) => {
  const box = e.currentTarget.getBoundingClientRect();
  return ((e.clientX - box.left) / box.width * 600 - side) / (600 - 2 * side) * slots;
};
const DataTable = ({ rows }: { rows: [string, string][] }) => <table className="sr"><tbody>{rows.map(([a, b], i) => <tr key={i}><th scope="row">{a}</th><td>{b}</td></tr>)}</tbody></table>;

export function MonthChart({ months }: { months: VehicleView['months'] }) {
  const total = (m: (typeof months)[number]) => m.fuel + m.expense;
  const [picked, setPicked] = useState<number | null>(null);
  const last = months.findLastIndex((m) => total(m) > 0);
  const index = picked ?? (last < 0 ? months.length - 1 : last);
  const selected = months[index];
  const max = Math.max(...months.map(total), 1);
  const H = 170, slot = 600 / months.length, width = 52;
  const pick = (e: React.PointerEvent) => setPicked(Math.min(months.length - 1, Math.max(0, Math.floor(at(e, 0, months.length)))));
  return (
    <div className="chart">
      <Headline value={fmt.money(total(selected))} caption={fmt.month(selected.date)} />
      <svg viewBox="0 0 600 208" role="img" aria-label={tr('Aylık gider')} tabIndex={0} onPointerDown={pick} onPointerMove={(e) => { if (e.pointerType === 'mouse') pick(e); }} onKeyDown={step(index, months.length, setPicked)}>
        <line className="axis" x1="0" x2="600" y1={H} y2={H} />
        {months.map((m, i) => {
          const x = i * slot + (slot - width) / 2, fuel = m.fuel / max * H, expense = m.expense / max * H, gap = fuel > 0 && expense > 4 ? 2 : 0;
          const bar = (y: number, h: number, round: boolean) => { const r = round ? Math.min(7, h) : 0; return `M${x} ${y + h}V${y + r}q0 ${-r} ${r} ${-r}h${width - 2 * r}q${r} 0 ${r} ${r}V${y + h}Z`; };
          return (
            <g key={m.date} className={i === index ? 'on' : ''}>
              {fuel > 0 && <path className="fuel" d={bar(H - fuel, fuel, expense <= 0)} />}
              {expense > 0 && <path className="expense" d={bar(H - fuel - expense, Math.max(1, expense - gap), true)} />}
              <text x={i * slot + slot / 2} y={H + 29} textAnchor="middle">{fmt.shortMonth(m.date)}</text>
            </g>
          );
        })}
      </svg>
      {months.some((m) => m.expense > 0) && <div className="legend"><span className="fuel">{tr('Yakıt {0}', [fmt.money(selected.fuel)])}</span><span className="expense">{tr('Bakım ve gider {0}', [fmt.money(selected.expense)])}</span></div>}
      <DataTable rows={months.map((m) => [fmt.month(m.date), fmt.money(total(m))])} />
    </div>
  );
}

/** Zaman içinde tek değer: tüketim veya ödenen birim fiyat. */
export function LineChart({ name, points, format, average, tone = '' }: { name: string; points: { label: string; value: number }[]; format: (v: number) => string; average: number | null; tone?: string }) {
  const [picked, setPicked] = useState<number | null>(null);
  if (points.length < 2) return <p className="quiet">{tr('Grafik için üç dolum gerekir.')}</p>;
  const index = Math.min(picked ?? points.length - 1, points.length - 1);
  const values = points.map((p) => p.value);
  let lo = Math.min(...values, average ?? Infinity), hi = Math.max(...values, average ?? -Infinity);
  const pad = Math.max(0.3, (hi - lo) * 0.15);
  lo = Math.max(0, lo - pad); hi += pad;
  const side = 10, top = 10, H = 145;
  const x = (i: number) => side + i * (600 - 2 * side) / (points.length - 1);
  const y = (v: number) => top + H - (v - lo) / (hi - lo) * H;
  const pick = (e: React.PointerEvent) => setPicked(Math.min(points.length - 1, Math.max(0, Math.round(at(e, side, points.length - 1)))));
  const handlers = { tabIndex: 0, onPointerDown: pick, onPointerMove: (e: React.PointerEvent) => { if (e.pointerType === 'mouse') pick(e); }, onKeyDown: step(index, points.length, setPicked) };
  const line = points.map((p, i) => `${x(i).toFixed(1)} ${y(p.value).toFixed(1)}`).join('L');
  return (
    <div className={`chart ${tone}`}>
      <Headline value={format(points[index].value)} caption={points[index].label} />
      <svg viewBox="0 0 600 193" role="img" aria-label={name} {...handlers}>
        <path className="area" d={`M${line}V${top + H}H${x(0)}Z`} />
        <line className="axis" x1="0" x2="600" y1={top + H} y2={top + H} />
        {average !== null && <line className="average" x1="0" x2="600" y1={y(average)} y2={y(average)} />}
        <line className="cursor" x1={x(index)} x2={x(index)} y1={top} y2={top + H} />
        <path className="trend" pathLength="1" d={`M${line}`} />
        {points.map((p, i) => <circle key={i} className="dot" cx={x(i)} cy={y(p.value)} r="4" />)}
        <circle className="dot on" cx={x(index)} cy={y(points[index].value)} r="8" />
        <text x={side} y={top + H + 28}>{points[0].label}</text>
        <text x={600 - side} y={top + H + 28} textAnchor="end">{points.at(-1)!.label}</text>
      </svg>
      {average !== null && <div className="legend"><span className="dash">{tr('Ortalama {0}', [format(average)])}</span></div>}
      <DataTable rows={points.map((p) => [p.label, format(p.value)])} />
    </div>
  );
}

/** Giderin nereye gittiği; en büyük kalem en üstte. */
export function Shares({ rows, total }: { rows: CostShare[]; total: number }) {
  return (
    <>
      {rows.map((r) => (
        <div className="line share" key={r.category ?? 'fuel'}>
          <IconTile name={r.category ? CATEGORY_ICONS[r.category] : 'fuel'} />
          <span className="grow"><span className="split"><span>{r.label}</span><b>{fmt.money(r.amount)}</b></span>
            <span className="split"><Meter value={r.amount / total} tone={r.category ? 'expense' : ''} /><small>{tr('%{0}', [Math.round(r.amount / total * 100)])}</small></span></span>
        </div>
      ))}
    </>
  );
}
