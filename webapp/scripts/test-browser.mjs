// Derlenmiş siteyi (`npm run build`) gerçek sunucu ve görünmez Chrome/Edge ile uçtan uca dener.
// Tarayıcı bulunamazsa CHROME=<yol>; ekran görüntüleri için SHOTS=<klasör>.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createApiServer } from '../../backend/src/app.ts';
import { openDatabase } from '../../backend/src/db.ts';
import { SAMPLE, seedSample } from './sample-data.mjs';

// İki bölüm ayrı sunucu ve ayrı tarayıcıyla yan yana çalışır: yeni hesap ve dolu hesap.
if (!process.env.PART) {
  const codes = await Promise.all(['yeni', 'dolu', ...(existsSync('pages') ? ['sayfa', 'eski'] : [])].map((PART) => new Promise((done) => spawn(process.execPath, ['--no-warnings', process.argv[1]], { stdio: 'inherit', env: { ...process.env, PART } }).once('exit', done))));
  process.exit(codes.some(Boolean) ? 1 : 0);
}

const web = join(dirname(fileURLToPath(import.meta.url)), '..');
const browserPath = [
  process.env.CHROME, 'C:/Program Files/Google/Chrome/Application/chrome.exe', 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  '/usr/bin/google-chrome', '/usr/bin/chromium', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
].find((p) => p && existsSync(p));
assert.ok(browserPath, 'Chrome veya Edge bulunamadı (CHROME=<yol>)');
const shots = process.env.SHOTS;
if (shots) mkdirSync(shots, { recursive: true });

