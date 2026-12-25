import { useEffect, useState } from 'react';
import { api, send } from './api';
import { WhatsNew } from './app';
import { core, fmt, limit, parseInteger, plateText, tr, UserError, type Driver, type Row, type Vehicle } from './core';
import { VehicleForm } from './forms';
import { download } from './photo';
import { useNewPassword } from './start';
import { useStore } from './store';
import { Board, Confirm, Dialog, Field, Form, Icon, IconTile, Line, Notice, NumberField, pairs, PasswordField, Plate, Section, Switch, Tabs } from './ui';

const orNull = (s: string) => s.trim() || null;
type Open = { kind: 'vehicle' | 'removeVehicle'; vehicle?: Vehicle } | { kind: 'removeDriver'; driver: Driver }
  | { kind: 'glovebox' | 'passport' | 'driver' | 'password' | 'signOut' | 'deleteAccount' | 'news' } | null;

export function Garage({ go }: { go: (to: string) => void }) {
  const { user, vehicles, vehicle, drivers, fleet, view, select, theme, setTheme, language, setLanguage, catalog, signOut, refresh, toast } = useStore();
  const [open, setOpen] = useState<Open>(null);
  const close = () => setOpen(null);
  const passport = view?.passport;
  return (
    <>
      <section className="section">
        <header><h2>{tr('Araçlar')}</h2><button type="button" className="link" onClick={() => setOpen({ kind: 'vehicle' })}>{tr('Araç ekle')}</button></header>
        <div className="cars">
          {vehicles.map((v) => {
            const m = fleet.find((r) => r.vehicleId === v.id);
            const type = catalog.fuelTypes.find((f) => f.code === v.fuel_type);
            const on = vehicles.length > 1 && v.id === vehicle?.id;
            return (
              <article className={on ? 'car-card on' : 'car-card'} key={v.id}>
                <button type="button" className="car-pick" aria-pressed={on} onClick={() => select(v.id)}>
                  <span className="split"><Plate>{v.plate}</Plate>{on && <span className="chosen"><Icon name="check" size={16} />{tr('Seçili')}</span>}</span>
                  <b className="cut">{v.name}</b>
                  <span className="car-facts">{v.vehicle_type && v.vehicle_type !== 'car' && <span>{catalog.vehicleTypes.find((k) => k.code === v.vehicle_type)?.label}</span>}<span>{fmt.km(m?.km ?? v.initial_km)}</span><span>{m?.consumption != null ? fmt.per100(m.consumption, type?.unit) : type?.label}</span><span>{fmt.money((m?.fuelCost ?? 0) + (m?.expenseCost ?? 0))}</span></span>
                  {!!m?.overdue && <small className="danger">{tr('Bakım gecikti')}</small>}
                </button>
                <div className="car-do">
                  <button type="button" className="link" onClick={() => setOpen({ kind: 'vehicle', vehicle: v })}>{tr('Düzenle')}</button>
                  <button type="button" className="link danger" onClick={() => setOpen({ kind: 'removeVehicle', vehicle: v })}>{tr('Sil')}</button>
                </div>
              </article>
            );
          })}
          {!vehicles.length && <button type="button" className="car-card add" onClick={() => setOpen({ kind: 'vehicle' })}><Icon name="plus" />{tr('Araç ekle')}</button>}
        </div>
      </section>
      <Board
        left={<>
          {vehicle && passport && (
            <Section order={1} title={vehicles.length > 1 ? plateText(vehicle.plate) : tr('Araç bilgileri')}>
              <Line icon="book" label={tr('Torpido')} note={tr('Lastik, yağ, poliçe, yol yardım')} onClick={() => setOpen({ kind: 'glovebox' })} />
              <Line icon="clipboard" label={tr('Km karnesi')} note={tr('Satışta gösterilecek kayıt özeti')} onClick={() => setOpen({ kind: 'passport' })} />
            </Section>
          )}
          <Section order={2} title={tr('Sürücüler')} action={drivers.length ? [tr('Sürücü ekle'), () => setOpen({ kind: 'driver' })] : null}>
            {!drivers.length && <Line icon="user" label={tr('Sürücü ekle')} onClick={() => setOpen({ kind: 'driver' })} />}
            {drivers.map((d) => <div className="fleet-row" key={d.id}><Line icon="user" label={d.full_name} note={[d.phone?.trim(), d.note?.trim()].filter(Boolean).join(', ') || null} /><button type="button" className="link danger" onClick={() => setOpen({ kind: 'removeDriver', driver: d })}>{tr('Sil')}</button></div>)}
          </Section>
          <Section order={5} title={tr('Uygulama')}>
            <a className="line" href={catalog.storeUrl} target="_blank" rel="noopener"><IconTile name="download" /><span className="grow">{tr('Android uygulaması')}<small>Google Play</small></span><Icon name="right" size={18} /></a>
            <Line icon="spark" label={tr('Yenilikler')} value={catalog.version} onClick={() => setOpen({ kind: 'news' })} />
            <a className="line" href={`${import.meta.env.BASE_URL}${language === 'tr' ? 'gizlilik' : 'privacy'}.html`} target="_blank" rel="noopener"><IconTile name="shield" /><span className="grow">{tr('Gizlilik politikası')}</span><Icon name="right" size={18} /></a>
          </Section>
        </>}
        right={<>
          <Section order={3} title={tr('Hesap')}>
            <Line icon="user" label={user!.fullName} note={user!.email} />
            <Line icon="key" label={tr('Şifre değiştir')} onClick={() => setOpen({ kind: 'password' })} />
            <button type="button" className="line" onClick={() => setOpen({ kind: 'signOut' })}><IconTile name="exit" /><span className="grow">{tr('Çıkış yap')}</span></button>
            <button type="button" className="line danger" onClick={() => setOpen({ kind: 'deleteAccount' })}><IconTile name="trash" tone="danger" /><span className="grow">{tr('Hesabı sil')}</span></button>
          </Section>
          <Section order={4} title={tr('Görünüm ve dil')}><div className="stack"><Tabs value={theme} onChange={setTheme} options={[['light', tr('Açık')], ['dark', tr('Koyu')], ['system', tr('Sistem')]]} /><Tabs value={language} onChange={setLanguage} options={[['tr', 'Türkçe'], ['en', 'English']]} /></div></Section>
        </>}
      />

      {open?.kind === 'vehicle' && <VehicleForm vehicle={open.vehicle} onClose={close} />}
      {open?.kind === 'removeVehicle' && (
        <Confirm title={tr('{0} silinsin mi?', [plateText(open.vehicle!.plate)])} text={tr('Aracın tüm yakıt, gider ve hatırlatıcı kayıtları da silinir. Geri alınamaz.')} confirm={tr('Aracı sil')} onClose={close}
          onConfirm={async () => { await api('DELETE', `/vehicles/${open.vehicle!.id}`); await refresh(); toast(tr('Araç silindi.')); }} />
      )}
      {open?.kind === 'removeDriver' && (
        <Confirm title={tr('{0} silinsin mi?', [open.driver.full_name])} text={tr('Yakıt kayıtları kalır, sürücü adı kaldırılır.')} confirm={tr('Sil')} onClose={close}
          onConfirm={async () => { await api('DELETE', `/drivers/${open.driver.id}`); await refresh(); }} />
      )}
      {open?.kind === 'signOut' && <Confirm title={tr('Çıkış yapılsın mı?')} text={tr('Kayıtlarınız silinmez.')} confirm={tr('Çıkış yap')} danger={false} onClose={close} onConfirm={async () => { await signOut(); go(''); }} />}
      {open?.kind === 'driver' && <DriverForm onClose={close} />}
      {open?.kind === 'password' && <ChangePassword onClose={close} />}
      {open?.kind === 'deleteAccount' && <DeleteAccount go={go} onClose={close} />}
      {open?.kind === 'glovebox' && <Glovebox onClose={close} />}
      {open?.kind === 'passport' && <Passport onClose={close} />}
      {open?.kind === 'news' && <WhatsNew onClose={close} />}
    </>
  );
}

