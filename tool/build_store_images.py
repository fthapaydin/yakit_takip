"""Mağaza görsellerini üretir (magaza/gorsel). Ekranlar önce şununla çekilir:
STORE_SHOTS=<klasör> flutter test test/store_shots_test.dart
Sonra: python tool/build_store_images.py <klasör>   (Pillow ve Chrome gerekir)
"""
import base64, os, pathlib, shutil, subprocess, sys, tempfile
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / 'magaza' / 'gorsel'
SHOTS = pathlib.Path(sys.argv[1]).resolve()
CHROME = os.environ.get('CHROME', 'C:/Program Files/Google/Chrome/Application/chrome.exe')
PETROL, YELLOW, INK, LIGHT = '#0B4450', '#FFC21A', '#0C2429', '#E9EEEF'

LANGS = ('tr',)  # İngilizce mağaza sayfası açılınca 'en' eklenir
SCREENS = [  # dosya, zemin, Türkçe, İngilizce
    ('ozet', PETROL, 'Aracın kaça<br>mal oluyor?', 'What does your<br>car really cost?'),
    ('dolum', YELLOW, 'Fişi çek,<br>değerler yazılsın', 'Snap the receipt,<br>fill the form'),
    ('gecmis', LIGHT, 'Her dolumun<br>tüketimi belli', 'Consumption for<br>every fill-up'),
    ('bakim', PETROL, 'Muayene günü<br>kaçmasın', 'Never miss<br>a service date'),
    ('rapor', LIGHT, 'Para nereye<br>gitti, gör', 'See where<br>the money went'),
    ('filo', PETROL, 'Bütün araçlar<br>tek ekranda', 'All your vehicles<br>on one screen'),
    ('yil', YELLOW, 'Yılın özeti<br>tek kartta', 'Your year<br>on one card'),
]
TAGLINE = {
    'tr': 'Yakıt, gider ve bakım<br>tek defterde',
    'en': 'Fuel, costs and service<br>in one logbook',
}


def uri(path):
    kind = 'font/ttf' if path.suffix == '.ttf' else 'image/png'
    return f'data:{kind};base64,{base64.b64encode(path.read_bytes()).decode()}'


FONTS = ''.join(
    f"@font-face{{font-family:Inter;font-weight:{w};src:url({uri(ROOT / 'assets/fonts' / f'Inter-{n}.ttf')})}}"
    for w, n in ((500, 'Medium'), (700, 'Bold'), (800, 'ExtraBold')))
CSS = FONTS + '*{margin:0;box-sizing:border-box}body{font-family:Inter;overflow:hidden;position:relative}'


def render(html, width, height, target):
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        page = pathlib.Path(tmp) / 'p.html'
        shot = pathlib.Path(tmp) / 's.png'
        page.write_text(f'<!doctype html><meta charset=utf-8><style>{CSS}body{{width:{width}px;height:{height}px}}</style>{html}', 'utf8')
        subprocess.run([CHROME, '--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1',
                        f'--user-data-dir={tmp}/u', f'--window-size={width},{height + 200}', f'--screenshot={shot}', page.as_uri()],
                       check=True, capture_output=True, timeout=60)
        # Google saydamlık içermeyen 24 bit PNG ister
        Image.open(shot).convert('RGB').crop((0, 0, width, height)).save(target, optimize=True)


KNOB = f'''<svg viewBox="0 0 1024 1024" style="{{style}}"><g>
<rect x="488" y="100" width="48" height="77" fill="#B4D0D5"/><rect x="847" y="488" width="77" height="48" fill="#B4D0D5"/>
<rect x="738" y="224" width="76" height="47" fill="{YELLOW}" transform="rotate(-45 776 247.5)"/>
<circle cx="512" cy="512" r="278" fill="{YELLOW}"/>
<rect x="336" y="464" width="352" height="96" fill="#062E37" transform="rotate(-45 512 512)"/></g></svg>'''


def main():
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir(parents=True)
    icon = Image.open(ROOT / 'assets/brand/kontak_icon_1024.png').convert('RGBA').resize((512, 512), Image.LANCZOS)
    icon.save(OUT / 'simge_512.png', optimize=True)
    for lang in LANGS:
        render(f'''<style>body{{background:{PETROL}}}
.t{{position:absolute;left:72px;top:106px}}.n{{font-weight:800;font-size:112px;letter-spacing:-4px;color:#F1F6F6;line-height:1}}
.l{{font-weight:500;font-size:38px;line-height:1.3;color:#B4D0D5;margin-top:28px}}</style>
{KNOB.replace("{style}", "position:absolute;width:640px;height:640px;left:470px;top:-70px")}
<div class=t><div class=n>Kontak</div><div class=l>{TAGLINE[lang]}</div></div>''', 1024, 500, OUT / lang / 'kapak_1024x500.png')
        for i, (name, ground, tr, en) in enumerate(SCREENS, 1):
            ink = '#F1F6F6' if ground == PETROL else INK
            size = 'width:860px;border-radius:44px;top:470px' if name == 'yil' else 'width:780px;border-radius:44px;top:384px'
            render(f'''<style>body{{background:{ground}}}
h1{{position:absolute;left:0;right:0;top:92px;text-align:center;font-weight:800;font-size:92px;line-height:1.08;letter-spacing:-3px;color:{ink}}}
img{{position:absolute;left:50%;transform:translateX(-50%);{size};box-shadow:0 0 0 10px {"#062E37"},0 30px 70px rgba(6,30,37,.35)}}</style>
<h1>{tr if lang == "tr" else en}</h1><img src="{uri(SHOTS / lang / "telefon" / f"{name}.png")}">''', 1080, 1920, OUT / lang / 'telefon' / f'{i}_{name}.png')
        for i, name in enumerate(('ozet', 'gecmis', 'bakim', 'rapor'), 1):
            target = OUT / lang / 'tablet' / f'{i}_{name}.png'
            target.parent.mkdir(parents=True, exist_ok=True)
            Image.open(SHOTS / lang / 'tablet' / f'{name}.png').convert('RGB').save(target, optimize=True)


main()