const db = openDatabase(':memory:');
/** Yeni hesap bölümünde e-posta doğrulaması açıktır; posta yerine kod buraya düşer. */
const mails = [];
const sendCode = process.env.PART === 'yeni' ? async (email, code, language) => { mails.push({ email, code, language }); } : undefined;
const server = createApiServer({ db, jwtSecret: 't'.repeat(48), webRoot: join(web, 'dist'), sendCode });
await new Promise((done) => server.listen(0, '127.0.0.1', done));
/** PART=eski: sunucusuz sitenin 2020-2022 telefonundaki hâli; o tarayıcılarda olmayan işlevler silinir. */
/** PART=sayfa: aynı ekranlar sunucusuz deneme sitesinde (pages/), GitHub Pages gibi bir alt klasörde. */
const OLD = process.env.PART === 'eski';
const PAGES = OLD || process.env.PART === 'sayfa';
const TYPES = { html: 'text/html; charset=utf-8', js: 'text/javascript', css: 'text/css', json: 'application/json', png: 'image/png', xml: 'application/xml', ttf: 'font/ttf', woff: 'font/woff', svg: 'image/svg+xml', gz: 'application/octet-stream' };
const files = PAGES && createServer((req, res) => {
  const name = decodeURIComponent(new URL(req.url, 'http://x').pathname).replace(/^\/yakit_takip\//, '');
  const file = [name || 'index.html', `${name}.html`].map((n) => join(web, 'pages', n)).find((f) => /\.\w+$/.test(f) && existsSync(f));
  res.writeHead(file && req.url.startsWith('/yakit_takip/') ? 200 : 404, { 'Content-Type': TYPES[file?.split('.').at(-1)] ?? 'text/plain' });
  res.end(file ? readFileSync(file) : '');
});
if (files) await new Promise((done) => files.listen(0, '127.0.0.1', done));
const base = files ? `http://127.0.0.1:${files.address().port}/yakit_takip/` : `http://127.0.0.1:${server.address().port}`;

const profile = mkdtempSync(join(tmpdir(), 'kontak-test-'));
const chrome = spawn(browserPath, ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`, '--no-first-run', '--no-default-browser-check', '--lang=tr', 'about:blank'], { stdio: 'ignore' });
const sleep = (ms) => new Promise((done) => setTimeout(done, ms));
const portFile = join(profile, 'DevToolsActivePort');
for (let i = 0; i < 150 && !(existsSync(portFile) && readFileSync(portFile, 'utf8').includes('\n')); i++) await sleep(100);
const devtools = `http://127.0.0.1:${readFileSync(portFile, 'utf8').split('\n')[0]}`;

/** Sayfanın içinde çalışan yardımcılar: alanlar etiketinden, düğmeler yazısından bulunur. */
function helpers() {
  const scope = () => [...document.querySelectorAll('dialog[open]')].at(-1) ?? document;
  const text = (e) => (e.getAttribute('aria-label') ?? e.textContent).replace(/\s+/g, ' ').trim();
  window.$t = {
    scope,
    input(label) {
      const l = [...scope().querySelectorAll('label')].find((e) => text(e).startsWith(label));
      return l && (l.control ?? l.querySelector('input'));
    },
    button(name) {
      const all = [...scope().querySelectorAll('button, a')].filter((e) => !e.disabled);
      return all.find((e) => text(e) === name) ?? all.find((e) => text(e).startsWith(name));
    },
    fill(label, value) {
      const e = this.input(label);
      const proto = e.tagName === 'SELECT' ? HTMLSelectElement : HTMLInputElement;
      Object.getOwnPropertyDescriptor(proto.prototype, 'value').set.call(e, value);
      e.dispatchEvent(new Event(e.tagName === 'SELECT' ? 'change' : 'input', { bubbles: true }));
    },
    seen: (part) => document.body.textContent.includes(part),
  };
}

/** Eski tarayıcının bilmediği işlevler ve seçiciler (iOS 14-16, Chrome 87-113). */
function becomeOld() {
  for (const [from, names] of [
    [Array.prototype, ['at', 'findLast', 'findLastIndex', 'toSorted', 'toReversed', 'toSpliced', 'with']], [String.prototype, ['at']], [Object.getPrototypeOf(Uint8Array.prototype), ['at', 'findLast', 'toSorted']],
    [Map, ['groupBy']], [Object, ['groupBy', 'hasOwn']], [Promise, ['withResolvers', 'try']], [window, ['structuredClone']], [AbortSignal, ['timeout', 'any']], [Crypto.prototype, ['randomUUID']],
    [HTMLElement.prototype, ['showPopover', 'hidePopover', 'togglePopover', 'popover']], [HTMLDialogElement.prototype, ['showModal', 'show', 'close']],
  ]) for (const name of names) delete from[name];
  for (const [proto, names] of [[Element.prototype, ['matches', 'closest', 'querySelector', 'querySelectorAll']], [Document.prototype, ['querySelector', 'querySelectorAll']]]) for (const name of names) {
    const real = proto[name];
    proto[name] = function (s) { if (/:(popover-open|modal|has\(|user-)/.test(s)) throw new DOMException(`'${s}' is not a valid selector.`, 'SyntaxError'); return real.call(this, s); };
  }
}

async function openTab() {
  const target = await (await fetch(`${devtools}/json/new?about:blank`, { method: 'PUT' })).json();
  const ws = new WebSocket(target.webSocketDebuggerUrl);
  await new Promise((done) => { ws.onopen = done; });
  const waiting = new Map();
  const tab = { errors: [], responses: [] };
  let next = 0;
  ws.onmessage = ({ data }) => {
    const m = JSON.parse(data);
    if (m.id) { waiting.get(m.id)(m); waiting.delete(m.id); return; }
    if (m.method === 'Runtime.exceptionThrown') tab.errors.push(m.params.exceptionDetails.exception?.description ?? m.params.exceptionDetails.text);
    if (m.method === 'Runtime.consoleAPICalled' && ['error', 'warning'].includes(m.params.type)) tab.errors.push(m.params.args.map((a) => a.value ?? a.description).join(' '));
    // CSP ihlali buraya düşer; beklenen 4xx yanıtları ayrı sayılır
    if (m.method === 'Log.entryAdded' && m.params.entry.level === 'error' && m.params.entry.source !== 'network') tab.errors.push(m.params.entry.text);
    if (m.method === 'Network.responseReceived') tab.responses.push(m.params.response);
    if (m.method === 'Network.requestWillBeSent') (tab.requests ??= []).push(m.params.request);
  };
  tab.send = (method, params = {}) => new Promise((done, fail) => {
    const id = ++next;
    waiting.set(id, (m) => (m.error ? fail(new Error(`${method}: ${m.error.message}`)) : done(m.result)));
    ws.send(JSON.stringify({ id, method, params }));
  });
  tab.run = async (code) => {
    const r = await tab.send('Runtime.evaluate', { expression: code, awaitPromise: true, returnByValue: true });
    if (r.exceptionDetails) throw new Error(`${code}\n${r.exceptionDetails.exception?.description}`);
    return r.result.value;
  };
  tab.until = async (code, label = code) => {
    for (let i = 0; i < 60; i++) { if (await tab.run(`!!(${code})`)) return; await sleep(50); }
    const page = await tab.run('($t.scope().innerText ?? document.body.innerText).slice(0, 600)');
    throw new Error(`Beklenen olmadı: ${label}\nEkranda: ${page}`);
  };
  tab.sees = (part) => tab.until(`$t.seen(${JSON.stringify(part)})`, part);
  tab.click = async (name) => { await tab.until(`$t.button(${JSON.stringify(name)})`, `düğme ${name}`); await tab.run(`$t.button(${JSON.stringify(name)}).click()`); };
  tab.fill = async (label, value) => { await tab.until(`$t.input(${JSON.stringify(label)})`, `alan ${label}`); await tab.run(`$t.fill(${JSON.stringify(label)}, ${JSON.stringify(value)})`); };
  tab.closed = () => tab.until(`!document.querySelector('dialog[open]')`, 'pencere kapanır');
  tab.route = (hash) => tab.run(`location.hash = '/${hash}'`);
  tab.size = (width, height = 900) => tab.send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: false });
  tab.shot = async (name) => {
    if (!shots) return;
    await tab.send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-reduced-motion', value: 'reduce' }, { name: 'prefers-color-scheme', value: name.includes('koyu') ? 'dark' : 'light' }] });
    await sleep(120);
    const { cssContentSize } = await tab.send('Page.getLayoutMetrics');
    const { data } = await tab.send('Page.captureScreenshot', { captureBeyondViewport: true, clip: { x: 0, y: 0, width: cssContentSize.width, height: cssContentSize.height, scale: 1 } });
    writeFileSync(join(shots, `${name}.png`), Buffer.from(data, 'base64'));
    await tab.send('Emulation.setEmulatedMedia', { features: [] });
  };
  for (const domain of ['Page', 'Runtime', 'Log', 'Network']) await tab.send(`${domain}.enable`);
  if (OLD) await tab.send('Page.addScriptToEvaluateOnNewDocument', { source: `(${becomeOld})()` });
  await tab.send('Page.addScriptToEvaluateOnNewDocument', { source: `(${helpers})()` });
  await tab.send('Emulation.setLocaleOverride', { locale: 'tr-TR' }).catch(() => {});
  tab.goto = async (url) => { await tab.send('Page.navigate', { url }); await tab.until(`document.querySelector('.landing, .shell')`, 'sayfa'); };
  return tab;
}

let failed = 0;
async function step(name, run) {
  try { await run(); console.log(`✔ ${name}`); } catch (e) { failed++; console.log(`✖ ${name}\n  ${e.message}`); }
}
const count = (table) => Number(db.prepare(`SELECT COUNT(*) AS n FROM ${table}`).get().n);
const PASSWORD = 'Guclu!Sifre2026';

const fuelInto = async (a, km) => {
  await a.click('Yakıt ekle');
  await a.fill('Sayaç', km); await a.fill('Miktar', '40'); await a.fill('Birim fiyat', '45');
  await a.click('Kaydet');
};
const cleanConsole = async (a) => {
  await step('konsolda hata, dışarıya istek ve sunucu hatası yok', async () => {
    assert.deepEqual(a.errors, []);
    assert.deepEqual([...new Set(a.requests.map((r) => r.url).filter((u) => !u.startsWith(base) && !/^(blob|data):/.test(u)))], []);
    assert.deepEqual(a.responses.filter((r) => r.status >= 500).map((r) => r.url), []);
  });
};

const main = async () => {
  const a = await openTab();
  await a.goto(base);

  await step('karşılama: taşma yok, bölüm araları spec sınırında', async () => {
    for (const language of ['EN', 'TR']) {
      await a.click(language);
      for (const width of [1440, 1024, 910, 768, 375, 320]) {
        await a.size(width);
        await sleep(80);
        const r = await a.run(`(() => {
          const pads = [...document.querySelectorAll('.landing > section, .landing > .footer')].flatMap((s) => { const c = getComputedStyle(s); return [parseFloat(c.paddingTop), parseFloat(c.paddingBottom), parseFloat(c.marginTop), parseFloat(c.marginBottom)]; });
          const wide = [...document.querySelectorAll('.landing *')].filter((e) => e.getClientRects().length && !e.closest('.dial') && e.getBoundingClientRect().right > innerWidth + 1).map((e) => e.className || e.tagName);
          return { over: document.documentElement.scrollWidth - innerWidth, pad: Math.max(...pads), wide };
        })()`);
        const { cssContentSize } = await a.send('Page.getLayoutMetrics');
        assert.ok(cssContentSize.width <= width, `${language} ${width}: sayfa ${cssContentSize.width}px`);
        assert.ok(r.over <= 0, `${language} ${width}: ${r.over}px taşma ${r.wide}`);
        assert.ok(r.pad <= (width >= 900 ? 48 : 36), `${language} ${width}: boşluk ${r.pad}`);
        if ([1440, 768, 375].includes(width)) await a.shot(`karsilama-${language}-${width}`);
      }
    }
    await a.size(1440);
  });

  await step('sorular: biri açılınca diğeri kapanır, açık olan kapatılır', async () => {
    const open = () => a.run(`[...document.querySelectorAll('.faq details')].map((d) => d.open ? 1 : 0).join('')`);
    const press = async (i) => { await a.run(`document.querySelectorAll('.faq summary')[${i}].click()`); await sleep(60); };
    assert.equal(await open(), '00000000');
    await press(0); assert.equal(await open(), '10000000');
    await press(3); assert.equal(await open(), '00010000');
    await press(3); assert.equal(await open(), '00000000');
  });

  await step('sayaç açılışta döner, dolum eklenince bütün sayfa değişir', async () => {
    await a.goto(`${base}/?a=0`);
    assert.ok(await a.run(`document.querySelectorAll('.roll').length === 6 && document.getAnimations().some((x) => x.effect.target?.className === 'roll')`), 'sayaç dönüyor');
    /** Tamburların durduğu yerde görünen rakamlar. */
    const reading = () => a.run(`[...document.querySelectorAll('.rolling .cell')].map((c) => { const y = c.getBoundingClientRect(); return [...c.querySelectorAll('i')].find((i) => Math.abs(i.getBoundingClientRect().top - y.top) < 2)?.textContent; }).join('')`);
    if (shots) { await sleep(500); writeFileSync(join(shots, 'acilis.png'), Buffer.from((await a.send('Page.captureScreenshot')).data, 'base64')); }
    const settled = () => a.until(`!document.getAnimations().some((x) => x.effect.target?.className === 'roll')`, 'sayaç durur');
    await settled();
    assert.equal(await reading(), '046820');
    const km = [];
    for (let i = 0; i < 4; i++) { await a.click('Örneğe dolum ekle'); await settled(); km.push(await reading()); }
    assert.deepEqual(km, ['047510', '048230', '048890', '049640']);
    assert.ok((await a.run(`document.querySelector('.browser').textContent`)).includes('49.640'));
    await a.click('Örneği başa al'); await settled();
    assert.equal(await reading(), '046820');
  });

  await step('örnek ekranlar ve yol hesabı', async () => {
    for (const name of ['Geçmiş', 'Bakım', 'Rapor', 'Garaj', 'Özet']) {
      await a.run(`[...document.querySelectorAll('.side button')].find((b) => b.textContent === '${name}').click()`);
      await sleep(60);
      assert.equal(await a.run(`document.querySelector('.dock [aria-pressed=true]').textContent`), name);
      const text = await a.run(`document.querySelector('.stage').innerText`);
      assert.ok(text.length > 80 && !/NaN|undefined|null/.test(text), name);
    }
    assert.ok(!/NaN|undefined|null|Infinity/.test(await a.run('document.body.innerText')));
    await a.fill('Mesafe', '100'); await a.fill('Tüketim', '5'); await a.fill('Birim fiyat', '40');
    await a.until(`document.querySelector('output').innerText.includes('200,00')`, 'yol 200 ₺');
    await a.fill('Mesafe', '');
    await a.sees('Üç değeri de yazın.');
  });

  await step('alt bilgide iletişim adresi var, sayfa bağlantıları çalışır', async () => {
    assert.equal(await a.run(`document.querySelector('.footer .mail').href`), 'mailto:fatalsoft.inc@gmail.com');
    assert.ok(await a.run(`!!document.querySelector('.landing a[href="#/kayit"]') && document.querySelector('.bar-get').href.includes('id=fatalsoft.yakittakip')`), 'hesap ve mağaza bağlantısı');
    assert.ok(await a.run(`[...document.querySelectorAll('.landing a[href^="#"]')].filter((l) => !l.getAttribute('href').startsWith('#/')).every((l) => document.querySelector(l.getAttribute('href')))`), 'kırık bağlantı');
    assert.deepEqual(await a.run(`Promise.all(['/gizlilik', '/privacy', '/robots.txt'].map((u) => fetch(u).then((r) => r.status)))`), [200, 200, 200]);
  });

  await step('koyu tema okunur', async () => {
    await a.send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-color-scheme', value: 'dark' }] });
    await sleep(100);
    await a.shot('karsilama-koyu');
    await a.send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-color-scheme', value: 'light' }] });
  });

  await step('hesap açma: eksik ve zayıf bilgi sunucuya gitmez', async () => {
    await a.route('kayit');
    await a.click('Hesap oluştur');
    await a.until(`document.querySelectorAll('dialog .field.bad').length >= 3`, 'alan uyarıları');
    await a.fill('Ad soyad', 'Deneme Hesap'); await a.fill('E-posta', 'deneme@ornek.com');
    await a.fill('Şifre', '12345678'); await a.fill('Şifre (tekrar)', '12345678');
    await a.click('Hesap oluştur');
    await sleep(150);
    assert.equal(count('users'), 0);
    await a.fill('Şifre', PASSWORD); await a.fill('Şifre (tekrar)', PASSWORD);
    await a.click('Hesap oluştur');
    await a.sees('deneme@ornek.com adresine 6 haneli');
    await a.shot('dogrulama');
    assert.deepEqual([count('users'), mails.length, mails[0].email, mails[0].language], [0, 1, 'deneme@ornek.com', 'tr'], 'kod girilene kadar hesap yok');
    await a.click('Doğrula');
    await a.sees('6 haneyi yazın.');
    await a.fill('Kod', mails[0].code === '000000' ? '111111' : '000000'); await a.click('Doğrula');
    await a.sees('Kod hatalı.');
    assert.equal(count('users'), 0);
    await a.click('Kodu yeniden gönder');
    await a.sees('bir dakika bekleyin');
    await a.fill('Kod', mails[0].code); await a.click('Doğrula');
    await a.sees('Kurtarma anahtarı');
    await a.click('Yazdım');
    assert.equal(await a.run('document.cookie'), '', 'oturum çerezi betikten okunamaz');
    assert.ok(!(await a.run('JSON.stringify(localStorage)')).includes('ey'), 'jeton tarayıcı belleğinde durmaz');
  });

  await step('araç: eksik bilgi kaydedilmez, HTML yazı olarak görünür, çift tıklama tek kayıt', async () => {
    await a.click('Araç ekle');
    await a.click('Motosiklet');
    await a.until(`$t.button('Benzin').getAttribute('aria-pressed') === 'true'`);
    await a.click('Otomobil');
    await a.click('Kaydet');
    await a.until(`document.querySelectorAll('dialog .field.bad').length === 3`);
    await a.fill('Plaka', '34 abc 123'); await a.fill('Marka, model', '<img src=x onerror=window.pwned=1>'); await a.fill('Sayaç', '40000'); await a.fill('Depo', '2000');
    await a.click('Kaydet');
    await a.sees('Depo kapasitesi 2 ile 1.500 L');
    assert.equal(count('vehicles'), 0);
    await a.fill('Depo', '50'); await a.fill('Aylık bütçe', '2000');
    await a.run(`(() => { const b = $t.button('Kaydet'); b.click(); b.click(); b.form.requestSubmit(); })()`);
    await a.closed();
    await a.sees('<img src=x');
    assert.equal(await a.run('window.pwned ?? 0'), 0);
    assert.equal(count('vehicles'), 1);
  });

  const addFuel = (km) => fuelInto(a, km);
  await step('yakıt: eklenir, geri giden kilometre reddedilir', async () => {
    await addFuel('40500');
    await a.closed();
    await a.sees('40.500');
    await a.sees('Aylık bütçenin %90 kadarı harcandı');
    await a.sees('200,00 ₺ kaldı');
    await addFuel('40100');
    await sleep(200);
    assert.equal(count('fuel_entries'), 1);
    assert.ok(await a.run(`!!document.querySelector('dialog[open]')`), 'form açık kalır');
    await a.click('Geri');
    await a.closed();
  });

  await step('gider ve hatırlatıcı: eklenir, silinir', async () => {
    await a.route('bakim');
    await a.click('Muayene');
    await a.click('Kaydet');
    await a.closed();
    assert.equal(count('service_reminders'), 1);
    await a.click('Giderler');
    await a.click('Gider ekle');
    await a.fill('Tutar', '0');
    await a.click('Kaydet');
    await sleep(200);
    assert.equal(count('vehicle_expenses'), 0);
    await a.fill('Tutar', '900');
    await a.click('Kaydet');
    await a.closed();
    assert.equal(count('vehicle_expenses'), 1);
    await a.run(`document.querySelector('.expand > button').click()`);
    await a.click('Sil');
    await a.sees('Geri alınamaz');
    await a.click('Sil');
    await a.closed();
    await a.sees('Gider yok');
    assert.equal(count('vehicle_expenses'), 0);
  });

  await step('her sayfa dar ve geniş ekranda taşmadan açılır', async () => {
    for (const width of [1280, 375]) {
      await a.size(width);
      for (const hash of ['', 'gecmis', 'bakim', 'rapor', 'garaj']) {
        await a.route(hash);
        await sleep(120);
        const wide = await a.run(`document.documentElement.scrollWidth <= innerWidth ? '' : [...document.querySelectorAll('body *')].filter((e) => e.getBoundingClientRect().right > innerWidth + 1).map((e) => e.className || e.tagName).join(' ')`);
        assert.equal(wide, '', `${hash} ${width} taşıyor`);
        const text = await a.run(`document.querySelector('main').innerText`);
        assert.ok(text.length > 20 && !/NaN|undefined|Infinity/.test(text), `${hash}: ${text}`);
        await a.shot(`uygulama-${hash || 'ozet'}-${width}`);
      }
    }
  });

  await step('fotoğraf olmayan dosya reddedilir', async () => {
    await a.route('');
    await a.click('Yakıt ekle');
    await a.run(`(() => {
      const input = document.querySelector('dialog input[type=file]');
      const files = new DataTransfer();
      files.items.add(new File(['<script>alert(1)</script>'], 'fis.jpg', { type: 'image/jpeg' }));
      input.files = files.files;
      input.dispatchEvent(new Event('change', { bubbles: true }));
    })()`);
    await a.sees('Bu dosya fotoğraf değil');
    await a.click('Geri');
    await a.closed();
  });

  const signIn = async (password = PASSWORD) => {
    await a.route('giris');
    await a.fill('E-posta', 'deneme@ornek.com'); await a.fill('Şifre', password);
    await a.click('Giriş yap');
  };
  await step('ikinci sekme: çıkış iki sekmeyi de kapatır', async () => {
    const b = await openTab();
    await b.goto(base);
    await b.until(`document.querySelector('.shell')`, 'ikinci sekmede oturum açık');
    await a.route('garaj');
    await a.click('Çıkış yap');
    await a.sees('Kayıtlarınız silinmez.');
    await a.click('Çıkış yap');
    await a.until(`document.querySelector('.landing')`);
    await b.until(`document.querySelector('.landing')`, 'ikinci sekme de çıkar');
    assert.ok(!(await b.run('document.body.innerText')).includes('40.500'));
    assert.deepEqual(b.errors, []);
  });

  await step('yanlış şifre girişi açmaz, doğru şifre açar', async () => {
    await signIn('Yanlis!Sifre1');
    await a.until(`document.querySelector('dialog [role=alert]')`, 'uyarı');
    await a.fill('Şifre', PASSWORD);
    await a.click('Giriş yap');
    await a.until(`document.querySelector('.shell')`);
  });

  await step('30 dakika işlem olmazsa oturum kapanır, çerez de düşer', async () => {
    await a.run(`(() => { const now = Date.now; Date.now = () => now() + 31 * 60_000; document.dispatchEvent(new Event('visibilitychange')); })()`);
    await a.until(`document.querySelector('.landing')`);
    await a.sees('oturum kapatıldı');
    await sleep(150);
    assert.equal(await a.run(`fetch('/api/v1/auth/me', { headers: { 'X-Kontak-Client': 'web' } }).then((r) => r.status)`), 401);
  });

  await step('tarayıcı 30 dakikadan sonra açılırsa eski oturum sürmez', async () => {
    await a.goto(`${base}/?a=1`);
    await signIn();
    await a.until(`document.querySelector('.shell')`);
    await a.run(`localStorage.setItem('kontak.active', String(Date.now() - 31 * 60_000))`);
    await a.goto(`${base}/?a=2`);
    await a.until(`document.querySelector('.landing')`);
  });

  await step('hesap silinince kayıt kalmaz', async () => {
    await signIn();
    await a.until(`document.querySelector('.shell')`);
    await a.route('garaj');
    await a.click('Hesabı sil');
    await a.fill('Şifre', PASSWORD);
    await a.run(`document.querySelector('dialog[open] button[type=submit]').click()`);
    await a.until(`document.querySelector('.landing')`);
    for (const t of ['users', 'vehicles', 'fuel_entries', 'service_reminders']) assert.equal(count(t), 0, t);
  });

  await cleanConsole(a);
};

const filled = async () => {
  const a = await openTab();
  const addFuel = (km) => fuelInto(a, km);
  if (!PAGES) await seedSample(base, db);
  await a.goto(base);
  if (PAGES && !OLD) await step('yayınlanan sayfa: mağaza bağlantısı, taşma, arama bilgisi, hata sayfası', async () => {
    for (const language of ['EN', 'TR']) {
      await a.click(language);
      for (const width of [1280, 768, 390, 320]) {
        await a.size(width);
        await sleep(80);
        assert.ok(await a.run('document.documentElement.scrollWidth <= innerWidth'), `${language} ${width}: taşma`);
        const cut = await a.run(`[...document.querySelectorAll('.bar a, .bar button, .calls > *, .closing a')].filter((e) => { const r = e.getBoundingClientRect(); return r.width && (r.left < 0 || r.right > innerWidth); }).map((e) => e.textContent)`);
        assert.deepEqual(cut, [], `${language} ${width}: ekran dışında`);
        if (language === 'TR') await a.shot(`site-${width}`);
      }
    }
    await a.size(1280);
    const links = await a.run(`[...document.querySelectorAll('.landing a')].map((l) => l.getAttribute('href'))`);
    assert.ok(links.filter((l) => l.startsWith('https://play.google.com/store/apps/details?id=fatalsoft.yakittakip')).length >= 4);
    assert.ok(!links.some((l) => /kayit|sifre/.test(l)), 'denemede hesap açılmaz');
    assert.ok(await a.run(`[...document.querySelectorAll('.landing a[href^="#"]')].filter((l) => !l.getAttribute('href').startsWith('#/')).every((l) => document.querySelector(l.getAttribute('href')))`), 'kırık bağlantı');
    await a.run(`document.querySelector('.closing img').scrollIntoView()`);
    await a.until(`((i) => i.complete && i.naturalWidth > 0)(document.querySelector('.closing img'))`, 'QR görünür');
    await sleep(300);
    if (shots) writeFileSync(join(shots, 'site-kapanis.png'), Buffer.from((await a.send('Page.captureScreenshot')).data, 'base64'));
    assert.ok(await a.run(`document.fonts.ready.then(() => document.fonts.check('700 20px Inter', 'ğüşıöç₺'))`), 'yazı tipi');
    assert.equal(await a.run(`document.querySelector('meta[name=robots]')?.content ?? 'açık'`), 'açık');
    assert.equal(await a.run(`JSON.parse(document.querySelector('script[type="application/ld+json"]').textContent)['@type']`), 'SoftwareApplication');
    assert.deepEqual(await a.run(`Promise.all(['sitemap.xml', '404.html', 'gizlilik.html', 'privacy.html', 'web/share.png'].map((u) => fetch(u).then((r) => r.status)))`), [200, 200, 200, 200, 200]);
    await a.run('scrollTo(0, 0)');
    await a.click('Örnek hesapla dene');
    await a.sees('Deneme sürümü');
  });
  await step('dolu hesap: bütün ekranlar iki dilde, her genişlikte taşmaz', async () => {
    await a.route('giris');
    await a.fill('E-posta', SAMPLE.email); await a.fill('Şifre', SAMPLE.password);
    await a.click('Giriş yap');
    await a.until(`document.querySelector('.cockpit .rolling')`);
    await a.sees('Yaklaşan işler');
    const tab = (i) => a.run(`document.querySelectorAll('.tabs.page button')[${i}]?.click()`);
    const screens = [['', 0], ['gecmis', 0], ['bakim', 0], ['bakim', 1], ['rapor', 0], ['rapor', 1], ['rapor', 2], ['garaj', 0]];
    for (const language of ['English', 'Türkçe']) {
      await a.route('garaj'); await a.click(language);
      for (const [hash, i] of screens) {
        await a.route(hash); await sleep(60); await tab(i);
        for (const width of [1440, 1000, 900, 375, 320]) {
          await a.size(width); await sleep(40);
          const wide = await a.run(`document.documentElement.scrollWidth <= innerWidth ? '' : [...document.querySelectorAll('main *')].filter((e) => e.getBoundingClientRect().right > innerWidth + 1).map((e) => e.className.baseVal ?? (e.className || e.tagName)).join(' ')`);
          assert.equal(wide, '', `${language} ${hash}/${i} ${width} taşıyor`);
          assert.ok(!/NaN|undefined|Infinity|\{0\}/.test(await a.run(`document.querySelector('main').innerText`)), `${language} ${hash}/${i}`);
          if (language === 'Türkçe' ? width !== 1000 && width !== 320 : width === 320) await a.shot(`dolu-${hash || 'ozet'}${i}-${width}${language === 'English' ? '-en' : ''}`);
        }
        if (language === 'Türkçe') { await a.size(1440); await a.shot(`dolu-${hash || 'ozet'}${i}-koyu`); }
      }
    }
    await a.size(1280);
    await a.route('');
    await a.click('Araç seç'); await a.click('Tüm filo');
    await a.sees('3 araç');
    await a.shot('dolu-filo-1280'); await a.size(375); await a.shot('dolu-filo-375'); await a.size(1440);
  });
  await step('yıl özeti görseli: 1080×1350, plaka yok', async () => {
    await a.route('rapor');
    await a.run(`(() => { const make = URL.createObjectURL; URL.createObjectURL = (b) => { window.lastFile = b; return make.call(URL, b); }; })()`);
    await a.click('Görsel al');
    await a.sees('Görsel indirildi.');
    assert.deepEqual(await a.run(`createImageBitmap(window.lastFile).then((b) => [b.width, b.height])`), [1080, 1350]);
    assert.ok(!(await a.run(`document.querySelector('.year-top').parentElement.innerText`)).includes('34 ABC'));
    if (shots) writeFileSync(join(shots, 'yil-gorseli.png'), Buffer.from(await a.run(`new Promise((done) => { const r = new FileReader(); r.onload = () => done(r.result.split(',')[1]); r.readAsDataURL(window.lastFile); })`), 'base64'));
    await a.route('');
  });


  await step('dolum eklenince özetteki sayaç yeni kilometreye döner', async () => {
    await a.click('Araç seç'); await a.run(`[...document.querySelectorAll('dialog .line')].find((b) => b.textContent.includes('35 EGE 90')).click()`);
    await a.closed();
    const before = Number((await a.run(`document.querySelector('.rolling').getAttribute('aria-label')`)).replace(/\D/g, ''));
    await addFuel(String(before + 400));
    await a.closed();
    await a.until(`document.querySelector('.rolling').getAttribute('aria-label').replace(/\\D/g, '') === '${before + 400}'`, 'sayaç güncel');
    await a.click('Gider ekle');
    await a.sees('Kategori');
    await a.click('Geri');
    await a.closed();
  });

  if (PAGES) await step('sunucusuz site: kayıt yenilemede durur, hiçbir istek dışarı çıkmaz', async () => {
    const km = await a.run(`document.querySelector('.rolling').getAttribute('aria-label')`);
    await a.goto(`${base}?a=1`);
    await a.until(`document.querySelector('.cockpit .rolling')`);
    await a.click('Araç seç'); await a.run(`[...document.querySelectorAll('dialog .line')].find((b) => b.textContent.includes('35 EGE 90')).click()`);
    await a.closed();
    await a.until(`document.querySelector('.rolling').getAttribute('aria-label') === ${JSON.stringify(km)}`, 'kayıt duruyor');
    assert.deepEqual(a.requests.map((r) => r.url).filter((u) => u.includes('/api/') || (!u.startsWith(base) && !/^(blob|data):/.test(u))), []);
    await a.route('garaj');
    await a.click('Çıkış yap');
    await a.until(`!document.querySelector('.tabs.page, .cockpit')`);
  });

  await cleanConsole(a);
  if (OLD) await step('açılamayan sayfa boş kalmaz, nedenini yazar; derleme eski yazımda', async () => {
    const b = await openTab();
    await b.send('Network.setBlockedURLs', { urls: ['*core.js'] });
    await b.send('Page.navigate', { url: base });
    await b.until(`document.querySelector('#boot.failed button')`, 'açıklama');
    await b.sees('core.js');
    await b.size(375, 812); await b.shot('eski-acilamadi');
    await b.send('Network.setBlockedURLs', { urls: [] });
    await b.goto(`${base}?b=1`); await b.shot('eski-karsilama');
    await b.route('giris'); await b.until(`document.querySelector('dialog.plain')`); await b.sees('Deneme sürümü'); await b.shot('eski-giris');
    for (const js of readdirSync(join(web, 'pages', 'assets')).filter((f) => f.endsWith('.js'))) assert.ok(!/\?\?=|\|\|=|&&=/.test(readFileSync(join(web, 'pages', 'assets', js), 'utf8')), js);
  });
};

const stop = setTimeout(() => { console.log('✖ süre doldu'); chrome.kill(); process.exit(1); }, 150_000);
try { await (process.env.PART !== 'yeni' ? filled() : main()); } catch (e) { failed++; console.log(`✖ ${e.stack}`); }
clearTimeout(stop);
const gone = new Promise((done) => chrome.once('exit', done));
chrome.kill();
await gone;
server.closeAllConnections();
server.close();
if (files) { files.closeAllConnections(); files.close(); }
db.close();
// Windows'ta Chrome'un alt süreçleri klasörü bir süre daha tutabilir; sonuç bundan etkilenmez
try { rmSync(profile, { recursive: true, force: true, maxRetries: 10, retryDelay: 200 }); } catch { console.log(`Geçici klasör silinemedi: ${profile}`); }
console.log(`${process.env.PART} hesap: ${failed ? `${failed} adım kaldı` : 'hepsi geçti'}`);
process.exit(failed ? 1 : 0);
