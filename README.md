# Yakıt & Kadran Takip (Android & iOS)

Araçların yakıt alımlarını, kadran (kilometre sayacı) ekran görüntülerini/fotoğraflarını ve iki yakıt alımı arasındaki **yapılan kilometre (`+750 km`)**, **yakıt/maliyet farkı**, **100 km ortalama tüketim (`L/100 km`)** ve **km başına maliyet (`₺/km`)** analizlerini Türkiye sayı/para standartlarına (`1.000.000,00 ₺`) uygun olarak takip eden mobil uygulama.

## Temel Özellikler

- **Yalnızca Mobil (Android & iOS):** Flutter ile sadece `android` ve `ios` hedefleri için optimize edilmiştir.
- **Türkiye (`tr_TR`) Rakam ve Para Standardı:** Binlik nokta, ondalık virgül (`1.000.000,00 ₺`, `143.050 km`, `48,50 L`) ve yazarken canlı binlik/virgül formatlama.
- **Kadran Fotoğrafı & Cihaz İçi OCR + Elle Giriş:** Google ML Kit ile kadran fotoğrafından veya paylaşılan ekran görüntüsünden kilometreyi internet bağlantısı gerektirmeden cihaz içinde okur; tek dokunuşla seçmeye veya doğrudan elle girmeye olanak tanır.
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

## Çalıştırma ve Testler

### Mobil Uygulama (Android / iOS)
```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

### İsteğe Bağlı Merkezi Backend API (`backend/`)
```bash
cd backend
npm test
npm start
```
