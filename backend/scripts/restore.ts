// npm run restore            -> yedekleri listeler
// npm run restore -- <dosya>  -> o yedeğe döner (önce sunucuyu durdurun)
import path from 'node:path';
import { listBackups, restoreBackup } from '../src/backup.ts';

const dbPath = process.env.DB_PATH ?? './data/yakit_takip.db';
const dir = process.env.BACKUP_DIR?.trim() || path.join(path.dirname(dbPath), 'yedek');
const name = process.argv[2];
if (!name) {
  console.log(listBackups(dir).join('\n') || `Yedek yok: ${dir}`);
} else {
  try {
    const kept = restoreBackup(name.includes('/') || name.includes('\\') ? name : path.join(dir, name), dbPath);
    console.log(`Geri yüklendi: ${dbPath}${kept ? `\nÖnceki veritabanı: ${kept}` : ''}`);
  } catch (err) {
    console.error(err instanceof Error ? err.message : err);
    process.exitCode = 1;
  }
}
