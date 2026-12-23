// Mobil uygulamayla ortak Dart kurallarını tarayıcı için derler (Flutter SDK gerekir).
import { execFileSync } from 'node:child_process';
import { cpSync, mkdirSync, rmSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const web = join(dirname(fileURLToPath(import.meta.url)), '..');
const out = join(web, 'public', 'core');
const fonts = join(web, 'public', 'fonts');
mkdirSync(out, { recursive: true });
mkdirSync(fonts, { recursive: true });

for (const name of ['core', 'media']) {
  execFileSync(
    'dart',
    ['compile', 'js', '-O2', '--csp', '--no-source-maps', '-o', join(out, `${name}.js`), join(web, 'core', `${name}.dart`)],
    { stdio: 'inherit', shell: process.platform === 'win32' },
  );
  rmSync(join(out, `${name}.js.deps`), { force: true });
}
for (const f of ['Inter-Regular', 'Inter-Medium', 'Inter-SemiBold', 'Inter-Bold', 'Inter-ExtraBold', 'PTSans-Regular', 'PTSans-Bold']) {
  cpSync(join(web, '..', 'assets', 'fonts', `${f}.ttf`), join(fonts, `${f}.ttf`));
}
