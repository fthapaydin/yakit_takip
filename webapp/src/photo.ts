import { core, tr, UserError, type Language } from './core';

/** Fotoğraf okuma, gizleme ve PDF; ilk gerektiğinde yüklenir. */
interface MediaBridge {
  readLines(lines: string, minimumKm: number): string;
  maskPhoto(jpeg: Uint8Array, width: number, height: number, lines: string): Uint8Array | null;
  buildPdf(regular: Uint8Array, bold: Uint8Array, payload: string): Promise<{ bytes: Uint8Array; fileName: string }>;
}
declare global {
  interface Window {
    kontakMedia?: MediaBridge;
    kontakReadPhoto?: (bytes: Uint8Array) => Promise<{ jpeg: Uint8Array; width: number; height: number; lines: string }>;
  }
}
export interface PhotoReading {
  candidates: { km: number; reliable: boolean }[]; liters: number | null; unitPrice: number | null;
  totalCost: number | null; station: string | null; computedTotal: boolean; isInvoice: boolean;
  inconsistent: boolean; currency: string | null; gallons: number | null;
}
export interface Photo { base64: string; url: string }

const scripts = new Map<string, Promise<void>>();
function load(src: string): Promise<void> {
  let pending = scripts.get(src);
  if (!pending) {
    pending = new Promise<void>((done, fail) => {
      const el = document.createElement('script');
      el.src = src;
      el.onload = () => done();
      el.onerror = () => { scripts.delete(src); el.remove(); fail(new UserError(tr('Sunucuya ulaşılamadı. Bağlantınızı kontrol edin.'))); };
      document.head.append(el);
    });
    scripts.set(src, pending);
  }
  return pending;
}

/** Deneme sitesi başka bir sayfanın içinde açılınca (claude.ai) dosya indirilemez ve fiş okuyucu yoktur. */
function refuseWhenEmbedded(): void {
  if (import.meta.env.MODE === 'pages' && window.self !== window.top) throw new UserError(tr('Bu deneme adresinde çalışmaz.'));
}

const MAX_FILE = 25 * 1024 * 1024;
const MAX_SAVED = 1024 * 1024;

function base64(bytes: Uint8Array): string {
  let text = '';
  for (let i = 0; i < bytes.length; i += 0x8000) text += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(text);
}

/** Çekim anı, dosyanın başındaki EXIF bilgisinden. */
function takenAt(bytes: Uint8Array): string | null {
  const head = new TextDecoder('latin1').decode(bytes.subarray(0, 65536));
  const m = /(20\d{2}):(0[1-9]|1[0-2]):([0-2]\d|3[01]) ([01]\d|2[0-3]):([0-5]\d):([0-5]\d)/.exec(head);
  if (!m) return null;
  const [y, mo, d, h, mi, s] = m.slice(1).map(Number);
  return new Date(y, mo - 1, d, h, mi, s).toISOString();
}

/** Uzantı değiştirilebilir; dosyanın türü ilk baytlarından anlaşılır (JPEG, PNG, WebP, HEIC). */
export function isPhoto(bytes: Uint8Array): boolean {
  const text = String.fromCharCode(...bytes.subarray(0, 12));
  return text.startsWith('\xff\xd8\xff') || text.startsWith('\x89PNG\r\n') || (text.startsWith('RIFF') && text.endsWith('WEBP')) || /^.{4}ftyp(heic|heix|mif1|msf1|avif)/s.test(text);
}

/**
 * Fotoğraf bu tarayıcıda okunur ve gizlenir. Sunucuya yalnızca gizlenmiş hali
 * gider; gizlenemezse `photo` null olur ve hiçbir şey gönderilmez.
 */
export async function readPhoto(file: File, minimumKm: number | null): Promise<{ reading: PhotoReading; photo: Photo | null; capturedAt: string | null }> {
  refuseWhenEmbedded();
  if (file.size > MAX_FILE) throw new UserError(tr('Fotoğraf çok büyük.'));
  const original = new Uint8Array(await file.arrayBuffer());
  if (!isPhoto(original)) throw new UserError(tr('Bu dosya fotoğraf değil. JPEG veya PNG seçin.'));
  await Promise.all([load(`${import.meta.env.BASE_URL}ocr/reader.js`), load(`${import.meta.env.BASE_URL}core/media.js`)]);
  const scan = await window.kontakReadPhoto!(original);
  const media = window.kontakMedia!;
  const reading = JSON.parse(media.readLines(scan.lines, minimumKm ?? -1)).ok as PhotoReading;
  let photo: Photo | null = null;
  try {
    const masked = media.maskPhoto(scan.jpeg, scan.width, scan.height, scan.lines);
    if (masked && masked.length <= MAX_SAVED) {
      const text = base64(masked);
      photo = { base64: text, url: `data:image/jpeg;base64,${text}` };
    }
  } catch { /* gizlenemeyen fotoğraf saklanmaz */ }
  return { reading, photo, capturedAt: takenAt(original) };
}

export function download(fileName: string, content: BlobPart, type: string): void {
  refuseWhenEmbedded();
  const url = URL.createObjectURL(new Blob([content], { type }));
  const a = document.createElement('a');
  a.href = url; a.download = fileName;
  a.click();
  setTimeout(() => URL.revokeObjectURL(url), 10_000);
}

const font = async (name: string) => new Uint8Array(await (await fetch(`${import.meta.env.BASE_URL}fonts/${name}.ttf`)).arrayBuffer());
export async function downloadPdf(payload: object, language: Language): Promise<void> {
  if (core<{ empty: boolean }>('report', payload).empty) throw new UserError(tr('Bu dönemde kayıt yok.'));
  const [regular, bold] = await Promise.all([font('PTSans-Regular'), font('PTSans-Bold'), load(`${import.meta.env.BASE_URL}core/media.js`)]);
  const pdf = await window.kontakMedia!.buildPdf(regular, bold, JSON.stringify({ ...payload, language }));
  download(pdf.fileName, pdf.bytes as BlobPart, 'application/pdf');
}
