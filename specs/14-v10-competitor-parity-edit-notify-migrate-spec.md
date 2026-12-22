# 14 — V10 Rakip Paritesi: Düzenleme, Bildirim, Uygulamalar Arası Geçiş

Durum: UYGULANDI (V10). Kaynak: Google Play TR `yakıt takip` araması (22.12.2026),
açıklamalar ve son kullanıcı yorumları incelenen 11 uygulama: Drivvo, Fuelio, Fueliz,
Autofolio, Fuel Manager, Fulldepo, Yakıt ve Bakım Takip, Yakıt Pilot, Yakıt Kulübü,
Yakıt 4.0, yakıt ofisi.

## 1. Rakip özellik matrisi (özet)

| Özellik | Rakiplerde | Kontak (V9 öncesi) |
|---|---|---|
| Yakıt + tüketim + km maliyeti | Hepsi | Var |
| Bakım/vergi/sigorta giderleri | Drivvo, Fueliz, Autofolio, Fuelio, Hik | Var |
| KM/tarih bazlı hatırlatıcı | Drivvo, Fueliz, Fuelio, Autofolio | Var, **bildirim yok** (yalnız ana ekran) |
| Kaydı düzenleme | Kullanıcıların en sık şikâyeti (Drivvo, Fulldepo, Hik) | Yakıt: var. **Masraf ve araç: yok** |
| Geçmiş tarihli gider | Hepsi | **Yok** (gider hep "şimdi") |
| Başka uygulamadan geçiş (Fuelio/Drivvo CSV) | Drivvo, Autofolio | Açıklama iddia ediyor ama **Fuelio formatı çalışmıyor** (4. sütun "Full" = 0/1 fiyat sanılıyor) |
| Yedekleme/geri yükleme | Fuelio, Hik (Drive), Fuel Manager | JSON dışa aktarım var, **geri yükleme yok** |
| Yakın istasyon fiyatı | Drivvo (topluluk), Fulldepo (il) | Var (V7) |
| Filo, sürücü, PDF rapor | Drivvo (ücretli web) | Var (V6/V8) |
| Gelir takibi (taksi/kurye) | Drivvo | Yok → backlog |
| Aylık bütçe uyarısı | Fuel Manager | Yok → backlog |
| Kaçırılan dolum işareti | Fuelio ("Missed") | Yok → backlog |
| GPS yolculuk kaydı | Drivvo (ücretli) | Yok → kapsam dışı (pil/KVKK) |
| Ana ekran widget'ı | Fuelio, Fuel Manager | Yok → backlog |

Yorumlardan çıkan diğer dersler: büyük iller listede üstte olmalı (Yakıt Pilot); hesap
zorunluluğu ve reklam en sık düşük puan sebebi (Fueliz/Autofolio "hesap yok" ile öne
çıkıyor; bizde yerel mod zaten hesapsız veri tutuyor).

## 2. V10 kapsamı

### V10-01 Kayıt düzenleme ve uzak mod paritesi
- Araç düzenleme: filo ekranında araç kartında "Düzenle". Ad, plaka, yakıt türü, başlangıç
  KM, depo. Başlangıç KM ilk yakıt kaydının KM'sinden büyük olamaz.
- Masraf düzenleme: masraf satırına dokunmak düzenleme formunu açar. Kategori, başlık,
  tutar, KM, not, **tarih** (geçmişe 10 yıl, geleceğe izin yok).
- Gider ekleme formu ayrı widget'a taşınır (controller dispose + çift gönderim kilidi).
- Uzak (sunucu) modda şu işlemler yalnız yerel DB'ye yazıyordu, sunucuya gitmiyordu —
  düzeltilir: araç güncelle (`PUT /vehicles/:id`), araç sil (`DELETE /vehicles/:id`),
  hatırlatıcı tamamla/ilerlet (`PUT /reminders/:id`). Yeni: `PUT /expenses/:id`.
- Tekrarlı hatırlatıcıda ay taşması (31 Ocak + 1 ay = 3 Mart) ayın son gününe kırpılır.

### V10-02 Hatırlatıcı bildirimleri (yerel)
- Tarihli hatırlatıcılar için cihazda yerel bildirim: hedef tarihten 7 gün önce ve hedef
  gün, saat 09:00 (Europe/Istanbul). Sunucuya hiçbir şey gitmez.
