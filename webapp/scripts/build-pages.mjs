// `npm run pages:build`: örnek hesaplı, sunucusuz deneme sitesi (pages/). Her statik barındırıcıda ve alt klasörde çalışır.
import { randomBytes } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { cpSync, existsSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createApiServer } from '../../backend/src/app.ts';
import { openDatabase } from '../../backend/src/db.ts';
import { SITE_HEADERS } from '../../backend/src/static_site.ts';
import { SAMPLE, seedSample } from './sample-data.mjs';

const web = join(dirname(fileURLToPath(import.meta.url)), '..');
const out = join(web, 'pages');
if (!existsSync(join(web, 'public', 'core', 'core.js'))) throw new Error('Önce `npm run build` çalıştırın.');
execFileSync(process.execPath, [join(web, 'node_modules', 'vite', 'bin', 'vite.js'), 'build', '--mode', 'pages', '--base', './', '--outDir', out, '--emptyOutDir'], { cwd: web, stdio: 'inherit' });

const db = openDatabase(':memory:');
const server = createApiServer({ db, jwtSecret: randomBytes(48).toString('base64url'), trustedProxies: 0 });
await new Promise((done) => server.listen(0, '127.0.0.1', done));
const base = `http://127.0.0.1:${server.address().port}`;
await seedSample(base, db);
const call = async (path, token, body) => (await fetch(`${base}/api/v1${path}`, { method: body ? 'POST' : 'GET', headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) }, body: body && JSON.stringify(body) })).json();
const { user, token } = await call('/auth/login', null, { email: SAMPLE.email, password: SAMPLE.password });
const lists = await Promise.all(['vehicles', 'drivers', 'fuel-entries?limit=500', 'expenses?limit=500', 'reminders?limit=500'].map((p) => call(`/${p}`, token)));
const [{ vehicles }, { drivers }, { entries: fuel }, { expenses }, { reminders }] = lists;
const glovebox = (await Promise.all(vehicles.map((v) => call(`/vehicles/${v.id}/glovebox`, token)))).map((r) => r.glovebox).filter(Boolean);
server.closeAllConnections();
server.close();
db.close();
const bare = (rows) => rows.map(({ driver_name, ...row }) => row);
const tables = Object.fromEntries(Object.entries({ vehicles, drivers, fuel, expenses, reminders, glovebox }).map(([k, rows]) => [k, bare(rows)]));
writeFileSync(join(out, 'sample.json'), JSON.stringify({ madeAt: Date.now(), user, password: SAMPLE.password, tables }));

// Statik barındırıcı başlık gönderemez: sayfa kuralları (CSP) sayfanın içinde durur
const csp = SITE_HEADERS['Content-Security-Policy'].split('; ').filter((r) => !r.startsWith('frame-ancestors')).join('; ');
const metas = [
  `<meta http-equiv="Content-Security-Policy" content="${csp}">`,
  '<meta name="robots" content="noindex">',
  '<meta name="referrer" content="no-referrer">',
  `<meta name="kontak-demo" content="${SAMPLE.email} ${SAMPLE.password}">`,
].join('\n  ');
const page = join(out, 'index.html');
writeFileSync(page, readFileSync(page, 'utf8').replace('<meta charset="UTF-8">', `<meta charset="UTF-8">\n  ${metas}`));
writeFileSync(join(out, '.nojekyll'), '');

// embed/: başka bir sayfanın içinde (claude.ai) açılan kopya. Orada kuralları (CSP) barındıran koyar, fiş okuyucu dosyaları kabul edilmez
const embed = join(web, 'embed');
rmSync(embed, { recursive: true, force: true });
cpSync(out, embed, { recursive: true, filter: (from) => !/[\\/]ocr$|\.nojekyll$|robots\.txt$/.test(from) });
writeFileSync(join(embed, 'index.html'), readFileSync(page, 'utf8').replace(`${metas.split('\n')[0]}\n`, '')
  .replace('</title>', '</title>\n  <meta name="claude:search" content="Kontak, a Turkish vehicle fuel and expense log. A working demo with sample cars: sign in with the prefilled sample account, add fill-ups and expenses, see consumption, cost per km, reminders, budget and yearly summary. Fuel tracker, car logbook, yakıt takip.">'));
console.log(`Hazır: ${out} ve ${embed}`);
