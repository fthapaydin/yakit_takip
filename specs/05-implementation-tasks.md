# 05 — Adım Adım Uygulama ve Git Push Planı (Implementation Plan)

Her adım tamamlandığında derleme/test kontrolü yapılır ve `https://github.com/fthapaydin/yakit_takip` deposuna ayrı bir commit olarak pushlanır.

- [x] **Adım 1 — Teknik Şartnameler (`specs/`):**
  - Anayasa, Ürün Gereksinimleri, Alan/Doğrulama Kuralları, Güvenlik/Mimari ve UI/UX şartnamelerinin yazılması ve Git'e pushlanması.
- [x] **Adım 2 — Mobil Proje Kurulumu ve Çekirdek Katman (`core/`):**
  - Sadece `android` ve `ios` platformlarıyla Flutter projesinin oluşturulması.
  - `tr_TR` rakam/para/km biçimlendiricileri (`TrFormatters`), canlı `TrNumberInputFormatter`, şifre ve miktar doğrulayıcılarının (`Validators`) yazılması ve birim testleriyle doğrulanıp pushlanması.
- [x] **Adım 3 — Güvenli Backend Servisi (`backend/`):**
  - İleride büyümeye hazır TypeScript/Node.js güvenli REST API'nin (PBKDF2-SHA512 şifreleme, JWT, Rate Limit, Helmet, Auth & Araç & Yakıt uç noktaları ve doğrulama kuralları) oluşturulup pushlanması.
- [x] **Adım 4 — Kimlik Doğrulama ve Yerel/Uzak Güvenli Veri Katmanı:**
  - `FlutterSecureStorage` + `SQLite` ve `RemoteApi` uyumlu Repository katmanının kurulması.
  - Kayıt Ol, Giriş Yap, Çıkış Yap, Şifremi Unuttum ve Şifre Değiştir akışlarının yazılıp pushlanması.
- [x] **Adım 5 — Kadran OCR, Araç/Şoför Yönetimi ve Yakıt/KM Farkı Motoru:**
  - Google ML Kit cihaz içi kadran okuma (`OdometerOcrService` + `OdometerOcrParser`), fotoğraf saklama, kronolojik KM kontrolü ve iki alım arası mesafe/miktar/tüketim farkı hesaplama motorunun yazılıp test edilerek pushlanması.
- [x] **Adım 6 — Özgün Mobil Arayüzler, Entegrasyon Testleri ve Son Doğrulama:**
  - Ana özet paneli, canlı fark önizlemeli yakıt/kadran giriş ekranı, kanıt fotoğrafı görüntülemeli geçmiş/karşılaştırma ekranı, araç ve şoför yönetim ekranlarının tamamlanması, `flutter analyze` + `flutter test` doğrulaması ve son Git push işlemi.

---

## Faz 2 — Rakip Üstünlük Güncellemesi (`specs/06-competitive-benchmark-and-v2-spec.md`)

- [x] **V2 Adım 1:** Google Play rakip analizi ve v2 teknik şartnamesinin oluşturulup pushlanması.
- [x] **V2 Adım 2:** Veritabanı (`v2` migration) ve `backend/` REST API'ye Masraflar, Hatırlatıcılar, Kayıt Güncelleme (PUT) ve Çift Yakıt desteğinin eklenip pushlanması.
- [x] **V2 Adım 3:** Masraf/Bakım yönetimi, TÜVTÜRK/MTV/Sigorta/Bakım KM-Tarih hatırlatıcıları, Fiş+Kadran gelişmiş OCR ve yakıt kaydı düzenleme (Edit) modüllerinin yazılıp pushlanması.
- [x] **V2 Adım 4:** Özel çizim Analiz Grafikleri, İstasyon & Şoför performans kıyaslaması, 3 Modlu Yol/Depo Hesaplayıcı ve CSV/JSON Dışa-İçe Aktarım modüllerinin yazılıp pushlanması.
- [x] **V2 Adım 5:** Gece Sürüşü Koyu Tema (Dark Mode), yenilenen Ana Kabuk entegrasyonu, tüm birim/widget/backend testleri ve final GitHub push işlemi.

---

## Faz 3 — Özgün Algoritmalar & Bölgesel Fiyat API Güncellemesi (`specs/07-v3-smart-fraud-utts-and-regional-prices-spec.md`)

