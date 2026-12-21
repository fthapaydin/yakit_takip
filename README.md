# Yakıt & Kadran Takip (Android & iOS)

Araçların yakıt alımlarını, kadran (kilometre sayacı) ekran görüntülerini/fotoğraflarını ve iki yakıt alımı arasındaki **yapılan kilometre**, **yakıt/maliyet farkı**, **100 km ortalama tüketim (`L/100 km`)** ve **km başına maliyet (`TL/km`)** analizlerini Türkiye sayı/para standartlarına (`1.000.000,00 ₺`) uygun olarak takip eden mobil uygulama.

## Geliştirme Metodolojisi: Spec-Driven Development (SDD)

Tüm geliştirme süreci [`specs/`](./specs) klasöründeki teknik şartnamelere bağlı yürütülmektedir:

- [`00-constitution.md`](./specs/00-constitution.md) — Proje Anayasası (Sadece Android & iOS, `tr_TR` sayı formatı, doğal arayüz ve güvenlik ilkeleri)
- [`01-product-requirements.md`](./specs/01-product-requirements.md) — Ürün Gereksinimleri (Şahsi kullanım + Şoför/Ekip takibi, OCR + Elle giriş)
- [`02-domain-and-validation.md`](./specs/02-domain-and-validation.md) — Alan Kuralları, Formüller, Şifre ve Miktar Doğrulamaları
- [`03-architecture-and-security.md`](./specs/03-architecture-and-security.md) — Clean Architecture, Donanım Destekli Yerel Kasa ve Dönüştürülebilir REST API Mimarisi
- [`04-ui-ux-design-spec.md`](./specs/04-ui-ux-design-spec.md) — "Yol Defteri" Özgün Mobil Arayüz Şartnamesi
- [`05-implementation-tasks.md`](./specs/05-implementation-tasks.md) — Adım Adım Uygulama ve Git Push Planı