- KM hatırlatıcıları zamanlanamaz; yakıt kaydı sonrası kalan ≤ 500 km veya gecikmiş ise
  bir kez anlık bildirim.
- Hatırlatıcı eklenince/tamamlanınca/silinince ve oturum açılınca zamanlamalar yeniden
  kurulur (idempotent: önce hepsi iptal). Çıkışta tümü iptal edilir.
- Android 13+ `POST_NOTIFICATIONS` izni ilk hatırlatıcı eklenirken istenir. Exact alarm
  izni **istenmez** (inexact zamanlama yeterli).
- Bildirim metni plaka içermez (kilit ekranı gizliliği): "Aracınız için: TÜVTÜRK Muayene
  — 7 gün kaldı".

### V10-03 Uygulamalar arası geçiş ve yedek
- CSV içe aktarma başlık eşlemeli olur: başlık satırı varsa sütunlar ada göre bulunur
  (Tarih/Date/Data, KM/Odo/Odometer, Litre/Fuel (litres)/Volume, Birim fiyat/VolumePrice,
  Tutar/Total/Price (optional), Dolu/Full, İstasyon/Station/City). Fuelio dışa aktarımındaki
  `## Vehicle` / `## Log` / `## Costs` bölümlerinden yalnız Log okunur. Başlık yoksa eski
  sabit sıra (Tarih;KM;Litre;Birim;Tutar;İstasyon) geçerlidir.
- Birim fiyat yoksa `tutar / litre`; tutar yoksa `litre × birim`. "Full" 0 ise kısmi dolum.
- CSV ve yedek dosyası cihazdan dosya seçici ile alınır (yapıştırma alanı korunur).
  Dosya üst sınırı 5 MB, satır sınırı 20.000.
