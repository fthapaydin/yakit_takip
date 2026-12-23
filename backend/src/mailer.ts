import crypto from 'node:crypto';
import net from 'node:net';
import tls from 'node:tls';

export interface MailConfig {
  host: string;
  port: number;
  user: string;
  pass: string;
  from: string;
}

const TIMEOUT_MS = 15_000;
const ADDRESS_RE = /^[^\s<>"@]+@[^\s<>"@]+$/;

/** SMTP_* ayarları. Hiçbiri yoksa null (doğrulama kapalı), eksikse başlangıçta hata. */
export function mailConfigFromEnv(env: NodeJS.ProcessEnv): MailConfig | null {
  const get = (name: string): string => env[name]?.trim() ?? '';
  const host = get('SMTP_HOST');
  const user = get('SMTP_USER');
  // Google uygulama şifresini dört harflik gruplar halinde gösterir
  const pass = get('SMTP_PASS').replace(/\s/g, '');
  if (!host && !user && !pass) return null;
  const from = get('MAIL_FROM') || user;
  const port = Number(get('SMTP_PORT') || 465);
  if (!host || !user || !pass || !ADDRESS_RE.test(from)) {
    throw new Error('E-posta için SMTP_HOST, SMTP_USER ve SMTP_PASS birlikte verilmelidir.');
  }
  if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error('SMTP_PORT geçersiz.');
  return { host, port, user, pass, from };
}

const isLoopback = (host: string): boolean => host === '127.0.0.1' || host === 'localhost';

/** Kütüphanesiz SMTP. Bağlantı baştan TLS'tir (465); yalnızca aynı bilgisayardaki deneme sunucusuna düz bağlanır. */
export async function sendMail(config: MailConfig, to: string, subject: string, text: string): Promise<void> {
  if (!ADDRESS_RE.test(to)) throw new Error('Alıcı adresi geçersiz.');
  const socket: net.Socket = isLoopback(config.host)
    ? net.connect(config.port, config.host)
    : tls.connect({ host: config.host, port: config.port, servername: config.host, rejectUnauthorized: true, minVersion: 'TLSv1.2' });
  socket.setEncoding('utf8');
  socket.setTimeout(TIMEOUT_MS, () => socket.destroy(new Error('E-posta sunucusu yanıt vermedi.')));

  let buffer = '';
  let failure: Error | null = null;
  let wake: () => void = () => {};
  socket.on('data', (chunk) => { buffer += String(chunk); wake(); });
  socket.on('error', (err) => { failure = err; wake(); });
  socket.on('close', () => { failure ??= new Error('E-posta sunucusu bağlantıyı kapattı.'); wake(); });

  /** Bir yanıtın son satırı `250 ` gibi boşlukla başlar; `250-` devam eder. */
  const reply = async (expected: number, step: string): Promise<void> => {
    for (;;) {
      const done = /^(\d{3}) .*\r?\n/m.exec(buffer);
      if (done) {
        buffer = buffer.slice(done.index + done[0].length);
        if (Number(done[1]) !== expected) throw new Error(`E-posta sunucusu ${step} adımında ${done[1]} döndü.`);
        return;
      }
      if (failure) throw failure;
      await new Promise<void>((resolve) => { wake = resolve; });
    }
  };
  const say = async (line: string, expected: number, step: string): Promise<void> => {
    socket.write(`${line}\r\n`);
    await reply(expected, step);
  };
  const b64 = (value: string): string => Buffer.from(value, 'utf8').toString('base64');

  try {
    await reply(220, 'bağlantı');
    await say('EHLO kontak', 250, 'EHLO');
    await say('AUTH LOGIN', 334, 'AUTH');
    await say(b64(config.user), 334, 'AUTH');
    await say(b64(config.pass), 235, 'AUTH');
    await say(`MAIL FROM:<${config.from}>`, 250, 'MAIL');
    await say(`RCPT TO:<${to}>`, 250, 'RCPT');
    await say('DATA', 354, 'DATA');
    const domain = config.from.split('@')[1];
    await say(
      [
        `From: Kontak <${config.from}>`,
        `To: <${to}>`,
        `Subject: =?UTF-8?B?${b64(subject)}?=`,
        `Date: ${new Date().toUTCString().replace('GMT', '+0000')}`,
        `Message-ID: <${crypto.randomUUID()}@${domain}>`,
        'MIME-Version: 1.0',
        'Content-Type: text/plain; charset=utf-8',
        'Content-Transfer-Encoding: base64',
        'Auto-Submitted: auto-generated',
        '',
        b64(text).replace(/.{76}/g, '$&\r\n'),
        '.',
      ].join('\r\n'),
      250,
      'gönderme',
    );
    socket.write('QUIT\r\n');
  } finally {
    socket.end();
    setTimeout(() => socket.destroy(), 1000).unref();
  }
}

/** Kayıt sırasında adresin sahibine giden tek ileti. */
export function verificationMail(code: string, minutes: number, language: 'tr' | 'en'): { subject: string; text: string } {
  return language === 'en'
    ? {
        subject: `${code} is your Kontak code`,
        text: `Your code to create a Kontak account: ${code}\n\nIt is valid for ${minutes} minutes.\n\nIf you did not ask for this, ignore this message. No account is created without the code. Do not give the code to anyone.\n`,
      }
    : {
        subject: `Kontak kodunuz: ${code}`,
        text: `Kontak hesabı açmak için kodunuz: ${code}\n\n${minutes} dakika geçerlidir.\n\nBunu siz istemediyseniz bir şey yapmanız gerekmez. Kod girilmeden hesap açılmaz. Kodu kimseye vermeyin.\n`,
      };
}