function DriverForm({ onClose }: { onClose: () => void }) {
  const { refresh } = useStore();
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('');
  const [note, setNote] = useState('');
  const [tried, setTried] = useState(false);
  const bad = name.trim().length < 2;
  return (
    <Dialog title={tr('Sürücü ekle')} onClose={onClose}>
      <Form submit={tr('Kaydet')} onSubmit={async () => { setTried(true); if (bad) return; await send('driver', 'POST', '/drivers', { fullName: name.trim(), phone: orNull(phone), note: orNull(note) }); await refresh(); onClose(); }}>
        <Field label={tr('Ad soyad')} value={name} maxLength={limit('personName')} onChange={setName} error={tried && bad ? tr('Ad girin.') : null} />
        <Field label={tr('Telefon')} type="tel" inputMode="tel" value={phone} maxLength={limit('phone')} onChange={setPhone} />
        <Field label={tr('Not')} value={note} maxLength={limit('driverNote')} onChange={setNote} />
      </Form>
    </Dialog>
  );
}

function ChangePassword({ onClose }: { onClose: () => void }) {
  const { user, toast } = useStore();
  const [current, setCurrent] = useState('');
  const [tried, setTried] = useState(false);
  const pass = useNewPassword(user!.email, tr('Yeni şifre'), tr('Yeni şifre (tekrar)'));
  return (
    <Dialog title={tr('Şifre değiştir')} onClose={onClose}>
      <Form submit={tr('Değiştir')} onSubmit={async () => {
        setTried(true);
        if (!current || !pass.valid) return;
        await api('POST', '/auth/change-password', { currentPassword: current, newPassword: pass.password });
        toast(tr('Şifre değiştirildi.'));
        onClose();
      }}>
        <input type="hidden" autoComplete="username" value={user!.email} readOnly />
        <PasswordField label={tr('Mevcut şifre')} autoComplete="current-password" value={current} onChange={setCurrent} error={tried && !current ? tr('Mevcut şifreyi girin.') : null} />
        {pass.fields(tried)}
      </Form>
    </Dialog>
  );
}