- Tam yedek geri yükleme (`schemaVersion` 2): aynı plakalı araç varsa ona birleştirir
  (aynı KM'deki yakıt kaydı atlanır), yoksa yeni araç oluşturur. Masraf/hatırlatıcılar
  eklenir. Kimlikler yeniden üretilir; dosyadaki `ownerId` yok sayılır. Fotoğraf yolları
  içe alınmaz.
- Yedek ve CSV dosyası paylaşım menüsüyle (Drive, e-posta) gönderilebilir.

### V10-04 Küçük iyileştirmeler
- ~~İl seçicide İstanbul, Ankara, İzmir, Bursa, Antalya en üstte~~ — V10-05 ile fiyat ekranıyla birlikte kaldırıldı.
- Yazı tipi: uygulama geneli Inter (OFL, uygulamaya gömülü; PDF raporu PT Sans'ta kalır).

### V10-05 Yakıt fiyatları özelliğinin kaldırılması (22.12.2026)
- Gerekçe: güvenilir, sürdürülebilir ve izinli bir **gerçek** fiyat kaynağı yok (EPDK istasyon
  verisi reCAPTCHA arkasında; Opet/PO uçları resmî API değil; CollectAPI ücretli anahtar ister).
  Gerçek veri olmadan özellik sunulmaz. Araştırma: `docs/notes/yakit-fiyat-kaynaklari.md`.
- İstemci: Rapor ekranındaki **Fiyatlar** sekmesi, yakın istasyon ekranı, fiyat/konum servisleri,
  `geolocator`, `geocoding`, `url_launcher` paketleri, Android konum izinleri ve iOS
  `NSLocationWhenInUseUsageDescription` kaldırıldı. Eski sürümde kasaya yazılmış CollectAPI
  anahtarı oturum açılırken silinir.
- Sunucu: `GET /api/v1/fuel-prices`, `GET /api/v1/stations/nearby`, `fuelData.ts` ve
  `COLLECTAPI_KEY` kaldırıldı.
- Yakıt **kaydı**, tüketim analizi, UTTS KDV, raporlar ve içe/dışa aktarma etkilenmez.

## 3. Kabul kriterleri
- Fuelio örnek CSV (Log bölümü) → doğru litre/birim fiyat/tutar/kısmi dolum.
- Başlıksız eski format geriye uyumlu.
- Yedek → geri yükle → aynı sayıda kayıt; ikinci kez geri yükleme yakıt kaydı çoğaltmaz.
- Backend: başka kullanıcının aracını/masrafını/hatırlatıcısını PUT → 404.
- Ay taşması testi: 31.01 + 1 ay → 28/29.02.

## 4. V10 güvenlik / mantık denetimi düzeltmeleri

İkinci bağımsız denetimde bulunan ve bu sürümde kapatılan maddeler:

| # | Önem | Sorun | Düzeltme |
|---|---|---|---|
| 1 | Yüksek | Uzak modda araç başına yalnız en eski 200 yakıt kaydı geliyordu | İstemci sayfa sayfa (500) okur; sunucu sıralaması kararlı (`recorded_at, odometer_km, id`) |
| 2 | Yüksek | Uzak modda UTTS / rezerv ışığı / sürüş koşulu / foto zamanı ve şoför adı kayboluyordu | Sunucu göçü + doğrulama + saklama; liste şoför adını döner |
| 3 | Yüksek | Kısmi alımda satır bazında sahte tüketim (ör. 2,0 L/100) ve sahte anomali | Kısmi alım ve çapasız ilk tam depo tüketim üretmez |
| 4 | Orta | Çift yakıtta LPG ve benzin litreleri karışıyordu | Her alt yakıt türü ayrı depo zinciri |
| 5 | Orta | CSV formül enjeksiyonu (`=`, `+`, `-`, `@`) | Önek `'`, tüm hücreler tırnaklı, `"` kaçışlı |
| 6 | Orta | CSV'de masraf satırları başlıkla hizasızdı (tutar yanlış sütunda) | 19 sütun hizalı |
| 7 | Orta | Sunucu tarihleri UTC kalıyordu (ay/gün kayması) | Tüm `fromMap` tarihleri `toLocal()` |
| 8 | Orta | Süresi dolmuş/iptal jetonla kullanıcı takılı kalıyordu | `session_expired` kodu → otomatik çıkış; açılışta `exp` kontrolü |
| 9 | Orta | Maskeleme başarısızsa ham (EXIF/GPS'li) fotoğraf saklanıyordu | Ham görsel saklanmaz, kullanıcı bilgilendirilir |
| 10 | Orta | Silinen kayıtların kanıt fotoğrafları ve eski PDF'ler cihazda kalıyordu | Kayıt/araç/masraf silinince ve vazgeçilince dosya silinir; raporlar her üretimde temizlenir |
| 11 | Orta | Android 12+ cihazdan cihaza aktarım açıktı | `dataExtractionRules` ile bulut ve cihaz aktarımı hariç |
| 12–13 | Orta | Plakadaki `/` dosya adını bozuyordu; dışa aktarılan dosyaya erişilemiyordu | Güvenli dosya adı, plaka girişi `[A-Z0-9 ]` ≤ 12; paylaşım menüsü |
| 14 | Orta | CSV içe aktarma: hep tam depo, tırnaklı ondalık bölünmesi, sessiz hata | Bkz. V10-03; aktarılan/atlanan/reddedilen sayıları raporlanır |
| 15 | Orta | Kurtarma anahtarı panoda süresiz kalıyordu | 60 sn sonra pano temizlenir |
| 16 | Orta | `DELETE /account` şifre denemesinde hız limiti yoktu | `enforceAuthLimit` |
| 17 | Düşük | Ondalık yarıçapla istasyon önbelleği atlatılabiliyordu | Yarıçap tam sayıya yuvarlanır |
| 18 | Düşük | Sürüm derlemesinde 10.0.2.2 için düz HTTP kabul ediliyordu | Yalnız debug derlemesinde |
| 19–20 | Düşük | Tooltip'siz ikon düğmeleri, < 48 dp hedef, uzun plaka taşması | Tooltip + 48 dp + tek satır/ellipsis |

## 5. Backlog (V11+)
Gelir takibi (taksi/kurye), aylık bütçe uyarısı, kaçırılan dolum işareti, EV şarj AC/DC
ayrımı, ana ekran widget'ı / hızlı kısayol, Google Drive otomatik yedek, gerçek veri
kaynağı (lisanslı/izinli) netleşirse yakın istasyon fiyatlarının geri getirilmesi.
