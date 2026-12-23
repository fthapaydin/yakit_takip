// Telefonun kural testlerini web derleyicisiyle JS'e çevirip çalıştırır (Flutter SDK gerekir).
import { execFileSync } from 'node:child_process';
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const web = join(dirname(fileURLToPath(import.meta.url)), '..');
const root = join(web, '..');
const out = join(root, '.dart_tool', 'kontak_rules');
mkdirSync(out, { recursive: true });

// Dosya, veritabanı veya telefon eklentisi kullanan testlerin karşılığı vitest ve tarayıcı testindedir
const native = /dart:io|dart:ui|package:(flutter\/|sqflite|yakit_takip\/data\/)/;
const files = ['core', 'domain']
  .flatMap((dir) => readdirSync(join(root, 'test', dir)).map((f) => join(root, 'test', dir, f)))
  .filter((f) => f.endsWith('_test.dart') && !native.test(readFileSync(f, 'utf8')));

const config = JSON.parse(readFileSync(join(root, '.dart_tool', 'package_config.json'), 'utf8'));
for (const p of config.packages) if (p.rootUri.startsWith('.')) p.rootUri = new URL(p.rootUri, pathToFileURL(join(root, '.dart_tool', 'x'))).href;
Object.assign(config.packages.find((p) => p.name === 'flutter_test'), { rootUri: pathToFileURL(join(web, 'core', 'test_shim')).href });
writeFileSync(join(out, 'packages.json'), JSON.stringify(config));
writeFileSync(join(out, 'main.dart'), `import 'package:flutter_test/flutter_test.dart' as t;
${files.map((f, i) => `import '${pathToFileURL(f).href}' as s${i};`).join('\n')}
Future<void> main() async {
${files.map((_, i) => `  t.group('', s${i}.main);`).join('\n')}
  await t.runAll();
}
`);
execFileSync('dart', ['compile', 'js', '-O1', '--no-source-maps', `--packages=${join(out, 'packages.json')}`, '-o', join(out, 'main.js'), join(out, 'main.dart')],
  { stdio: ['ignore', 'ignore', 'inherit'], shell: process.platform === 'win32' });
console.log(files.map((f) => f.slice(root.length + 1)).join('\n'));
globalThis.self = globalThis;
await import(pathToFileURL(join(out, 'main.js')).href);
