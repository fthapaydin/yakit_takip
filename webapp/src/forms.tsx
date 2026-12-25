import { useMemo, useRef, useState } from 'react';
import { send as sendRecord } from './api';
import { core, fmt, limit, parseDecimal, parseInteger, tr, UserError, type Expense, type Fill, type Vehicle } from './core';
import { readPhoto, type Photo } from './photo';
import { useStore } from './store';
import { Dialog, Field, Form, NumberField, pairs, Plate, Select, ServerPhoto, Switch, Tabs, Icon } from './ui';

/** `datetime-local` alanının beklediği yerel saat. */
export const localInput = (d: Date, withTime = true) => new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, withTime ? 16 : 10);
/** Gelecek saat seçilemez. */
const notFuture = (value: string) => { const d = new Date(value); if (Number.isNaN(d.getTime())) throw new UserError(tr('Tarih seçin.')); return new Date(Math.min(d.getTime(), Date.now())).toISOString(); };
const orNull = (s: string) => s.trim() || null;
const isPhone = () => matchMedia('(pointer: coarse)').matches;

export function PhotoButtons({ busy, onPick }: { busy: boolean; onPick: (file: File) => void }) {
  const camera = useRef<HTMLInputElement>(null);
  const gallery = useRef<HTMLInputElement>(null);
  const input = (ref: typeof camera, capture: boolean) => (
    <input ref={ref} type="file" hidden accept="image/*" capture={capture ? 'environment' : undefined} onChange={(e) => { const f = e.target.files?.[0]; e.target.value = ''; if (f) onPick(f); }} />
  );
  return (
    <div className="pair">
      {input(camera, true)}{input(gallery, false)}
      {isPhone() && <button type="button" className="outline" disabled={busy} onClick={() => camera.current!.click()}>{tr('Fişi çek')}</button>}
      <button type="button" className="outline" disabled={busy} aria-busy={busy} onClick={() => gallery.current!.click()}>{busy ? tr('Fotoğraf okunuyor') : isPhone() ? tr('Galeriden al') : tr('Fiş fotoğrafı seç')}</button>
    </div>
  );
}

interface FuelCheck { previousKm: number | null; fields: { km: string | null; liters: string | null; price: string | null; total: string | null }; errors: string[]; warnings: string[] }

