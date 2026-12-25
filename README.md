# Kontak — Yakıt, Kadran ve Araç Sicil Defteri (Android, iOS ve Web)

Araçların yakıt alımlarını, kadran (kilometre sayacı) ekran görüntülerini/fotoğraflarını ve iki yakıt alımı arasındaki **yapılan kilometre (`+750 km`)**, **yakıt/maliyet farkı**, **100 km ortalama tüketim (`L/100 km`)** ve **km başına maliyet (`₺/km`)** analizlerini Türkiye sayı/para standartlarına (`1.000.000,00 ₺`) uygun olarak takip eden mobil uygulama.

## Temel Özellikler

- **Android, iOS ve web:** Mobil uygulama Flutter, web uygulaması React ile yazılmıştır; ikisi aynı kuralları kullanır.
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

Kalan işler: [`ROADMAP.md`](./ROADMAP.md). Tüm teknik şartnameler [`specs/`](./specs) klasöründedir:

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
- [`19-v15-web-app-and-privacy-spec.md`](./specs/19-v15-web-app-and-privacy-spec.md) — V15 Web Uygulaması ve Gizlilik Politikası
- [`20-v16-limits-web-security-and-landing-spec.md`](./specs/20-v16-limits-web-security-and-landing-spec.md) — V16 Sınırlar, Web Güvenliği ve Karşılama Sayfası
- [`21-v17-in-app-screens-spec.md`](./specs/21-v17-in-app-screens-spec.md) — V17 Uygulama İçi Ekranlar
- [`22-v18-shared-demo-spec.md`](./specs/22-v18-shared-demo-spec.md) — V18 Paylaşılan Deneme Yayını
- [`23-v19-verification-backup-budget-and-year-spec.md`](./specs/23-v19-verification-backup-budget-and-year-spec.md) — V19 E-posta Doğrulaması, Yedek, Aylık Bütçe ve Yıl Özeti
- [`24-v20-release-readiness-spec.md`](./specs/24-v20-release-readiness-spec.md) — V20 Yayına Hazırlık

Bütün korumalar ve sınırlar tek sayfada: [`docs/KORUMALAR.md`](./docs/KORUMALAR.md)

Google Play'e yükleme: [`magaza/YAYIN.md`](./magaza/YAYIN.md)

## Çalıştırma ve Testler

### Mobil Uygulama (Android / iOS)
```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

### Web Uygulaması
`webapp/` klasöründe React ile yazılmıştır; sayfayı ve kayıtları `backend/` sunar. Hesap, doğrulama, biçim, çeviri, fiş okuma ve PDF kuralları mobil uygulamanın Dart kodundan derlenir, ikinci kez yazılmaz. Derlemek için Node 22+ ile Flutter SDK gerekir.
```bash
cd webapp
npm install
npm run build                       # Dart kuralları + React -> webapp/dist
npm test                            # kurallar + web istemcisi gerçek sunucuya karşı
npm run test:rules                  # telefonun kural testleri, JavaScript'e derlenmiş
npm run demo                        # örnek hesapla dolu site, http://localhost:4320 (kayıtlar bellekte)
npm run demo:build                  # aynı örnek siteyi Vercel paketi yapar, sonra: npx vercel deploy --prebuilt --prod --yes --project kontak-demo
npm run test:browser                # derlenmiş site, görünmez Chrome/Edge ile baştan sona
cd ../backend
WEB_ROOT=../webapp/dist npm start   # http://localhost:4000
```
Geliştirirken `backend/` açıkken `webapp/` içinde `npm run dev` yeterlidir. `lib/` altındaki kurallar değişince `npm run core` çalıştırın.
İnternete açarken önünde HTTPS olmalıdır, oturum çerezi aksi halde saklanmaz. Ayrıntılar: [`specs/19`](./specs/19-v15-web-app-and-privacy-spec.md).

### Gizlilik Politikası
Metin [`privacy_policy.dart`](./lib/domain/services/privacy_policy.dart) dosyasındadır. Değiştirince `dart run tool/build_privacy_pages.dart` çalıştırın; web'de `/gizlilik` ve `/privacy` adreslerinde yayınlanır.

### Yeni Sürüm Çıkarma
1. `pubspec.yaml` içindeki `version` değerini artırın (`1.3.0+4`).
2. `lib/domain/services/release_notes.dart` içinde `kAppVersion` değerini artırın, listenin başına kullanıcının göreceği notları ekleyin, İngilizcelerini `lib/core/l10n/en.dart` dosyasına yazın. Eksik kalırsa testler uyarır.
3. Mağazada yayınlandıktan sonra sunucuda `APP_LATEST_VERSION` değerini güncelleyin. Eski sürümleri kapatmak gerekirse `APP_MIN_VERSION` kullanın.

Sunucusuz kullanımda sürüm bilgisi herhangi bir https adresindeki `{"latest": "1.3.0", "minimum": null}` dosyasından da okunabilir: `flutter build … --dart-define=VERSION_CHECK_URL=https://…`

### İsteğe Bağlı Merkezi Backend API (`backend/`)
```bash
cd backend
cp .env.example .env   # JWT_SECRET doldurun
npm test
npm start
npm run restore        # günlük yedekleri listeler, seçileni geri yükler
```

- **E-posta doğrulaması:** `.env` içindeki `SMTP_*` dolunca hesaplar e-postaya giden kodla açılır. Gmail için hesabın normal şifresi değil, Google hesabından alınan 16 harfli uygulama şifresi yazılır. Boş bırakılırsa doğrulama yapılmaz.
- **Yedek:** Her gün alınır, 14 gün saklanır. `BACKUP_DIR` ile başka bir diske yönlendirin; varsayılan klasör veritabanıyla aynı disktedir.
