// `npm run demo:build`: derlenmiş siteyi örnek hesapla Vercel'e hazır paketler (.vercel/output, Build Output API v3).
import { randomBytes } from 'node:crypto';
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { rolldown } from 'rolldown';
import { createApiServer } from '../../backend/src/app.ts';
import { openDatabase } from '../../backend/src/db.ts';
import { saveSnapshot } from '../../backend/src/demo.ts';
import { SITE_HEADERS } from '../../backend/src/static_site.ts';
import { SAMPLE, seedSample } from './sample-data.mjs';

const web = join(dirname(fileURLToPath(import.meta.url)), '..');
const dist = join(web, 'dist');
const out = join(web, '.vercel', 'output');
const fn = join(out, 'functions', 'api.func');
if (!existsSync(join(dist, 'index.html'))) throw new Error('Önce `npm run build` çalıştırın.');
// Yalnızca çıktı silinir; yanındaki project.json Vercel bağlantısıdır
rmSync(out, { recursive: true, force: true });
mkdirSync(fn, { recursive: true });

cpSync(dist, join(out, 'static'), { recursive: true });
const page = readFileSync(join(dist, 'index.html'), 'utf8');
const meta = `<meta name="kontak-demo" content="${SAMPLE.email} ${SAMPLE.password}">`;
writeFileSync(join(out, 'static', 'index.html'), page.replace('</title>', `</title>\n  ${meta}`));

const db = openDatabase(':memory:');
const server = createApiServer({ db, jwtSecret: randomBytes(48).toString('base64url'), trustedProxies: 0 });
await new Promise((done) => server.listen(0, '127.0.0.1', done));
await seedSample(`http://127.0.0.1:${server.address().port}`, db);
server.closeAllConnections();
server.close();
saveSnapshot(db, join(fn, 'sample.db'));
db.close();

const bundle = await rolldown({ input: join(web, '..', 'backend', 'src', 'demo.ts'), platform: 'node' });
await bundle.write({ file: join(fn, 'demo.mjs'), format: 'esm' });
writeFileSync(join(fn, 'index.mjs'), `import { createDemoHandler } from './demo.mjs';
export default createDemoHandler({ snapshot: new URL('./sample.db', import.meta.url), workFile: '/tmp/kontak-demo.db', jwtSecret: process.env.JWT_SECRET ?? '' });
`);
const json = (file, value) => writeFileSync(file, JSON.stringify(value, null, 2));
json(join(fn, '.vc-config.json'), {
  runtime: 'nodejs24.x', handler: 'index.mjs', launcherType: 'Nodejs', shouldAddHelpers: false, maxDuration: 15,
  // Bütün kopyalar aynı oturumu tanısın diye pakete yazılır; her paketlemede yenilenir
  environment: { NODE_ENV: 'production', JWT_SECRET: randomBytes(48).toString('base64url') },
});
json(join(out, 'config.json'), {
  version: 3,
  routes: [
    { src: '/api(?:/.*)?', dest: '/api' },
    { src: '/.*', headers: { ...SITE_HEADERS, 'X-Robots-Tag': 'noindex' }, continue: true },
    { src: '/assets/.*', headers: { 'Cache-Control': 'public, max-age=31536000, immutable' }, continue: true },
    { src: '/(gizlilik|privacy)', dest: '/$1.html' },
    { handle: 'filesystem' },
  ],
});
console.log(`Hazır: ${out}\nYüklemek için: npx vercel deploy --prebuilt --prod --yes --project kontak-demo`);
