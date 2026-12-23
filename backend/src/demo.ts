import fs from 'node:fs';
import type http from 'node:http';
import { createApiServer } from './app.ts';
import { openDatabase } from './db.ts';

const DAY = 86_400;
/** Herkes aynı örnek hesabı kullanır: hesabı değiştiren veya yeni kişi bilgisi toplayan uçlar kapalıdır. */
const CLOSED = new Set([
  'POST /api/v1/auth/register',
  'POST /api/v1/auth/verify-email',
  'POST /api/v1/auth/resend-code',
  'POST /api/v1/auth/forgot-password',
  'POST /api/v1/auth/change-password',
  'DELETE /api/v1/account',
]);

/** Örnek kayıtların hangi an üretildiği `user_version` içinde durur. */
export function saveSnapshot(db: ReturnType<typeof openDatabase>, file: string, now = Date.now()): void {
  db.exec(`PRAGMA user_version = ${Math.floor(now / 1000)}`);
  db.prepare('VACUUM INTO ?').run(file);
}

/** Tarihleri tam gün olarak ileri alır ki "6 gün kaldı" haftalar sonra da öyle görünsün. */
export function openSnapshot(file: string, now = Date.now()): ReturnType<typeof openDatabase> {
  const db = openDatabase(file);
  const { user_version: madeAt } = db.prepare('PRAGMA user_version').get() as { user_version: number };
  const days = Math.floor((now / 1000 - madeAt) / DAY);
  if (days <= 0) return db;
  const tables = db.prepare("SELECT name FROM sqlite_master WHERE type = 'table'").all() as Array<{ name: string }>;
  db.exec('BEGIN');
  for (const { name: table } of tables) {
    const columns = db.prepare(`PRAGMA table_info(${table})`).all() as Array<{ name: string; type: string }>;
    for (const { name, type } of columns) {
      if (type !== 'TEXT' || !/(_at|_date)$/.test(name)) continue;
      db.exec(`UPDATE ${table} SET ${name} = strftime('%Y-%m-%dT%H:%M:%fZ', ${name}, '+${days} days') WHERE ${name} IS NOT NULL`);
    }
  }
  db.exec(`PRAGMA user_version = ${madeAt + days * DAY}`);
  db.exec('COMMIT');
  return db;
}

/**
 * Arkadaşa göstermek için: kalıcı diski olmayan sunucuda (Vercel) örnek hesapla çalışır.
 * Her kopya aynı hazır kayıtlarla açılır; sonradan eklenenler sunucu uyuyunca silinir.
 */
export function createDemoHandler(options: { snapshot: string; workFile: string; jwtSecret: string }): http.RequestListener {
  if (Buffer.byteLength(options.jwtSecret) < 32) throw new Error('JWT_SECRET en az 32 bayt olmalıdır.');
  fs.copyFileSync(options.snapshot, options.workFile);
  const server = createApiServer({
    db: openSnapshot(options.workFile),
    jwtSecret: options.jwtSecret,
    allowedOrigins: '',
    trustedProxies: 1,
    imageQuotaBytes: 20 * 1024 * 1024,
  });
  return (req, res) => {
    const path = URL.parse(req.url ?? '/', 'http://localhost')?.pathname.replace(/\/+$/, '');
    if (CLOSED.has(`${req.method} ${path}`)) {
      req.resume();
      res.writeHead(403, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' });
      res.end(JSON.stringify({ error: 'Örnek hesapta bu işlem kapalı.' }));
      return;
    }
    server.emit('request', req, res);
  };
}
