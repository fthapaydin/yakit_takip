import { useState } from 'react';
import { core, fmt, tr, UserError } from './core';
import { download } from './photo';
import { useStore } from './store';
import { Icon, Line, Section, Tabs } from './ui';

export interface YearView { year: number; vehicleName: string; distanceKm: number; totalCost: number; lines: [string, string][] }

/** Yılın tek kartı. Paylaşılan görselde plaka, sürücü ve not yoktur (spec 23 §4). */
export function YearCard() {
  const { view, vehicle, rowsOf, toast } = useStore();
  const years = view!.years;
  const [picked, setPicked] = useState<number | null>(null);
  const [busy, setBusy] = useState(false);
  const year = picked !== null && years.includes(picked) ? picked : years[0];
  const y = year === undefined ? null : core<YearView | null>('year', { vehicle, ...rowsOf(vehicle!.id), year });
  if (!y) return null;
  const share = async () => {
    setBusy(true);
    try {
      const file = new File([await drawYear(y)], `kontak_${y.year}.png`, { type: 'image/png' });
      // Dokunmatik cihazda paylaşım penceresi, bilgisayarda dosya
      if (matchMedia('(pointer: coarse)').matches && navigator.canShare?.({ files: [file] })) await navigator.share({ files: [file] });
      else { download(file.name, file, file.type); toast(tr('Görsel indirildi.')); }
    } catch (e) {
      if (!(e instanceof DOMException && e.name === 'AbortError')) toast(e instanceof UserError ? e.message : tr('Görsel hazırlanamadı.'));
    } finally { setBusy(false); }
  };
  return (
    <Section order={1} title={tr('Yıl özeti')}>
      {years.length > 1 && <div className="year-pick"><Tabs kind="chips" value={String(y.year)} onChange={(v) => setPicked(Number(v))} options={years.slice(0, 5).map((n) => [String(n), String(n)] as [string, string])} /></div>}
      <div className="year-top">
        <div><b>{y.distanceKm > 0 ? fmt.km(y.distanceKm) : fmt.money(y.totalCost)}</b><small>{y.distanceKm > 0 ? tr('{0} yılında, {1}', [y.year, fmt.money(y.totalCost)]) : tr('{0} gideri', [y.year])}</small></div>
        <button type="button" className="outline" disabled={busy} onClick={() => void share()}><Icon name="download" />{tr('Görsel al')}</button>
      </div>
      {y.lines.map(([label, value]) => <Line dense key={label} label={label} value={value} />)}
    </Section>
  );
}

/** 1080×1350: hikâye ve gönderi için uygun oran. */
async function drawYear(y: YearView): Promise<Blob> {
  await Promise.all(['400', '600', '700'].map((w) => document.fonts.load(`${w} 40px Inter`)));
  const W = 1080, H = 1350, X = 84;
  const canvas = document.createElement('canvas');
  canvas.width = W; canvas.height = H;
  const c = canvas.getContext('2d');
  if (!c) throw new UserError(tr('Görsel hazırlanamadı.'));
  const css = getComputedStyle(document.documentElement);
  const color = (name: string) => css.getPropertyValue(name).trim();
  const write = (text: string, x: number, at: number, size: number, weight: number, fill: string, right = false, room = W - 2 * X) => {
    c.textAlign = right ? 'right' : 'left';
    c.fillStyle = fill;
    c.font = `${weight} ${size}px Inter`;
    // Uzun araç veya istasyon adı kenardan taşmaz
    while (size > 22 && c.measureText(text).width > room) c.font = `${weight} ${--size}px Inter`;
    let shown = text;
    while (shown.length > 1 && c.measureText(shown).width > room) shown = `${shown.slice(0, -2)}…`;
    c.fillText(shown, x, at);
    return c.measureText(shown).width;
  };
  c.fillStyle = color('--petrol');
  c.fillRect(0, 0, W, H);
  // Uygulamadaki kadran çizgileri
  c.strokeStyle = color('--on-petrol'); c.globalAlpha = 0.13; c.lineWidth = 4;
  c.beginPath();
  for (let i = 0; i <= 60; i++) {
    const a = Math.PI * (0.85 + i * 1.3 / 60), from = i % 5 ? 555 : 520;
    c.moveTo(W / 2 + from * Math.cos(a), 640 + from * Math.sin(a));
    c.lineTo(W / 2 + 592 * Math.cos(a), 640 + 592 * Math.sin(a));
  }
  c.stroke();
  c.globalAlpha = 1;
  const ink = color('--on-petrol'), sub = color('--on-petrol-sub');
  write(String(y.year), X, 190, 104, 700, color('--signal'));
  write(y.vehicleName, X, 256, 40, 400, sub);
  write(y.distanceKm > 0 ? fmt.km(y.distanceKm) : fmt.money(y.totalCost), X, 490, 132, 700, ink);
  write(y.distanceKm > 0 ? tr('{0} harcandı', [fmt.money(y.totalCost)]) : tr('harcandı'), X, 560, 44, 400, sub);
  const top = 670, step = Math.min(82, 560 / y.lines.length);
  y.lines.forEach(([label, value], i) => {
    const at = top + i * step;
    c.fillStyle = sub; c.globalAlpha = 0.28; c.fillRect(X, at - step * 0.62, W - 2 * X, 2); c.globalAlpha = 1;
    const used = write(label, X, at, 34, 400, sub, false, 430);
    write(value, W - X, at, 36, 600, ink, true, W - 2 * X - used - 32);
  });
  write('Kontak', X, H - 62, 34, 700, ink);
  return new Promise((done, fail) => canvas.toBlob((b) => (b ? done(b) : fail(new UserError(tr('Görsel hazırlanamadı.')))), 'image/png'));
}
