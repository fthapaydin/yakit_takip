import fs from 'node:fs';
import path from 'node:path';
import { backup, DatabaseSync } from 'node:sqlite';

const NAME_RE = /^kontak-(\d{4}-\d{2}-\d{2})\.db$/;
const HOUR = 3_600_000;

export interface BackupOptions {
  db: DatabaseSync;
  dir: string;
  /** Saklanan günlük yedek sayısı. */
  keep: number;
}

/** Dosya açılıyor, bozuk değil ve Kontak veritabanı mı? */
export function checkBackup(file: string): void {
  const db = new DatabaseSync(file, { readOnly: true });
  try {
    const { quick_check: result } = db.prepare('PRAGMA quick_check').get() as { quick_check: string };
    if (result !== 'ok') throw new Error(`Yedek bozuk: ${result}`);
    db.prepare('SELECT COUNT(*) FROM users').get();
  } finally {
    db.close();
  }
}

export function listBackups(dir: string): string[] {
  if (!fs.existsSync(dir)) return [];
  return fs.readdirSync(dir).filter((name) => NAME_RE.test(name)).sort();
}

/** Çalışan sunucuyu durdurmadan yedek alır. Denetimden geçmeyen dosya eskilerin yerine geçmez. */
export async function takeBackup({ db, dir, keep }: BackupOptions, now = new Date()): Promise<string> {
  fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
  const file = path.join(dir, `kontak-${now.toISOString().slice(0, 10)}.db`);
  const partial = `${file}.tmp`;
  fs.rmSync(partial, { force: true });
  try {
    await backup(db, partial);
    // Tek dosya olsun: günlük (WAL) dosyaları kopyayla birlikte taşınmaz
    const copy = new DatabaseSync(partial);
    copy.exec('PRAGMA journal_mode = DELETE');
    copy.close();
    checkBackup(partial);
    fs.chmodSync(partial, 0o600);
    fs.renameSync(partial, file);
  } finally {
    for (const rest of [partial, `${partial}-wal`, `${partial}-shm`]) fs.rmSync(rest, { force: true });
  }
  // Yalnızca kendi adlandırdığı dosyaları siler
  for (const old of listBackups(dir).slice(0, -keep)) fs.rmSync(path.join(dir, old), { force: true });
  return file;
}

/** Günde bir yedek. Sunucu kapalı kaldıysa açılınca alınır. */
export function scheduleBackups(options: BackupOptions, log: (message: string) => void = console.log): () => void {
  let busy = false;
  const run = async (): Promise<void> => {
    const today = `kontak-${new Date().toISOString().slice(0, 10)}.db`;
    if (busy || listBackups(options.dir).includes(today)) return;
    busy = true;
    try {
      log(`Yedek alındı: ${await takeBackup(options)}`);
    } catch (err) {
      console.error('[yedek] alınamadı, bir saat sonra yeniden denenecek', err);
    } finally {
      busy = false;
    }
  };
  void run();
  const timer = setInterval(() => void run(), HOUR);
  timer.unref();
  return () => clearInterval(timer);
}

/** Sunucu kapalıyken çağrılır. Yerine geçtiği veritabanını silmez, yanına ayırır. */
export function restoreBackup(file: string, dbPath: string, now = new Date()): string | null {
  checkBackup(file);
  let kept: string | null = null;
  if (fs.existsSync(dbPath)) {
    // Son işlemler WAL dosyasındadır: önce ana dosyaya işlenir, kilit varsa sunucu açıktır
    const current = new DatabaseSync(dbPath);
    try {
      current.exec('PRAGMA locking_mode = EXCLUSIVE; BEGIN EXCLUSIVE; COMMIT; PRAGMA journal_mode = DELETE;');
    } catch {
      throw new Error('Veritabanı kullanımda. Önce sunucuyu durdurun.');
    } finally {
      current.close();
    }
    kept = `${dbPath}.onceki-${now.toISOString().replace(/[:.]/g, '-')}`;
    fs.renameSync(dbPath, kept);
  }
  fs.mkdirSync(path.dirname(dbPath), { recursive: true });
  fs.copyFileSync(file, dbPath);
  return kept;
}
