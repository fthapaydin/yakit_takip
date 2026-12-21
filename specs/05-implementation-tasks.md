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
- [ ] **Adım 5 — Kadran OCR, Araç/Şoför Yönetimi ve Yakıt/KM Farkı Motoru:**
  - Google ML Kit cihaz içi kadran okuma (`OdometerOcrService` + `OdometerOcrParser`), fotoğraf saklama, kronolojik KM kontrolü ve iki alım arası mesafe/miktar/tüketim farkı hesaplama motorunun yazılıp test edilerek pushlanması.
- [ ] **Adım 6 — Özgün Mobil Arayüzler, Entegrasyon Testleri ve Son Doğrulama:**
  - Ana özet paneli, canlı fark önizlemeli yakıt/kadran giriş ekranı, kanıt fotoğrafı görüntülemeli geçmiş/karşılaştırma ekranı, araç ve şoför yönetim ekranlarının tamamlanması, `flutter analyze` + `flutter test` doğrulaması ve son Git push işlemi.
