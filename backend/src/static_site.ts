import crypto from 'node:crypto';
import fs from 'node:fs';
import type http from 'node:http';
import path from 'node:path';
import zlib from 'node:zlib';

const MIME: Record<string, string> = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.txt': 'text/plain; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.gz': 'application/gzip',
};
const COMPRESSED = new Set(['.html', '.js', '.mjs', '.json', '.css', '.wasm', '.svg', '.ttf', '.otf']);

/** Uygulama yalnızca kendi dosyalarını yükler; `wasm-unsafe-eval` fiş okuyucu için gerekir. */
const CSP = [
  "default-src 'none'",
  "script-src 'self' 'wasm-unsafe-eval'",
  "style-src 'self'",
  "img-src 'self' data: blob:",
  "font-src 'self'",
  "connect-src 'self'",
  "worker-src 'self'",
  "manifest-src 'self'",
  "base-uri 'self'",
  "form-action 'none'",
  "frame-ancestors 'none'",
].join('; ');

interface CachedFile {
  mtimeMs: number;
  type: string;
  fixed: boolean;
  etag: string;
  body: Buffer;
  gzip: Buffer | null;
}

type Handler = (req: http.IncomingMessage, res: http.ServerResponse) => void;

/** Derlenmiş web uygulamasını sunar. Klasör yoksa başlangıçta hata verir. */
export function createStaticSite(rootDir: string): Handler {
  const root = fs.realpathSync(path.resolve(rootDir));
  if (!fs.existsSync(path.join(root, 'index.html'))) {
    throw new Error(`WEB_ROOT içinde index.html yok: ${root}`);
  }
  const cache = new Map<string, CachedFile>();

  function load(relative: string): CachedFile | null {
    const file = path.join(root, relative);
    let stat: fs.Stats;
    try {
      // Klasör dışına çıkan yol veya bağlantı
      const real = fs.realpathSync(file);
      if (real !== file || !real.startsWith(root + path.sep)) return null;
      stat = fs.statSync(real);
    } catch {
      return null;
    }
    if (!stat.isFile()) return null;
    const known = cache.get(file);
    if (known && known.mtimeMs === stat.mtimeMs) return known;

    const ext = path.extname(file).toLowerCase();
    const body = fs.readFileSync(file);
    const entry: CachedFile = {
      mtimeMs: stat.mtimeMs,
      type: MIME[ext] ?? 'application/octet-stream',
      fixed: relative.startsWith(`assets${path.sep}`),
      etag: `"${crypto.createHash('sha256').update(body).digest('base64url').slice(0, 22)}"`,
      body,
      gzip: COMPRESSED.has(ext) ? zlib.gzipSync(body) : null,
    };
    cache.set(file, entry);
    return entry;
  }

  function resolve(url: string): CachedFile | null {
    const parsed = URL.parse(url, 'http://localhost');
    if (!parsed) return null;
    let name: string;
    try {
      name = decodeURIComponent(parsed.pathname);
    } catch {
      return null;
    }
    const parts = name.split('/').filter(Boolean);
    if (parts.some((p) => p.startsWith('.') || /[\\\0:]/.test(p))) return null;
    if (parts.length === 0) return load('index.html');
    const relative = path.join(...parts);
    return load(relative) ?? (path.extname(relative) === '' ? load(`${relative}.html`) : null);
  }

  return (req, res) => {
    if (req.method !== 'GET' && req.method !== 'HEAD') {
      res.statusCode = 405;
      res.setHeader('Allow', 'GET, HEAD');
      res.end();
      return;
    }
    const file = resolve(req.url ?? '/');
    if (!file) {
      res.statusCode = 404;
      res.setHeader('Content-Type', 'text/plain; charset=utf-8');
      res.end('404');
      return;
    }
    res.setHeader('Content-Security-Policy', CSP);
    res.setHeader('Permissions-Policy', 'camera=(self), geolocation=(), microphone=()');
    res.setHeader('Cross-Origin-Opener-Policy', 'same-origin');
    res.setHeader('Cross-Origin-Resource-Policy', 'same-origin');
    res.setHeader('Content-Type', file.type);
    // assets/ altındaki adlar içerikten üretilir, hiç değişmez. Diğerlerini tarayıcı her seferinde sorar
    res.setHeader('Cache-Control', file.fixed ? 'public, max-age=31536000, immutable' : 'no-cache');
    res.setHeader('ETag', file.etag);
    res.setHeader('Vary', 'Accept-Encoding');
    if (req.headers['if-none-match'] === file.etag) {
      res.statusCode = 304;
      res.end();
      return;
    }
    const useGzip = file.gzip !== null && /\bgzip\b/.test(String(req.headers['accept-encoding'] ?? ''));
    const body = useGzip ? file.gzip! : file.body;
    if (useGzip) res.setHeader('Content-Encoding', 'gzip');
    res.setHeader('Content-Length', body.length);
    res.end(req.method === 'HEAD' ? undefined : body);
  };
}
