import { useState } from 'react';
import { api } from './api';
import { core, limit, tr, UserError } from './core';
import { useStore, type Ticket } from './store';
import { BrandMark, Dialog, Field, Form, Icon, PasswordField } from './ui';

/** Arkadaşa gösterilen deneme yayınında örnek hesap (`npm run demo:build` ekler); başka yerde yoktur. */
export const demo = document.querySelector<HTMLMetaElement>('meta[name=kontak-demo]')?.content.split(' ') ?? null;

type Go = { go: (to: string) => void };
const check = (kind: string, value: string, more: object = {}) => core<string | null>('field', { kind, value, ...more });
function Rules({ password, email }: { password: string; email: string }) {
  const r = core<{ length: boolean; cases: boolean; digitAndSymbol: boolean; error: string | null }>('password', { password, email });
  const rule = (label: string, ok: boolean, failed = false) => <li className={failed ? 'failed' : ok ? 'passed' : ''} key={label}><Icon name={failed ? 'close' : 'check'} size={15} />{label}</li>;
  return <ul className="rules">{rule(tr('8+ karakter'), r.length)}{rule(tr('Büyük ve küçük harf'), r.cases)}{rule(tr('Rakam ve sembol'), r.digitAndSymbol)}{password && r.length && r.cases && r.digitAndSymbol && r.error && rule(tr('Tahmini kolay'), false, true)}</ul>;
}
/** Yeni şifre ve tekrarı; kurallar mobil uygulamayla ve sunucuyla aynıdır. */
export function useNewPassword(email: string, label: string, again: string) {
  const [password, setPassword] = useState('');
  const [confirm, setConfirm] = useState('');
  const errors = [check('password', password, { email }), check('confirm', confirm, { password })];
  const fields = (tried: boolean) => (
    <>
      <PasswordField label={label} value={password} onChange={setPassword} autoComplete="new-password" error={tried ? errors[0] : null} />
      <Rules password={password} email={email} />
      <PasswordField label={again} value={confirm} onChange={setConfirm} autoComplete="new-password" error={tried ? errors[1] : null} />
    </>
  );
  return { password, valid: !errors[0] && !errors[1], fields };
}

export function SignIn({ go }: Go) {
  const { signIn } = useStore();
  const [email, setEmail] = useState(demo?.[0] ?? '');
  const [password, setPassword] = useState(demo?.[1] ?? '');
  const [tried, setTried] = useState(false);
  const errors = [check('email', email), password ? null : tr('Şifre girin.')];
  return (
    <Dialog title={tr('Giriş yap')} onClose={() => go('')}>
      <Form submit={tr('Giriş yap')} onSubmit={async () => { setTried(true); if (errors.some(Boolean)) return; await signIn(email, password); go(''); }}>
        <div className="welcome"><BrandMark size={44} /><span>{demo ? tr('Deneme sürümü. Eklediğiniz kayıtlar bir süre sonra silinir, gerçek bilgi yazmayın.') : tr('Aracınızın yakıt ve masraf defteri')}</span></div>
        <Field label={tr('E-posta')} type="email" autoComplete="username" value={email} maxLength={limit('email')} onChange={setEmail} error={tried ? errors[0] : null} />
        <PasswordField label={tr('Şifre')} autoComplete="current-password" value={password} onChange={setPassword} error={tried ? errors[1] : null} />
        {!demo && <div className="actions spread"><button type="button" className="link" onClick={() => go('sifre')}>{tr('Şifremi unuttum')}</button><button type="button" className="link" onClick={() => go('kayit')}>{tr('Hesap oluştur')}</button></div>}
      </Form>
    </Dialog>
  );
}

