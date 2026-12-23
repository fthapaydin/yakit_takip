import crypto from 'node:crypto';
import path from 'node:path';
import { CODE_MINUTES, createApiServer } from './app.ts';
import { scheduleBackups } from './backup.ts';
import { openDatabase } from './db.ts';
import { mailConfigFromEnv, sendMail, verificationMail } from './mailer.ts';

const isProduction = process.env.NODE_ENV === 'production';
const port = Number(process.env.PORT ?? 4000);
const dbPath = process.env.DB_PATH ?? './data/yakit_takip.db';

function resolveJwtSecret(): string {
  const raw = process.env.JWT_SECRET?.trim();
  const weak = !raw || Buffer.byteLength(raw) < 32 || raw.includes('change-this');
  if (weak && isProduction) {
    console.error(
      'JWT_SECRET eksik veya zayıf (en az 32 bayt rastgele değer olmalı). Üretimde sunucu başlatılmadı.\n' +
        "Üretmek için: node -e \"console.log(require('crypto').randomBytes(48).toString('base64url'))\"",
    );
    process.exit(1);
  }
  if (weak) {
    console.warn('[uyarı] Geliştirme modu: geçici JWT_SECRET üretildi; yeniden başlatmada oturumlar kapanır.');
    return crypto.randomBytes(48).toString('base64url');
  }
  return raw;
}

const db = openDatabase(dbPath);
const mail = mailConfigFromEnv(process.env);
if (!mail) console.warn('[uyarı] SMTP_* ayarları yok: hesaplar e-posta doğrulaması olmadan açılır.');
const server = createApiServer({
  db,
  jwtSecret: resolveJwtSecret(),
  sendCode: mail
    ? async (email, code, language) => {
        const { subject, text } = verificationMail(code, CODE_MINUTES, language);
        await sendMail(mail, email, subject, text);
      }
    : undefined,
});

const keep = Number(process.env.BACKUP_KEEP ?? 14);
if (!Number.isInteger(keep) || keep < 0 || keep > 3650) throw new Error('BACKUP_KEEP 0 ile 3650 arasında olmalıdır.');
if (keep > 0) {
  scheduleBackups({ db, dir: process.env.BACKUP_DIR?.trim() || path.join(path.dirname(dbPath), 'yedek'), keep });
} else {
  console.warn('[uyarı] BACKUP_KEEP=0: otomatik yedek kapalı.');
}

server.listen(port, () => {
  console.log(`Yakıt Takip Güvenli API çalışıyor: http://localhost:${port}/api/v1/health`);
});