function DeleteAccount({ go, onClose }: { go: (to: string) => void; onClose: () => void }) {
  const { forgetSession, toast } = useStore();
  const [password, setPassword] = useState('');
  return (
    <Dialog title={tr('Hesap silinsin mi?')} onClose={onClose}>
      <Form danger submit={tr('Hesabı sil')} onSubmit={async () => {
        if (!password) throw new UserError(tr('Şifre girin.'));
        await api('DELETE', '/account', { password });
        forgetSession(); go(''); toast(tr('Hesabınız silindi.'));
      }}>
        <p>{tr('Araçlarınız, bütün kayıtlar ve fotoğraflar da silinir. Geri alınamaz.')}</p>
        <PasswordField label={tr('Şifre')} autoComplete="current-password" value={password} onChange={setPassword} />
      </Form>
    </Dialog>
  );
}

function useGlovebox(vehicleId: string): Row | null | undefined {
  const [row, setRow] = useState<Row | null>();
  const { toast } = useStore();
  useEffect(() => {
    let live = true;
    api('GET', `/vehicles/${vehicleId}/glovebox`).then((r) => live && setRow(r.glovebox ?? null), () => { if (live) { toast(tr('Bilgiler yüklenemedi.')); } });
    return () => { live = false; };
  }, [vehicleId, toast]);
  return row;
}

