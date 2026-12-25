"""Web sayfasının küçültülmüş yazı tipleri ve paylaşım görseli (webapp/public/web).
python tool/build_web_assets.py   (fontTools, Pillow ve Chrome gerekir)
"""
import base64, os, pathlib, subprocess, tempfile
from fontTools import subset
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / 'webapp' / 'public' / 'web'
CHROME = os.environ.get('CHROME', 'C:/Program Files/Google/Chrome/Application/chrome.exe')
OUT.mkdir(parents=True, exist_ok=True)

# Latin, Türkçe ve Avrupa harfleri, noktalama, para birimleri, oklar, eksi
RANGES = 'U+0020-007E,U+00A0-017F,U+0218-021B,U+2010-2015,U+2018-201E,U+2020-2022,U+2026,U+2030,U+2039-203A,U+2060,U+202F,U+20A0-20BF,U+2190-2193,U+2212,U+2248,U+2264-2265'
for name in ('Regular', 'SemiBold', 'Bold'):
    target = OUT / f'Inter-{name}.woff'
    subset.main([str(ROOT / 'assets/fonts' / f'Inter-{name}.ttf'), f'--unicodes={RANGES}', '--flavor=woff',
                 '--layout-features=kern,liga,calt,ccmp,locl,mark,mkmk,tnum,case', f'--output-file={target}'])
    print(target.name, target.stat().st_size)

uri = lambda p, kind: f'data:{kind};base64,{base64.b64encode(p.read_bytes()).decode()}'
faces = ''.join(f"@font-face{{font-family:Inter;font-weight:{w};src:url({uri(ROOT / 'assets/fonts' / f'Inter-{n}.ttf', 'font/ttf')})}}" for w, n in ((500, 'Medium'), (800, 'ExtraBold')))
shot = uri(ROOT / 'magaza/gorsel/tr/telefon/1_ozet.png', 'image/png')
page = f'''<!doctype html><meta charset=utf-8><style>{faces}*{{margin:0;box-sizing:border-box}}
body{{width:1200px;height:630px;overflow:hidden;position:relative;background:#0B4450;font-family:Inter;color:#F1F6F6}}
.t{{position:absolute;left:76px;top:120px;width:640px}}.b{{display:flex;align-items:center;gap:18px;font-weight:800;font-size:44px;letter-spacing:-1.5px}}.b img{{width:72px;border-radius:16px}}
h1{{margin-top:44px;font-weight:800;font-size:76px;line-height:1.05;letter-spacing:-3px}}p{{margin-top:26px;font-weight:500;font-size:31px;line-height:1.35;color:#B4D0D5}}
.s{{position:absolute;right:64px;top:54px;width:372px;height:700px;border-radius:34px;background:url({shot}) 50% 100%/500px auto;box-shadow:0 30px 70px rgba(2,21,26,.5)}}</style>
<div class=t><div class=b><img src="{uri(ROOT / 'webapp/public/icons/Icon-192.png', 'image/png')}">Kontak</div><h1>Araç yakıt ve<br>gider takibi</h1><p>Tüketim, kilometre maliyeti,<br>bakım ve muayene tek yerde.</p></div><div class=s></div>'''
with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
    src, png = pathlib.Path(tmp) / 'p.html', pathlib.Path(tmp) / 's.png'
    src.write_text(page, 'utf8')
    subprocess.run([CHROME, '--headless=new', '--disable-gpu', '--hide-scrollbars', f'--user-data-dir={tmp}/u', '--window-size=1200,830', f'--screenshot={png}', src.as_uri()], check=True, capture_output=True, timeout=60)
    Image.open(png).convert('RGB').crop((0, 0, 1200, 630)).save(OUT / 'share.png', optimize=True)
