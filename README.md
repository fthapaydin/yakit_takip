# Kontak — Yakıt, Kadran ve Araç Sicil Defteri (Android & iOS)

Araçların yakıt alımlarını, kadran (kilometre sayacı) ekran görüntülerini/fotoğraflarını ve iki yakıt alımı arasındaki **yapılan kilometre (`+750 km`)**, **yakıt/maliyet farkı**, **100 km ortalama tüketim (`L/100 km`)** ve **km başına maliyet (`₺/km`)** analizlerini Türkiye sayı/para standartlarına (`1.000.000,00 ₺`) uygun olarak takip eden mobil uygulama.

## Temel Özellikler

- **Yalnızca Mobil (Android & iOS):** Flutter ile sadece `android` ve `ios` hedefleri için optimize edilmiştir.
- **Türkiye (`tr_TR`) Rakam ve Para Standardı:** Binlik nokta, ondalık virgül (`1.000.000,00 ₺`, `143.050 km`, `48,50 L`) ve yazarken canlı binlik/virgül formatlama.
- **Maskeli & Blurlu Fiş / Fatura / Kadran OCR + Bozuk Fiş Çarpım Motoru:** Google ML Kit ve arka plan `Isolate` görsel işleme motoru (`SecureReceiptImageProcessor`) ile sadece fiş/fatura/kadran bölgesini net bırakır; dış alanları ve fiş üzerindeki hassas satırları (**Kredi Kartı PAN, POS onay kodu, VKN/TCKN, müşteri adresi**) güçlü biçimde blurlayarak maskeler ve **EXIF GPS meta verilerini tamamen temizleyerek** kaydeder. Fiş yıpranmış veya toplam satırı bozuksa **`Toplam Tutar = Alınan Litre × Litre Fiyatı`** çarpımını ve **aradaki mesafeyi** otomatik hesaplar; ikincil alanları kapalı tutar.
- **Çoklu Araç & Filo Takip Panosu (`Tüm Filo`):** Tek sorgulu SQL optimizasyonuyla birden fazla aracın (şahsi çoklu araç veya ticari filo) toplam mesafesini, toplam yakıt/gider harcamasını, araç bazlı son kilometre ve `L/100 km` tüketimini, plaka/sürücü aramasını ve tek dokunuşla seçili araca yakıt ekleme akışını sunar.
- **Çift Yakıt (`LPG + Benzin`), Hibrit ve Elektrik (`kWh`) Desteği:** Türkiye'de yaygın çift yakıtlı araçlarda LPG ve Benzin dolumlarını ayrı ayrı işleyip toplam maliyeti birleşik hesaplar.
- **Türkiye Araç Masraf Defteri & Bakım / Yasal Hatırlatıcılar:** **TÜVTÜRK Muayene**, **MTV**, **Trafik Sigortası**, **Kasko**, **Periyodik Yağ Bakımı**, **Lastik** ve **HGS/Otoyol** şablonları; ana ekranda bakıma kalan KM / muayeneye kalan gün uyarısı ve yakıt + masraf dahil gerçek `₺/km` toplam sahip olma maliyeti (TCO).
- **Analiz Grafikleri & 3 Modlu Yol/Depo Hesaplayıcı:** Son 6 ay yakıt/masraf çubuk grafiği, `L/100 km` tüketim trend eğrisi, **En Ekonomik İstasyon** ve **Şoför Performans** sıralamaları; kişi başı ücret paylaşımlı yolculuk hesaplayıcı, bütçe-menzil hesaplayıcı ve kalan depo doluluk kaydırıcısı.
- **Ücretsiz Excel CSV / JSON Yedekleme & Gece Sürüşü Koyu Tema:** Reklamsız ve abonelik kilidi olmadan Türkçe Excel uyumlu CSV raporu, tam JSON yedekleme, Fuelio/Drivvo CSV toplu içe aktarma ve gece sürüşü koyu teması.
- **"Yakıt Işığı Yandı" (Yedek Depo) Algoritması & Suistimal Dedektörü:** Depoyu fullemeden kısmi alımlarda iki rezerv ışığı arasında kesin `L/100 km` hesaplar; eski tarihli kadran fotoğrafını (EXIF), depo aşımını ve `%28+` tüketim sıçramasını yakalar.
- **Türkiye UTTS %20 KDV Özeti, Zam Simülatörü & Ekspertiz Karnesi:** UTTS fişlerinden KDV/matrah ayrıştırması, zam kuyruk simülatörü, sefer kâr hesabı, **Dijital Torpido & Lastik KM Sayacı** ve ikinci el satış için **Fiyat/Plaka Gizlemeli Doğrulanmış KM Ekspertiz Karnesi**.
- **Yakıt fiyatları:** Gerçek ve izinli bir veri kaynağı netleşene kadar uygulamada yer almıyor (bkz. [şartname 14, V10-05](./specs/14-v10-competitor-parity-edit-notify-migrate-spec.md) ve [araştırma notu](./docs/notes/yakit-fiyat-kaynaklari.md)). Uygulama konum izni istemez.
- **Tek Tuşla PDF Muhasebe & Filo Raporu (V8):** Bu Ay / Geçen Ay / Yıl Başından dönemleri için plaka bazlı yakıt, masraf, `L/100 km`, `TL/km` ve UTTS %20 KDV (matrah/indirilebilir KDV) tablosu; isteğe bağlı plaka maskeleme ve alım dökümü; WhatsApp/E-posta ile paylaşım.
- **Düzenleme, Bildirim ve Uygulamalar Arası Geçiş (V10):** Araç ve masraf kayıtları düzenlenebilir, masraf geçmiş tarihle girilebilir; muayene/sigorta/MTV gibi tarihli hatırlatıcılar için cihaz içi bildirim (7 gün önce + son gün, 09:00) ve KM eşiği bildirimi; **Fuelio / Drivvo / Excel CSV dosyasından** başlık eşlemeli içe aktarma, Kontak yedeğinden geri yükleme ve dosyaları paylaşım menüsüyle gönderme.
- **Akıllı Üçlü Yakıt Hesaplama & Kontroller:** Litre, Birim Fiyat ve Toplam Tutar alanlarından herhangi ikisi girildiğinde üçüncüsünü otomatik hesaplar; geriye düşen kilometreyi ve geçersiz miktarları engeller.
- **Şahsi Kullanım + İsteğe Bağlı Şoför Takibi:** Varsayılan olarak şahsi aracınız için yalın çalışır; dilerseniz şoför ekleyip kimin kaç kilometre yaptığını filtreleyebilirsiniz.
- **Sıfır Kurulumlu Donanım Güvenliği + Hazır REST API:**
  - İlk kurulumda sunucu ayarı istemeden **iOS Keychain / Android Keystore** + `PBKDF2-HMAC-SHA256` tuzlu özetleme ve yerel SQLite ile anında çalışır.
  - Kullanıcı kitlesi büyüdüğünde repo içindeki [`backend/`](./backend) TypeScript REST API servisi (`PBKDF2-SHA512`, `JWT`, `Rate Limit`, PostgreSQL şeması) ile tek adresten buluta bağlanabilir.