export function FuelForm({ vehicle, fill, onClose }: { vehicle: Vehicle; fill?: Fill; onClose: () => void }) {
  const { catalog, drivers, rowsOf, refresh, toast } = useStore();
  const type = catalog.fuelTypes.find((f) => f.code === vehicle.fuel_type)!;
  const [km, setKm] = useState(fill ? fmt.integer(fill.odometerKm) : '');
  const [liters, setLiters] = useState(fill ? fmt.decimal(fill.liters) : '');
  const [price, setPrice] = useState(fill ? fmt.decimal(fill.pricePerLiter) : '');
  const [total, setTotal] = useState(fill ? fmt.decimal(fill.totalCost) : '');
  const [locked, setLocked] = useState(!fill || Math.abs(fill.liters * fill.pricePerLiter - fill.totalCost) < 0.01);
  const recent = useRef<string[]>([]);
  const [full, setFull] = useState(fill?.isFullTank ?? true);
  const [reserve, setReserve] = useState(fill?.isReserveLightOn ?? false);
  const [utts, setUtts] = useState(fill?.isUttsVerified ?? false);
  const [subType, setSubType] = useState(fill?.fuelSubType ?? 'lpg');
  const [condition, setCondition] = useState(fill?.drivingCondition ?? 'mixed');
  const [driver, setDriver] = useState(fill?.driverId ?? '');
  const [station, setStation] = useState(fill?.stationName ?? '');
  const [notes, setNotes] = useState(fill?.notes ?? '');
  const [when, setWhen] = useState(localInput(fill ? new Date(fill.recordedAt) : new Date()));
  const [extra, setExtra] = useState(!!fill);
  // undefined: fotoğraf değişmedi, null: kaldırıldı
  const [photo, setPhoto] = useState<Photo | null | undefined>(undefined);
  const [capturedAt, setCapturedAt] = useState<string | null>(null);
  const [candidates, setCandidates] = useState<number[]>([]);
  const [hints, setHints] = useState<string[]>([]);
  const [reading, setReading] = useState(false);
  const [tried, setTried] = useState(false);
  const [warnings, setWarnings] = useState<string[] | null>(null);
  const kmFromPhoto = useRef<string | null>(null);

  const rows = useMemo(() => rowsOf(vehicle.id).entries, [rowsOf, vehicle.id]);
  const inspect = (t = total): FuelCheck => core('fuelCheck', {
    entries: rows, excludeId: fill?.id, tank: vehicle.tank_capacity_liters, km, liters, price, total: t, initialKm: vehicle.initial_km, fuelSubType: type.dual ? subType : null,
    recordedAt: new Date(when || Date.now()).toISOString(),
  });
  const check = inspect();
  const typedKm = parseInteger(km);
  const delta = check.previousKm !== null && typedKm !== null ? typedKm - check.previousKm : null;

  /** İki değer yazılınca üçüncüsü hesaplanır (mobil formla aynı kural). */
  const edit = (field: 'liters' | 'price' | 'total', value: string) => {
    setHints([]);
    recent.current = [...recent.current.filter((f) => f !== field), field].slice(-2);
    const next = { liters, price, total, [field]: value };
    const l = parseDecimal(next.liters) ?? 0, p = parseDecimal(next.price) ?? 0, t = parseDecimal(next.total) ?? 0;
    const has = (f: string) => recent.current.includes(f);
    if (locked) next.total = l > 0 && p > 0 ? fmt.decimal(l * p) : '';
    else if (has('liters') && has('price') && l > 0 && p > 0) next.total = fmt.decimal(l * p);
    else if (has('liters') && has('total') && l > 0 && t > 0) next.price = fmt.decimal(t / l);
    else if (has('price') && has('total') && p > 0 && t > 0) next.liters = fmt.decimal(t / p);
    setLiters(next.liters); setPrice(next.price); setTotal(next.total);
  };

  const pick = async (file: File) => {
    setReading(true);
    try {
      const { reading: r, photo: masked, capturedAt: taken } = await readPhoto(file, check.previousKm ?? vehicle.initial_km);
      setPhoto(masked); setCapturedAt(taken); setCandidates(r.candidates.map((c) => c.km));
      const best = r.candidates[0];
      if (best?.reliable && (!km || km === kmFromPhoto.current)) { kmFromPhoto.current = fmt.integer(best.km); setKm(kmFromPhoto.current); }
      if (r.liters !== null) setLiters(fmt.decimal(r.liters));
      const notesFor: string[] = [];
      if (r.gallons !== null) notesFor.push(tr('{0} galon litreye çevrildi.', [fmt.decimal(r.gallons)]));
      if (r.currency) {
        // Kayıtlar ₺'dir: yabancı tutar yazılmaz
        setPrice(''); setTotal(''); setLocked(false); recent.current = ['liters'];
        notesFor.push(r.totalCost === null ? tr('Fiş {0} ile kesilmiş, ₺ tutarını girin.', [r.currency]) : tr('Fişte {0}{1} yazıyor, ₺ tutarını girin.', [r.currency, fmt.decimal(r.totalCost)]));
      } else {
        if (r.unitPrice !== null) setPrice(fmt.decimal(r.unitPrice));
        if (r.totalCost !== null) {
          setTotal(fmt.decimal(r.totalCost));
          setLocked(r.liters !== null && r.unitPrice !== null && Math.abs(r.liters * r.unitPrice - r.totalCost) < 0.01);
          recent.current = ['total'];
        }
        if (r.isInvoice) setUtts(true);
      }
      if (r.inconsistent) notesFor.push(tr('Litre, fiyat ve tutar birbirini tutmuyor. Fişle karşılaştırın.'));
      else if (r.computedTotal && !r.currency) notesFor.push(tr('Tutar fişte okunamadı, hesaplandı.'));
      setHints(notesFor);
      if (r.station && !station.trim()) setStation(r.station);
      const nothing = r.liters === null && r.unitPrice === null && r.totalCost === null && !best?.reliable;
      if (nothing) toast(tr('Fotoğraftan değer okunamadı, elle girin.'));
      else if (!masked) toast(tr('Fotoğraftaki kişisel bilgiler gizlenemedi, fotoğraf saklanmadı.'));
    } catch (e) {
      toast(e instanceof UserError ? e.message : tr('Fotoğraf okunamadı.'));
    } finally { setReading(false); }
  };

  const send = async () => {
    const body = {
      vehicleId: vehicle.id, odometerKm: parseInteger(km), liters: parseDecimal(liters), pricePerLiter: parseDecimal(price),
      totalCost: parseDecimal(total), isFullTank: full, isReserveLightOn: !full && reserve, isUttsVerified: utts, drivingCondition: condition,
      fuelSubType: type.dual ? subType : null, driverId: orNull(driver), stationName: orNull(station), notes: orNull(notes),
      imageCapturedAt: capturedAt, recordedAt: notFuture(when), ...(photo !== undefined && { odometerImageBase64: photo?.base64 ?? null }),
    };
    await (fill ? sendRecord('fuel', 'PUT', `/fuel-entries/${fill.id}`, body) : sendRecord('fuel', 'POST', '/fuel-entries', body));
    await refresh(vehicle.id, true);
    onClose();
  };
  const submit = async () => {
    setTried(true);
    if (Object.values(check.fields).some(Boolean)) return;
    if (check.errors.length) throw new UserError(check.errors[0]);
    if (check.warnings.length) { setWarnings(check.warnings); return; }
    await send();
  };
  const err = tried ? check.fields : { km: null, liters: null, price: null, total: null };
  return (
    <Dialog wide title={fill ? tr('Kaydı düzenle') : tr('Yakıt ekle')} onClose={onClose} aside={<Plate>{vehicle.plate}</Plate>}>
      <Form submit={tr('Kaydet')} onSubmit={submit} disabled={reading}>
        <PhotoButtons busy={reading} onPick={pick} />
        {(photo || (photo === undefined && fill?.hasPhoto)) && (
          <div className="photo-box">
            {photo ? <img className="photo" src={photo.url} alt={tr('Fiş veya sayaç fotoğrafı')} /> : <ServerPhoto kind="fuel-entries" id={fill!.id} alt={tr('Fiş veya sayaç fotoğrafı')} />}
            <button type="button" aria-label={tr('Fotoğrafı kaldır')} onClick={() => { setPhoto(null); setCandidates([]); }}><Icon name="close" /></button>
          </div>
        )}
        <NumberField label={tr('Sayaç')} value={km} onChange={setKm} suffix="km" error={err.km} />
        {check.previousKm !== null && !err.km && <p className="hint">{delta !== null && delta > 0 ? tr('{0} yol', [fmt.km(delta)]) : tr('Önceki {0}', [fmt.km(check.previousKm)])}</p>}
        {candidates.length > 1 && <Tabs kind="chips" value={String(typedKm ?? '')} onChange={(v) => setKm(fmt.integer(Number(v)))} options={candidates.map((c) => [String(c), fmt.integer(c)] as const)} />}
        {type.dual && <Tabs value={subType} onChange={setSubType} options={[['lpg', 'LPG'], ['gasoline', tr('Benzin')]]} />}
        <div className="pair">
          <NumberField label={tr('Miktar')} value={liters} onChange={(v) => edit('liters', v)} suffix={type.unit} digits={4} decimals={2} error={err.liters} />
          <NumberField label={tr('Birim fiyat')} value={price} onChange={(v) => edit('price', v)} suffix={`₺/${type.unit}`} digits={3} decimals={2} error={err.price} />
        </div>
        <NumberField label={tr('Tutar')} value={total} onChange={(v) => { if (!locked) edit('total', v); }} digits={8} decimals={2} error={err.total}
          suffix={<>₺ <button type="button" aria-label={locked ? tr('Tutarı elle gir') : tr('Otomatik hesapla')} onClick={() => { const l = parseDecimal(liters) ?? 0, p = parseDecimal(price) ?? 0; if (!locked && l > 0 && p > 0) setTotal(fmt.decimal(l * p)); setLocked(!locked); }}><Icon name={locked ? 'lock' : 'unlock'} size={18} /></button></>} />
        {hints.map((h) => <p key={h} className="hint warning">{h}</p>)}
        <Tabs value={full ? 'full' : 'part'} onChange={(v) => setFull(v === 'full')} options={[['full', tr('Depo doldu')], ['part', tr('Kısmi')]]} />
        {!full && <Switch label={tr('Yakıt ışığı yanıyordu')} value={reserve} onChange={setReserve} />}
        <Field label={tr('Tarih')} type="datetime-local" value={when} max={localInput(new Date())} onChange={setWhen} />
        {!extra ? <button type="button" className="link start" onClick={() => setExtra(true)}>{tr('İstasyon, sürücü, not…')}</button> : (
          <>
            <Field label={tr('İstasyon')} value={station} maxLength={limit('station')} onChange={setStation} />
            {drivers.length > 0 && <Select label={tr('Sürücü')} value={driver} onChange={setDriver} options={[['', tr('Kendim')], ...drivers.map((d) => [d.id, d.full_name] as const)]} />}
            <Tabs value={condition} onChange={setCondition} options={pairs(catalog.drivingConditions)} />
            <Switch label={tr('UTTS veya faturalı')} value={utts} onChange={setUtts} />
            <Field label={tr('Not')} value={notes} maxLength={limit('notes')} onChange={setNotes} />
          </>
        )}
      </Form>
      {warnings && (
        <Dialog title={tr('Bu değerler doğru mu?')} onClose={() => setWarnings(null)}>
          <Form submit={tr('Doğru, kaydet')} onSubmit={send}><div className="prose">{warnings.map((w) => <p key={w}>{w}</p>)}</div></Form>
        </Dialog>
      )}
    </Dialog>
  );
}

