import crypto from 'node:crypto';
import { createApiServer } from './app.ts';
import { openDatabase } from './db.ts';

const port = Number(process.env.PORT ?? 4000);
const dbPath = process.env.DB_PATH ?? './data/yakit_takip.db';
const jwtSecret =
  process.env.JWT_SECRET ?? crypto.randomBytes(48).toString('base64url');

const db = openDatabase(dbPath);
const server = createApiServer({ db, jwtSecret });

server.listen(port, () => {
  console.log(`Yakıt Takip Güvenli API çalışıyor: http://localhost:${port}/api/v1/health`);
});
