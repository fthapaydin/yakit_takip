// `npm run demo`: derlenmiş siteyi örnek hesapla açar. Kayıtlar bellektedir, kapanınca silinir.
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createApiServer } from '../../backend/src/app.ts';
import { openDatabase } from '../../backend/src/db.ts';
import { SAMPLE, seedSample } from './sample-data.mjs';

const port = Number(process.env.PORT ?? 4320);
const db = openDatabase(':memory:');
const server = createApiServer({ db, jwtSecret: crypto.randomUUID().repeat(2), webRoot: join(dirname(fileURLToPath(import.meta.url)), '..', 'dist') });
server.listen(port, '127.0.0.1', async () => {
  await seedSample(`http://127.0.0.1:${port}`, db);
  console.log(`http://localhost:${port}  ${SAMPLE.email}  ${SAMPLE.password}`);
});