export function ExpenseForm({ vehicle, currentKm, expense, onClose }: { vehicle: Vehicle; currentKm: number; expense?: Expense; onClose: () => void }) {
  const { catalog, refresh, toast } = useStore();
  const [category, setCategory] = useState(expense?.category ?? 'maintenance');
  const chosen = catalog.expenseCategories.find((c) => c.code === category)!;
  const [title, setTitle] = useState(expense?.displayTitle ?? chosen.label);
  const [amount, setAmount] = useState(expense ? fmt.decimal(expense.amount) : '');
  const startKm = expense ? expense.odometerKm : currentKm;
  const [km, setKm] = useState(startKm === null ? '' : fmt.integer(startKm));
  const [when, setWhen] = useState(localInput(expense ? new Date(expense.recordedAt) : new Date(), false));
  const [notes, setNotes] = useState(expense?.notes ?? '');
  const [photo, setPhoto] = useState<Photo | null>(null);
  const [reading, setReading] = useState(false);
  const pick = async (file: File) => {
    setReading(true);
    try {
      const { photo: masked, reading: r } = await readPhoto(file, null);
      if (!masked) throw new UserError(tr('Fotoğraf eklenemedi. Yazıların okunduğu net bir fotoğraf seçin.'));
      setPhoto(masked);
      if (!amount && r.totalCost !== null && !r.currency && !r.inconsistent) setAmount(fmt.decimal(r.totalCost));
    } catch (e) { toast(e instanceof UserError ? e.message : tr('Fotoğraf eklenemedi. Yazıların okunduğu net bir fotoğraf seçin.')); } finally { setReading(false); }
  };
  const submit = async () => {
    const value = parseDecimal(amount);
    if (value === null || value < 1) throw new UserError(tr('Tutar en az 1,00 ₺ olmalı.'));
    const clean = title.trim();
    // Hazır ad Türkçe saklanır ki dil değişince çevrilebilsin
    const body = {
      vehicleId: vehicle.id, category, title: !clean || clean === chosen.label ? chosen.storedTitle : clean, amount: value, odometerKm: parseInteger(km), notes: orNull(notes),
      recordedAt: notFuture(`${when}T${localInput(expense ? new Date(expense.recordedAt) : new Date()).slice(11)}`), ...(photo && { receiptImageBase64: photo.base64 }),
    };
    await (expense ? sendRecord('expense', 'PUT', `/expenses/${expense.id}`, body) : sendRecord('expense', 'POST', '/expenses', body));
    await refresh(vehicle.id, true);
    onClose();
  };
  return (
    <Dialog title={expense ? tr('Gideri düzenle') : tr('Gider ekle')} onClose={onClose}>
      <Form submit={expense ? tr('Güncelle') : tr('Kaydet')} onSubmit={submit} disabled={reading}>
        <Select label={tr('Kategori')} value={category} options={pairs(catalog.expenseCategories)} onChange={(v) => { if (!title.trim() || title.trim() === chosen.label) setTitle(catalog.expenseCategories.find((c) => c.code === v)!.label); setCategory(v); }} />
        <Field label={tr('Başlık')} value={title} maxLength={limit('title')} onChange={setTitle} />
        <div className="pair">
          <NumberField label={tr('Tutar')} value={amount} onChange={setAmount} suffix="₺" digits={8} decimals={2} />
          <NumberField label={tr('Sayaç')} value={km} onChange={setKm} suffix="km" />
        </div>
        <Field label={tr('Tarih')} type="date" value={when} max={localInput(new Date(), false)} onChange={setWhen} />
        <Field label={tr('Not')} value={notes} maxLength={limit('notes')} onChange={setNotes} />
        {photo ? <img className="photo" src={photo.url} alt={tr('Fiş veya sayaç fotoğrafı')} /> : expense?.hasPhoto && <ServerPhoto kind="expenses" id={expense.id} alt={tr('Fiş veya sayaç fotoğrafı')} />}
        <PhotoButtons busy={reading} onPick={pick} />
      </Form>
    </Dialog>
  );
}

