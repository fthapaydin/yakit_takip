import crypto from 'node:crypto';
import { createApiServer } from './app.ts';
import { openDatabase } from './db.ts';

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
const server = createApiServer({ db, jwtSecret: resolveJwtSecret() });

server.listen(port, () => {
  console.log(`Yakıt Takip Güvenli API çalışıyor: http://localhost:${port}/api/v1/health`);
});
