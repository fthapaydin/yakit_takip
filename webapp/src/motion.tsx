import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { fmt } from './core';

/** Karşılama sayfasının hareketleri. Hareket azaltma açıksa son değer doğrudan görünür. */
const still = () => matchMedia('(prefers-reduced-motion: reduce)').matches;

/** Sayı önceki değerinden yenisine sayarak gider; ekran okuyucu yalnızca sonucu duyar. */
export function Count({ value, format, duration = 1600 }: { value: number; format: (v: number) => string; duration?: number }) {
  const [shown, setShown] = useState(() => (still() ? value : 0));
  const from = useRef(shown);
  useEffect(() => {
    if (still()) { from.current = value; setShown(value); return; }
    const start = from.current, began = performance.now();
    let frame = 0;
    const tick = (now: number) => {
      const t = Math.min(1, Math.max(0, now - began) / duration);
      from.current = t === 1 ? value : start + (value - start) * (1 - (1 - t) ** 3);
      setShown(from.current);
      if (t < 1) frame = requestAnimationFrame(tick);
    };
    frame = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(frame);
  }, [value, duration]);
  return <><span aria-hidden="true">{format(shown)}</span><span className="sr">{format(value)}</span></>;
}

const DRUMS = 6;
/** Tamburun geçeceği rakamlar: eskisinden başlar, yenisinde biter; hızlı basamaklar birkaç tur atar. */
export function drumPath(from: number, to: number, place: number): number[] {
  const unit = 10 ** place;
  const start = Math.floor(from / unit), end = Math.floor(to / unit);
  const steps = Math.max(0, end - start);
  const turns = Math.min(Math.floor(steps / 10), DRUMS - place);
  const count = (steps % 10) + turns * 10;
  return Array.from({ length: count + 1 }, (_, i) => (end - count + i) % 10);
}

/** Kilometre sayacı: tamburlar gerçek sayaç gibi döner, sağdaki en çok döner. */
export function RollingOdometer({ km }: { km: number }) {
  const root = useRef<HTMLDivElement>(null);
  const [trip, setTrip] = useState({ from: 0, to: km });
  if (trip.to !== km) setTrip({ from: Math.min(trip.to, km), to: km });
  useLayoutEffect(() => {
    if (still()) return;
    const long = trip.to - trip.from > 5000;
    const rolls = [...root.current!.querySelectorAll('.roll')].map((strip, i) => {
      const count = strip.childElementCount;
      return strip.animate([{ transform: `translateY(${(count - 1) / count * 100}%)` }, { transform: 'none' }],
        { duration: (long ? 1500 : 700) + i * (long ? 180 : 90), easing: 'cubic-bezier(.16, .8, .24, 1)', fill: 'backwards' });
    });
    return () => rolls.forEach((r) => r.cancel());
  }, [trip]);
  const shown = String(trip.to).length;
  return (
    <div className="rolling" ref={root} role="img" aria-label={fmt.km(km)}>
      {Array.from({ length: DRUMS }, (_, i) => DRUMS - 1 - i).map((place) => (
        <span className={place >= shown ? 'cell ghost' : 'cell'} key={place}>
          <span className="roll">{drumPath(trip.from, trip.to, place).map((d, i) => <i key={i}>{d}</i>)}</span>
        </span>
      ))}
      <small>km</small>
    </div>
  );
}

/** Öğe ekrana ilk girdiğinde bir kez doğru olur. */
export function useSeen<T extends Element>(): [React.RefObject<T | null>, boolean] {
  const ref = useRef<T>(null);
  const [seen, setSeen] = useState(still);
  useEffect(() => {
    if (seen) return;
    const watch = new IntersectionObserver(([e]) => { if (e.isIntersecting) setSeen(true); }, { threshold: .2 });
    watch.observe(ref.current!);
    return () => watch.disconnect();
  }, [seen]);
  return [ref, seen];
}