export function ReminderForm({ vehicle, currentKm, initial, onClose }: { vehicle: Vehicle; currentKm: number; initial: string; onClose: () => void }) {
  const { catalog, refresh } = useStore();
  const find = (code: string) => catalog.reminderTypes.find((t) => t.code === code)!;
  const defaults = (code: string) => {
    const t = find(code);
    const d = new Date();
    if (t.intervalMonths) { const day = d.getDate(); d.setDate(1); d.setMonth(d.getMonth() + t.intervalMonths); d.setDate(Math.min(day, new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate())); }
    return { type: code, title: t.label, km: t.intervalKm ? fmt.integer(currentKm + t.intervalKm) : '', date: t.intervalMonths ? localInput(d, false) : '' };
  };
  const [f, setF] = useState(() => defaults(initial));
  const [repeat, setRepeat] = useState(true);
  const type = find(f.type);
  const canRepeat = !!(type.intervalKm || type.intervalMonths);
  const submit = async () => {
    const targetKm = parseInteger(f.km);
    if (targetKm === null && !f.date) throw new UserError(tr('Km veya tarih girin.'));
    const clean = f.title.trim();
    await sendRecord('reminder', 'POST', '/reminders', {
      vehicleId: vehicle.id, type: f.type, title: !clean || clean === type.label ? type.storedTitle : clean, targetKm,
      targetDate: f.date ? new Date(`${f.date}T09:00`).toISOString() : null,
      intervalKm: canRepeat && repeat ? type.intervalKm : null, intervalMonths: canRepeat && repeat ? type.intervalMonths : null,
    });
    await refresh(vehicle.id);
    onClose();
  };
  return (
    <Dialog title={tr('Hatırlatıcı ekle')} onClose={onClose}>
      <Form submit={tr('Kaydet')} onSubmit={submit}>
        <Select label={tr('Tür')} value={f.type} options={pairs(catalog.reminderTypes)} onChange={(v) => setF(defaults(v))} />
        <Field label={tr('Başlık')} value={f.title} maxLength={limit('title')} onChange={(title) => setF({ ...f, title })} />
        <NumberField label={tr('Hedef km')} value={f.km} onChange={(km) => setF({ ...f, km })} suffix="km" />
        <Field label={tr('Hedef tarih')} type="date" value={f.date} onChange={(date) => setF({ ...f, date })} />
        {canRepeat && <Switch label={tr('Tamamlanınca yenisini kur')} value={repeat} onChange={setRepeat} />}
      </Form>
    </Dialog>
  );
}