export function SignUp({ go }: Go) {
  const { signUp, language } = useStore();
  const [pending, setPending] = useState<Ticket | null>(null);
  const [name, setName] = useState('');
  const [email, setEmail] = useState('');
  const [tried, setTried] = useState(false);
  const pass = useNewPassword(email, tr('Şifre'), tr('Şifre (tekrar)'));
  const errors = [check('name', name), check('email', email)];
  if (pending) return <EnterCode pending={pending} go={go} />;
  return (
    <Dialog title={tr('Hesap oluştur')} onClose={() => go('')}>
      <Form submit={tr('Hesap oluştur')} onSubmit={async () => { setTried(true); if (errors.some(Boolean) || !pass.valid) return; const wait = await signUp(name.trim(), email, pass.password); if (wait) setPending(wait); else go(''); }}>
        <Field label={tr('Ad soyad')} autoComplete="name" value={name} maxLength={limit('personName')} onChange={setName} error={tried ? errors[0] : null} />
        <Field label={tr('E-posta')} type="email" autoComplete="username" value={email} maxLength={limit('email')} onChange={setEmail} error={tried ? errors[1] : null} />
        {pass.fields(tried)}
        <a className="link start" href={`${import.meta.env.BASE_URL}${language === 'tr' ? 'gizlilik' : 'privacy'}.html`} target="_blank" rel="noopener">{tr('Gizlilik politikası')}</a>
      </Form>
    </Dialog>
  );
}

/** Adresin sahibi olduğunu gösteren 6 haneli kod; girilene kadar hesap açılmaz. */
function EnterCode({ pending, go }: Go & { pending: Ticket }) {
  const { verifyEmail, language, toast } = useStore();
  const [code, setCode] = useState('');
  const [tried, setTried] = useState(false);
  const bad = code.length !== 6;
  const resend = async () => {
    try { await api('POST', '/auth/resend-code', { ticket: pending.ticket, language }); setCode(''); setTried(false); toast(tr('Yeni kod gönderildi.')); } catch (e) { toast(e instanceof UserError ? e.message : tr('İşlem tamamlanamadı. Tekrar deneyin.')); }
  };
  return (
    <Dialog title={tr('E-postanızı doğrulayın')} onClose={() => go('')}>
      <Form submit={tr('Doğrula')} onSubmit={async () => { setTried(true); if (bad) return; await verifyEmail(pending.ticket, code); go(''); }}>
        <p>{tr('{0} adresine 6 haneli bir kod gönderdik. {1} dakika geçerli.', [pending.email, pending.minutes])}</p>
        <Field label={tr('Kod')} value={code} inputMode="numeric" autoComplete="one-time-code" maxLength={12} onChange={(v) => setCode(v.replace(/\D/g, '').slice(0, 6))} error={tried && bad ? tr('6 haneyi yazın.') : null} />
        <button type="button" className="link start" onClick={() => void resend()}>{tr('Kodu yeniden gönder')}</button>
      </Form>
    </Dialog>
  );
}

export function Forgot({ go }: Go) {
  const [email, setEmail] = useState('');
  const [key, setKey] = useState('');
  const [tried, setTried] = useState(false);
  const [nextKey, setNextKey] = useState<string | null>(null);
  const pass = useNewPassword(email, tr('Yeni şifre'), tr('Yeni şifre (tekrar)'));
  const errors = [check('email', email), key.replace(/[-\s]/g, '').length < 10 ? tr('12 haneli kurtarma anahtarını girin.') : null];
  if (nextKey) {
    return (
      <Dialog title={tr('Yeni kurtarma anahtarı')} onClose={() => {}}>
        <Form submit={tr('Yazdım')} onSubmit={() => go('giris')}><div className="prose"><p>{tr('Eskisi artık geçersiz. Bunu bir yere yazın, bir daha gösterilmez.')}</p><code>{nextKey}</code></div></Form>
      </Dialog>
    );
  }
  return (
    <Dialog title={tr('Şifre sıfırla')} onClose={() => go('giris')}>
      <Form submit={tr('Şifreyi değiştir')} onSubmit={async () => {
        setTried(true);
        if (errors.some(Boolean) || !pass.valid) return;
        setNextKey((await api('POST', '/auth/forgot-password', { email, recoveryKey: key.trim(), newPassword: pass.password })).recoveryKey);
      }}>
        <Field label={tr('E-posta')} type="email" autoComplete="username" value={email} maxLength={limit('email')} onChange={setEmail} error={tried ? errors[0] : null} />
        <Field label={tr('Kurtarma anahtarı')} autoComplete="off" value={key} maxLength={20} onChange={(v) => setKey(v.toUpperCase())} error={tried ? errors[1] : null} />
        {pass.fields(tried)}
      </Form>
    </Dialog>
  );
}