function Glovebox({ onClose }: { onClose: () => void }) {
  const { vehicle } = useStore();
  const row = useGlovebox(vehicle!.id);
  return <Dialog wide title={tr('Torpido')} onClose={onClose} aside={<Plate>{vehicle!.plate}</Plate>}>{row === undefined ? <div className="loading" /> : <GloveboxForm row={row ?? {}} onClose={onClose} />}</Dialog>;
}
function GloveboxForm({ row, onClose }: { row: Row; onClose: () => void }) {
  const { vehicle, view, catalog, toast } = useStore();
  const [f, setF] = useState<Record<string, string>>(() => ({
    oil: row.engine_oil_spec ?? '', litres: String(row.oil_capacity_liters ?? ''), tyre: row.tire_size_pressure ?? '', season: row.active_tire_season ?? 'summer',
    mounted: row.tire_mounted_at_km == null ? '' : fmt.integer(row.tire_mounted_at_km), battery: row.battery_install_date ?? '', insurance: row.insurance_policy_no ?? '', kasko: row.kasko_policy_no ?? '', roadside: row.roadside_phone ?? '', parts: row.part_codes_notes ?? '',
  }));
  const set = (key: string) => (v: string) => setF({ ...f, [key]: v });
  const field = (key: string, label: string, more: object = {}) => <Field label={label} value={f[key]} maxLength={limit('glovebox')} onChange={set(key)} {...more} />;
  const mounted = parseInteger(f.mounted);
  const driven = mounted !== null && view!.currentKm >= mounted ? view!.currentKm - mounted : null;
  return (
    <Form submit={tr('Kaydet')} onSubmit={async () => {
      await send('glovebox', 'PUT', `/vehicles/${vehicle!.id}/glovebox`, {
        engine_oil_spec: orNull(f.oil), oil_capacity_liters: orNull(f.litres), tire_size_pressure: orNull(f.tyre), active_tire_season: f.season, tire_mounted_at_km: mounted,
        battery_install_date: orNull(f.battery), insurance_policy_no: orNull(f.insurance), kasko_policy_no: orNull(f.kasko), roadside_phone: orNull(f.roadside), part_codes_notes: orNull(f.parts),
      });
      toast(tr('Kaydedildi.')); onClose();
    }}>
      <h2>{tr('Lastik')}</h2>
      <Tabs value={f.season} onChange={set('season')} options={pairs(catalog.tireSeasons)} />
      {field('tyre', tr('Ebat ve basınç'))}
      <NumberField label={tr('Takıldığı km')} value={f.mounted} onChange={set('mounted')} suffix="km" />
      {driven !== null && <p className="hint">{tr('Bu lastiklerle {0}', [fmt.km(driven)])}</p>}
      <h2>{tr('Yağ, akü, parça')}</h2>
      <div className="pair wide-first">{field('oil', tr('Motor yağı'))}{field('litres', tr('Litre'))}</div>
      {field('battery', tr('Akü'))}{field('parts', tr('Parça kodları, not'), { rows: 3, maxLength: limit('gloveboxNotes') })}
      <h2>{tr('Sigorta ve yol yardım')}</h2>
      {field('insurance', tr('Trafik sigortası, poliçe no'))}{field('kasko', tr('Kasko, poliçe no'))}{field('roadside', tr('Yol yardım telefonu'), { type: 'tel', inputMode: 'tel' })}
    </Form>
  );
}

function Passport({ onClose }: { onClose: () => void }) {
  const { vehicle, view, rowsOf, toast } = useStore();
  const glovebox = useGlovebox(vehicle!.id);
  const [hideAmounts, setHideAmounts] = useState(true);
  const [hidePlate, setHidePlate] = useState(false);
  const p = view!.passport;
  const text = core<string>('passport', { vehicle, ...rowsOf(vehicle!.id), glovebox: glovebox ?? null, hidePlate, hideAmounts });
  const save = async () => {
    const copied = await navigator.clipboard.writeText(text).then(() => true, () => false);
    download(`kontak_karne_${hidePlate ? 'gizli' : fileSafe(vehicle!.plate)}.txt`, `\uFEFF${text}`, 'text/plain');
    toast(copied ? tr('Karne kopyalandı.') : tr('Kaydedildi.'));
  };
  return (
    <Dialog wide title={tr('Km karnesi')} onClose={onClose}>
      <Form submit={tr('Kopyala ve kaydet')} onSubmit={save} disabled={glovebox === undefined}>
        {p.ordered && p.logs > 0 && <Notice level="neutral">{tr('Km kayıtları tutarlı')}</Notice>}
        <Line dense label={tr('Kayıtlı yol')} value={fmt.km(p.spanKm)} />
        <Line dense label={tr('Fotoğraflı kayıt')} value={tr('%{0}', [p.photoPercent])} />
        <Line dense label={tr('Bakım kaydı')} value={String(p.maintenance)} />
        <Switch label={tr('Tutarları gizle')} value={hideAmounts} onChange={setHideAmounts} />
        <Switch label={tr('Plakayı gizle')} value={hidePlate} onChange={setHidePlate} />
        <h2>{tr('Önizleme')}</h2>
        <pre>{text}</pre>
      </Form>
    </Dialog>
  );
}
const fileSafe = (s: string) => s.replace(/[^A-Za-z0-9]/g, '_');