export function VehicleForm({ vehicle, onClose }: { vehicle?: Vehicle; onClose: (created?: string) => void }) {
  const { catalog, refresh } = useStore();
  const [plate, setPlate] = useState(vehicle?.plate ?? '');
  const [name, setName] = useState(vehicle?.name ?? '');
  const [kind, setKind] = useState(vehicle?.vehicle_type ?? 'car');
  const [fuel, setFuel] = useState(vehicle?.fuel_type ?? 'diesel');
  const [fuelPicked, setFuelPicked] = useState(!!vehicle);
  const [km, setKm] = useState(vehicle ? fmt.integer(vehicle.initial_km) : '');
  const [tank, setTank] = useState(vehicle?.tank_capacity_liters ? fmt.decimal(vehicle.tank_capacity_liters) : '');
  const [budget, setBudget] = useState(vehicle?.monthly_budget ? fmt.decimal(vehicle.monthly_budget) : '');
  const [tried, setTried] = useState(false);
  const errors = {
    plate: plate.trim().length < 4 ? tr('Geçerli bir plaka girin.') : null,
    name: name.trim().length < 2 ? tr('Marka ve model girin.') : null,
    km: parseInteger(km) === null ? tr('Km girin.') : null,
  };
  const submit = async () => {
    setTried(true);
    if (Object.values(errors).some(Boolean)) return;
    const body = { name: name.trim(), plate: plate.trim(), vehicleType: kind, fuelType: fuel, initialKm: parseInteger(km), tankCapacityLiters: parseDecimal(tank), monthlyBudget: parseDecimal(budget) };
    const id = vehicle ? (await sendRecord('vehicle', 'PUT', `/vehicles/${vehicle.id}`, body), vehicle.id) : (await sendRecord('vehicle', 'POST', '/vehicles', body)).vehicle.id;
    await refresh(id);
    onClose(id);
  };
  return (
    <Dialog title={vehicle ? tr('Aracı düzenle') : tr('Araç ekle')} onClose={() => onClose()}>
      <Form submit={vehicle ? tr('Güncelle') : tr('Kaydet')} onSubmit={submit}>
        <Tabs value={kind} onChange={(k) => { setKind(k); if (!fuelPicked) setFuel(k === 'motorcycle' ? 'gasoline' : 'diesel'); }} options={pairs(catalog.vehicleTypes)} />
        <Field label={tr('Plaka')} value={plate} maxLength={limit('plate')} autoComplete="off" error={tried ? errors.plate : null} onChange={(v) => setPlate(v.toLocaleUpperCase('en').replace(/[^A-Z0-9 ]/g, ''))} />
        <Field label={tr('Marka, model')} value={name} maxLength={limit('vehicleName')} error={tried ? errors.name : null} onChange={setName} />
        <Tabs kind="chips" value={fuel} onChange={(f) => { setFuel(f); setFuelPicked(true); }} options={pairs(catalog.fuelTypes)} />
        <div className="pair">
          <NumberField label={vehicle ? tr('Başlangıç km') : tr('Sayaç')} value={km} onChange={setKm} suffix="km" error={tried ? errors.km : null} />
          <NumberField label={fuel === 'electric' ? tr('Batarya') : tr('Depo')} value={tank} onChange={setTank} digits={4} decimals={2} suffix={catalog.fuelTypes.find((f) => f.code === fuel)!.unit} />
        </div>
        <NumberField label={tr('Aylık bütçe (isteğe bağlı)')} value={budget} onChange={setBudget} digits={8} decimals={2} suffix="₺" />
      </Form>
    </Dialog>
  );
}
