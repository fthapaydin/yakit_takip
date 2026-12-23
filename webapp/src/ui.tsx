import { useEffect, useId, useLayoutEffect, useRef, useState, type ChangeEvent, type FormEvent, type ReactNode } from 'react';
import { fmt, limit, plateText, tr, UserError, type Option } from './core';
import { loadPhoto } from './api';

const ICONS: Record<string, string> = {
  gauge: 'M12 4a9 9 0 0 0-7.8 13.5h15.6A9 9 0 0 0 12 4Zm0 10.5 4-5',
  receipt: 'M6 3h12v18l-3-2-3 2-3-2-3 2ZM9 8h6M9 12h6',
  wrench: 'M14.5 6.5a4 4 0 0 0 5 5L11 20a2.5 2.5 0 0 1-4-4l8.5-8.5a4 4 0 0 1 3-4l-3 3Z',
  chart: 'M5 20V10M12 20V4M19 20v-7',
  garage: 'M3 21V9l9-5 9 5v12M7 21v-9h10v9M7 16h10',
  refresh: 'M20 11a8 8 0 1 0-2 6M20 5v6h-6', swap: 'm8 9 4-4 4 4M8 15l4 4 4-4',
  right: 'm9 5 7 7-7 7', back: 'M20 12H4m7-7-7 7 7 7', check: 'm5 12 5 5 9-10', close: 'm6 6 12 12M18 6 6 18',
  alert: 'M12 7v6m0 3.5v.5M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18Z', search: 'M10.5 4a6.5 6.5 0 1 0 0 13 6.5 6.5 0 0 0 0-13Zm5 11.5L21 21',
  camera: 'M4 8h4l2-3h4l2 3h4v11H4Zm8 2a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7Z', clock: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18Zm0 4v5l3.5 2',
  pin: 'M12 21s-7-6-7-11.5a7 7 0 0 1 14 0C19 15 12 21 12 21Zm0-14a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5Z', block: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18ZM6 6l12 12',
  trash: 'M5 7h14M10 7V4h4v3M7 7l1 13h8l1-13', plus: 'M12 5v14M5 12h14',
  lock: 'M6 11h12v9H6Zm3 0V8a3 3 0 0 1 6 0v3', unlock: 'M6 11h12v9H6Zm3 0V8a3 3 0 0 1 5.8-1',
  eye: 'M2 12s4-6.5 10-6.5S22 12 22 12s-4 6.5-10 6.5S2 12 2 12Zm10-3a3 3 0 1 0 0 6 3 3 0 0 0 0-6Z',
};
export const Icon = ({ name, size = 20 }: { name: string; size?: number }) => (
  <svg className="icon" width={size} height={size} viewBox="0 0 24 24" aria-hidden="true"><path d={ICONS[name]} /></svg>
);

export const BrandMark = ({ size = 36 }: { size?: number }) => <img src="/icons/Icon-192.png" width={size} height={size} alt="" className="brand-mark" />;
export const Plate = ({ children, large }: { children: string; large?: boolean }) => (
  <span className={large ? 'plate large' : 'plate'}><i>TR</i><b>{plateText(children)}</b></span>
);
export function Odometer({ km }: { km: number }) {
  const text = fmt.integer(km);
  const digits = String(km).length;
  return (
    <div className="odometer" role="img" aria-label={fmt.km(km)}>
      {digits < 6 && <span className="drum ghost">0</span>}
      {[...text].map((c, i) => (/\d/.test(c) ? <span className="drum" key={i}>{c}</span> : <span className="dot" key={i}>{c}</span>))}
      <small>km</small>
    </div>
  );
}