- [x] **V3 Adım 1:** Yedek depo algoritması, suistimal dedektörü, UTTS/KDV, zam simülatörü ve il/ilçe fiyat API şartnamesinin yazılıp pushlanması.
- [x] **V3 Adım 2:** Veritabanı (`v3` migration), "Yakıt Işığı Yandı" (`isReserveLightOn`) tüketim algoritması ve Akıllı Suistimal / Fotoğraf Tarihi / Anomali Dedektörünün yazılıp pushlanması.
- [x] **V3 Adım 3:** Türkiye UTTS & %20 KDV Muhasebe Özeti, Zam/İndirim Kuyruk Simülatörü, Sefer Kârlılığı ve Şehir İçi / Uzun Yol tüketim ayrımının yazılıp pushlanması.
- [x] **V3 Adım 4:** Backend `/api/v1/fuel-prices` CollectAPI/Dağıtıcı Proxy uç noktası ve mobil "Bölgemdeki En Ucuz Yakıt" karşılaştırma ekranının yazılıp pushlanması.
- [x] **V3 Adım 5:** Tüm v3 birim, analiz ve entegrasyon testlerinin çalıştırılıp GitHub'a pushlanması.

---

## Faz 4 — Dijital Torpido, Lastik KM Sayacı & Ekspertiz Karnesi (`specs/08-v4-digital-glovebox-and-verified-resale-report-spec.md`)

- [x] **V4 Adım 1:** Dijital Torpido, Lastik KM Sayacı ve Doğrulanmış Ekspertiz Karnesi şartnamesinin yazılıp pushlanması.
- [x] **V4 Adım 2:** Veritabanı `v4` güncellemesi, `VehicleGloveboxProfile` modeli ve Garaj sekmesine Dijital Torpido + Lastik KM takip ekranının eklenmesi.
- [x] **V4 Adım 3:** Fiyat/Plaka gizleme seçenekli "Doğrulanmış Araç & KM Ekspertiz Karnesi" oluşturucu ve önizleme/paylaşım ekranının eklenmesi.
- [x] **V4 Adım 4:** Tüm v4 testlerinin doğrulanıp GitHub'a pushlanması.

---

## Faz 5 — "Kontak" Marka Kimliği, Logo ve Yalın UI Yeniden Tasarımı (`specs/09-kontak-brand-and-ui-redesign-spec.md`)

- [x] **V5 Adım 1:** "Kontak" marka kimliği ve emülatör görsel denetim şartnamesinin yazılıp pushlanması.
- [x] **V5 Adım 2:** Minimalist kadran ibresi & yakıt damlası **Kontak** logosunun, Android/iOS uygulama ikonlarının ve `KontakTrackTabs` / dinamik koyu-açık tema sisteminin kurulup pushlanması.
- [x] **V5 Adım 3:** `Rapor` (eski Analiz) ekranının ve tüm ekranların fazla açıklamalardan arındırılarak, sıfır taşma ve insan işi otomotiv arayüzüyle yenilenip pushlanması.
- [x] **V5 Adım 4:** Canlı Android 15 emülatöründe açık/koyu tema görsel kontrolü, testlerin doğrulanması ve final GitHub push işlemi.

---

## Faz 6 — Yuvarlak Adaptive İkon, Blurlu/Maskeli Fiş-Fatura OCR ve Çoklu Araç Filo Panosu (`specs/10-v6-adaptive-icon-masked-receipt-ocr-and-fleet-dashboard-spec.md`)

- [x] **V6 Adım 1:** Yuvarlak adaptive ikon, maskeli/blurlu fiş-fatura OCR, bozuk fiş çarpım kuralı ve filo takip şartnamesinin yazılıp pushlanması.
- [x] **V6 Adım 2:** Android Adaptive (`mipmap-anydpi-v26` + vektör ön/arka plan + `ic_launcher_round`) ve dairesel/keskin vektör **Kontak** logosunun oluşturulup pushlanması.
- [x] **V6 Adım 3:** Arka plan `Isolate` içinde çalışan `SecureReceiptImageProcessor` (fiş dışı blurlama + kart/VKN/PII maskeleme + EXIF temizleme), bozuk fiş/fatura `Litre × Birim Fiyat` kurtarma motoru ve diğer alanları kapalı tutan optimize kayıt ekranının yazılıp pushlanması.
- [x] **V6 Adım 4:** Tek sorgulu SQL optimizasyonuna sahip **Çoklu Araç & Filo Takip Panosu** (`Tüm Filo` görünümü, araç bazlı hızlı yakıt girişi, plaka/sürücü arama) ve testlerinin tamamlanıp pushlanması.
- [ ] **V6 Adım 5:** Android 15 emülatöründe ana ekran **yuvarlak uygulama ikonunun**, blurlu fiş kaydının ve çoklu araç filo panosunun canlı doğrulanıp pushlanması.