## Geliştirme Metodolojisi: Spec-Driven Development (SDD)

Tüm teknik şartnameler [`specs/`](./specs) klasöründedir:

- [`00-constitution.md`](./specs/00-constitution.md) — Proje Anayasası
- [`01-product-requirements.md`](./specs/01-product-requirements.md) — Ürün Gereksinimleri
- [`02-domain-and-validation.md`](./specs/02-domain-and-validation.md) — Alan Kuralları, Formüller ve Doğrulamalar
- [`03-architecture-and-security.md`](./specs/03-architecture-and-security.md) — Clean Architecture ve Güvenlik Şartnamesi
- [`04-ui-ux-design-spec.md`](./specs/04-ui-ux-design-spec.md) — "Yol Defteri" Özgün Mobil Arayüz Şartnamesi
- [`05-implementation-tasks.md`](./specs/05-implementation-tasks.md) — Uygulama Planı
- [`06-competitive-benchmark-and-v2-spec.md`](./specs/06-competitive-benchmark-and-v2-spec.md) — Play Store Rakip Analizi ve v2 Şartnamesi
- [`07-v3-smart-fraud-utts-and-regional-prices-spec.md`](./specs/07-v3-smart-fraud-utts-and-regional-prices-spec.md) — Yedek Depo, Suistimal Dedektörü, UTTS & Fiyat API Şartnamesi
- [`08-v4-digital-glovebox-and-verified-resale-report-spec.md`](./specs/08-v4-digital-glovebox-and-verified-resale-report-spec.md) — Dijital Torpido & Ekspertiz Karnesi Şartnamesi
- [`09-kontak-brand-and-ui-redesign-spec.md`](./specs/09-kontak-brand-and-ui-redesign-spec.md) — "Kontak" Marka Kimliği ve Yalın UI Yeniden Tasarım Şartnamesi
- [`10-v6-adaptive-icon-masked-receipt-ocr-and-fleet-dashboard-spec.md`](./specs/10-v6-adaptive-icon-masked-receipt-ocr-and-fleet-dashboard-spec.md) — Yuvarlak Adaptive İkon, Blurlu/Maskeli Fiş-Fatura OCR ve Çoklu Araç Filo Takip Şartnamesi
- [`11-v7-nearby-prices-and-security-hardening-spec.md`](./specs/11-v7-nearby-prices-and-security-hardening-spec.md) — Yakınımdaki İstasyon Fiyatları (kaldırıldı) ve Güvenlik/Mantık Sertleştirme Şartnamesi
- [`12-v8-pdf-accounting-and-fleet-report-spec.md`](./specs/12-v8-pdf-accounting-and-fleet-report-spec.md) — Tek Tuşla PDF Muhasebe & Filo Raporu Şartnamesi
- [`13-v9-driver-mode-and-offline-sync-spec.md`](./specs/13-v9-driver-mode-and-offline-sync-spec.md) — Rol Bazlı Şoför Modu ve Çevrimdışı Senkronizasyon Şartnamesi (taslak)
- [`14-v10-competitor-parity-edit-notify-migrate-spec.md`](./specs/14-v10-competitor-parity-edit-notify-migrate-spec.md) — Rakip Paritesi: Düzenleme, Hatırlatıcı Bildirimleri, Uygulamalar Arası Geçiş ve V10 Güvenlik Denetimi
- [`15-v11-interface-redesign-spec.md`](./specs/15-v11-interface-redesign-spec.md) — V11 Arayüz Yenileme: Petrol ve İşaret Sarısı Palet, Sade Metinler
- [`16-v12-abuse-limits-and-receipt-reading-spec.md`](./specs/16-v12-abuse-limits-and-receipt-reading-spec.md) — V12 Kötüye Kullanım Sınırları ve Fiş Okuma
- [`17-v13-languages-and-start-screens-spec.md`](./specs/17-v13-languages-and-start-screens-spec.md) — V13 Dil Desteği, Açılış ve Karşılama
- [`18-v14-intro-versions-and-whats-new-spec.md`](./specs/18-v14-intro-versions-and-whats-new-spec.md) — V14 Tanıtım, Sürüm Kontrolü ve Yenilikler

## Çalıştırma ve Testler

### Mobil Uygulama (Android / iOS)
```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

### Yeni Sürüm Çıkarma
1. `pubspec.yaml` içindeki `version` değerini artırın (`1.2.0+3`).
2. `lib/domain/services/release_notes.dart` içinde `kAppVersion` değerini artırın, listenin başına kullanıcının göreceği notları ekleyin, İngilizcelerini `lib/core/l10n/en.dart` dosyasına yazın. Eksik kalırsa testler uyarır.
3. Mağazada yayınlandıktan sonra sunucuda `APP_LATEST_VERSION` değerini güncelleyin. Eski sürümleri kapatmak gerekirse `APP_MIN_VERSION` kullanın.

Sunucusuz kullanımda sürüm bilgisi herhangi bir https adresindeki `{"latest": "1.2.0", "minimum": null}` dosyasından da okunabilir: `flutter build … --dart-define=VERSION_CHECK_URL=https://…`

### İsteğe Bağlı Merkezi Backend API (`backend/`)
```bash
cd backend
cp .env.example .env   # JWT_SECRET doldurun
npm test
npm start
```