export const Section = ({ title, action, trailing, children }: { title?: string; action?: [string, () => void] | null; trailing?: string; children: ReactNode }) => (
  <section className="section">
    {title && (
      <header>
        <h2>{title}</h2>
        {trailing && <b>{trailing}</b>}
        {action && <button type="button" className="link" onClick={action[1]}>{action[0]}</button>}
      </header>
    )}
    <div className="ledger">{children}</div>
  </section>
);
export function Line({ label, note, value, tone, dense, onClick }: { label: ReactNode; note?: string | null; value?: string | null; tone?: string; dense?: boolean; onClick?: () => void }) {
  const inner = (
    <>
      <span className="grow">{label}{note && <small>{note}</small>}</span>
      {value && <span className={`value ${tone ?? ''}`}>{value}</span>}
      {onClick && <Icon name="right" size={18} />}
    </>
  );
  const cls = dense ? 'line dense' : 'line';
  return onClick ? <button type="button" className={cls} onClick={onClick}>{inner}</button> : <div className={cls}>{inner}</div>;
}
export function Expand({ header, children }: { header: ReactNode; children: ReactNode }) {
  const [open, setOpen] = useState(false);
  return (
    <div className={open ? 'expand open' : 'expand'}>
      <button type="button" className="line" aria-expanded={open} onClick={() => setOpen(!open)}>{header}</button>
      {open && <div className="details">{children}</div>}
    </div>
  );
}
export const DateStub = ({ iso }: { iso: string }) => (
  <span className="date-stub"><b>{new Date(iso).getDate()}</b><small>{fmt.shortMonth(iso)}</small></span>
);
export const Notice = ({ children, level = 'warning', onClick }: { children: ReactNode; level?: 'warning' | 'danger' | 'neutral'; onClick?: () => void }) =>
  onClick
    ? <button type="button" className={`notice ${level}`} onClick={onClick}><span className="grow">{children}</span><Icon name="right" size={18} /></button>
    : <div className={`notice ${level}`} role={level === 'danger' ? 'alert' : undefined}>{children}</div>;
export const Empty = ({ title, text, action }: { title: string; text?: string | null; action?: [string, () => void] }) => (
  <div className="empty"><h2>{title}</h2>{text && <p>{text}</p>}{action && <button type="button" className="primary" onClick={action[1]}>{action[0]}</button>}</div>
);

export function Tabs<T extends string>({ value, onChange, options, kind = 'track' }: { value: T; onChange: (v: T) => void; options: readonly (readonly [T, string])[]; kind?: 'track' | 'page' | 'chips' }) {
  return (
    <div className={`tabs ${kind}`} role="group">
      {options.map(([code, label]) => (
        <button type="button" key={code} aria-pressed={code === value} onClick={() => onChange(code)}>{label}</button>
      ))}
    </div>
  );
}
export const pairs = (options: Option[]) => options.map((o) => [o.code, o.label] as const);

interface FieldProps {
  label: string; value: string; onChange: (v: string) => void; error?: string | null; suffix?: ReactNode; type?: string;
  autoComplete?: string; maxLength?: number; placeholder?: string; rows?: number; inputMode?: 'numeric' | 'decimal' | 'tel' | 'email'; autoFocus?: boolean; max?: string; min?: string;
}
export function Field({ label, value, onChange, error, suffix, rows, ...rest }: FieldProps) {
  const id = useId();
  const shared = { id, value, placeholder: ' ', 'aria-invalid': !!error, 'aria-describedby': error ? `${id}-e` : undefined, onChange: (e: ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) => onChange(e.target.value), ...rest };
  return (
    <div className={error ? 'field bad' : 'field'}>
      <div className="box">
        {rows ? <textarea rows={rows} {...shared} /> : <input {...shared} />}
        <label htmlFor={id}>{label}</label>
        {suffix && <span className="suffix">{suffix}</span>}
      </div>
      {error && <p id={`${id}-e`}>{error}</p>}
    </div>
  );
}
export function PasswordField(props: Omit<FieldProps, 'suffix' | 'type'>) {
  const [shown, setShown] = useState(false);
  return <Field {...props} maxLength={limit('password')} type={shown ? 'text' : 'password'} suffix={<button type="button" aria-label={shown ? tr('Şifreyi gizle') : tr('Şifreyi göster')} aria-pressed={shown} onClick={() => setShown(!shown)}><Icon name="eye" /></button>} />;
}
/** Yazarken binlik ayraç ekler; imleç aynı rakamın yanında kalır. */
export function NumberField({ digits = 7, decimals = 0, value, onChange, ...rest }: FieldProps & { digits?: number; decimals?: number }) {
  const box = useRef<HTMLDivElement>(null);
  const caret = useRef<number | null>(null);
  const comma = fmt.decimal(1.5).charAt(1);
  const other = comma === ',' ? '.' : ',';
  useLayoutEffect(() => {
    if (caret.current === null) return;
    const input = box.current!.querySelector('input')!;
    let left = caret.current;
    let i = 0;
    while (i < value.length && left > 0) if (value[i++] !== other) left--;
    if (document.activeElement === input) input.setSelectionRange(i, i);
    caret.current = null;
  }, [value, other]);
  const edit = (raw: string) => {
    const at = box.current!.querySelector('input')!.selectionStart ?? raw.length;
    let text = raw;
    // Bazı klavyelerde yalnızca diğer ayraç vardır
    if (decimals && !value.includes(comma) && !raw.includes(comma) && raw.length === value.length + 1 && raw[at - 1] === other) text = raw.slice(0, at - 1) + comma + raw.slice(at);
    const keep = (s: string) => { let out = ''; for (const c of s) if (/\d/.test(c) || (decimals && c === comma && !out.includes(comma))) out += c; return out; };
    const clean = keep(text);
    if (!clean) { caret.current = 0; return onChange(''); }
    const [whole, fraction] = clean.split(comma);
    const int = whole.replace(/^0+(?=\d)/, '').slice(0, digits) || '0';
    caret.current = Math.max(0, keep(text.slice(0, at)).length - (whole.length - whole.replace(/^0+(?=\d)/, '').length));
    onChange(fmt.integer(Number(int)) + (fraction === undefined ? '' : comma + fraction.slice(0, decimals)));
  };
  return <div ref={box}><Field {...rest} value={value} onChange={edit} inputMode={decimals ? 'decimal' : 'numeric'} autoComplete="off" /></div>;
}
export function Select({ label, value, onChange, options }: { label: string; value: string; onChange: (v: string) => void; options: readonly (readonly [string, string])[] }) {
  const id = useId();
  return <div className="field"><div className="box"><select id={id} value={value} onChange={(e) => onChange(e.target.value)}>{options.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select><label htmlFor={id} className="up">{label}</label></div></div>;
}
export const Switch = ({ label, value, onChange }: { label: string; value: boolean; onChange: (v: boolean) => void }) => (
  <label className="switch"><span>{label}</span><input type="checkbox" role="switch" checked={value} onChange={(e) => onChange(e.target.checked)} /></label>
);

export function Dialog({ title, onClose, children, wide, aside }: { title: string; onClose: () => void; children: ReactNode; wide?: boolean; aside?: ReactNode }) {
  const ref = useRef<HTMLDialogElement>(null);
  const id = useId();
  useEffect(() => { ref.current!.showModal(); }, []);
  return (
    <dialog ref={ref} className={wide ? 'wide' : ''} aria-labelledby={id} onCancel={(e) => { if (e.target === ref.current) { e.preventDefault(); onClose(); } }}>
      <header><button type="button" className="icon-button" aria-label={tr('Geri')} onClick={onClose}><Icon name="back" /></button><h1 id={id}>{title}</h1>{aside}</header>
      {children}
    </dialog>
  );
}
/** Gövde kayar, kaydet düğmesi altta sabit durur. İki kez gönderilmez. */
export function Form({ onSubmit, submit, children, danger, disabled }: { onSubmit: () => Promise<void> | void; submit: string; children: ReactNode; danger?: boolean; disabled?: boolean }) {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const sending = useRef(false);
  const alive = useRef(true);
  useEffect(() => { alive.current = true; return () => { alive.current = false; }; }, []);
  const send = async (e: FormEvent) => {
    e.preventDefault();
    if (sending.current) return;
    sending.current = true;
    setBusy(true); setError(null);
    try { await onSubmit(); } catch (err) {
      if (alive.current) setError(err instanceof UserError ? err.message : tr('Kaydedilemedi, tekrar deneyin.'));
    } finally { sending.current = false; if (alive.current) setBusy(false); }
  };
  return (
    <form noValidate onSubmit={send}>
      <div className="form-body">{children}</div>
      <footer>{error && <Notice level="danger">{error}</Notice>}<button type="submit" className={danger ? 'danger-fill' : 'primary'} disabled={busy || disabled} aria-busy={busy}>{busy ? tr('Bekleyin') : submit}</button></footer>
    </form>
  );
}
export function Confirm({ title, text, confirm, onConfirm, onClose, danger = true }: { title: string; text: ReactNode; confirm: string; onConfirm: () => Promise<void> | void; onClose: () => void; danger?: boolean }) {
  return <Dialog title={title} onClose={onClose}><Form submit={confirm} danger={danger} onSubmit={async () => { await onConfirm(); onClose(); }}><div className="prose">{text}</div></Form></Dialog>;
}
export function ServerPhoto({ kind, id, alt }: { kind: 'fuel-entries' | 'expenses'; id: string; alt: string }) {
  const [url, setUrl] = useState<string | null>();
  useEffect(() => { let live = true; loadPhoto(kind, id).then((u) => live && setUrl(u), () => live && setUrl(null)); return () => { live = false; }; }, [kind, id]);
  if (url === null) return <p className="quiet">{tr('Fotoğraf bulunamadı.')}</p>;
  return url ? <img className="photo" src={url} alt={alt} /> : <div className="photo loading" />;
}
