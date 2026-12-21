# 03 — Mimari ve Güvenlik Şartnamesi (Architecture & Security Spec)

## 1. Mimari Yaklaşım: Clean Architecture + Dönüştürülebilir Veri Katmanı
Uygulama, kullanıcıdan harici bulut kurulumu istemeden **ilk saniyede güvenli çalışacak**, kullanıcı kitlesi büyüdüğünde ise **tek yapılandırmayla merkezi sunucuya bağlanabilecek** şekilde 4 katmanlı tasarlanır:

```
lib/
├── core/
│   ├── config/          # Ortam ayarları (Local Secure Mode / Remote REST API Mode)
│   ├── formatters/      # tr_TR sayı, para, km formatlayıcılar ve TextInputFormatter
│   ├── security/        # PBKDF2-HMAC-SHA256 şifreleme, salt üretimi, oturum kasası
│   ├── theme/           # Özgün tipografi ve renk sistemi
│   └── validators/      # Şifre, e-posta, yakıt miktarı ve kadran doğrulayıcılar
├── domain/
│   ├── entities/        # User, Vehicle, Driver, FuelEntry, FuelComparison, FleetSummary
│   ├── repositories/    # Soyut arayüzler (AuthRepository, VehicleRepository, FuelRepository)
│   └── services/        # Yakıt & KM farkı analiz motoru, Kadran OCR sayı ayrıştırıcı
├── data/
│   ├── datasources/
│   │   ├── local/       # SQLite (sqflite) + FlutterSecureStorage (Keychain / Keystore)
│   │   └── remote/      # Dio/HTTP tabanlı güvenli JWT REST API istemcisi
│   └── repositories/    # Repository implementasyonları
└── presentation/
    ├── providers/       # Riverpod state yönetimi
    ├── screens/         # Auth, Özet Panel, Yakıt/Kadran Ekle, Geçmiş & Karşılaştırma, Araç/Şoför
    └── widgets/         # Tekrar kullanılabilir özgün bileşenler
```

## 2. Hazır Backend Servisi (`backend/`)
Repo içerisinde ileride doğrudan sunucuya (VPS, Docker, Railway, Render vb.) kurulabilecek tam teşekküllü güvenli REST API yer alır:
- **Teknoloji:** Node.js + TypeScript + Express/Fastify + SQLite/PostgreSQL uyumlu şema + Zod doğrulama.
- **Güvenlik Önlemleri:**
  - Şifreler `PBKDF2-HMAC-SHA512` (120.000 iterasyon + kriptografik rastgele 16-byte salt) ile saklanır.
  - `JWT` Access Token (kısa ömürlü) + Refresh Token rotasyonu.
  - `Helmet` HTTP güvenlik başlıkları, CORS kısıtlaması ve Brute-Force saldırılarına karşı IP/hesap bazlı `Rate Limiting` (örn. 15 dakikada maks. 10 giriş denemesi).
  - Sunucu tarafında da istemciyle birebir aynı şifre, miktar ve kronolojik kilometre doğrulamaları zorunlu tutulur (istemci doğrulaması asla tek başına yeterli kabul edilmez).

## 3. Mobil Cihaz Güvenliği
- **Donanım Destekli Oturum Kasası:** Aktif kullanıcı jetonu ve yerel veritabanı anahtar materyali iOS'ta **Keychain**, Android'de **Keystore (EncryptedSharedPreferences)** üzerinde saklanır.
- **Brute-Force Koruması:** Ardışık 5 başarısız giriş denemesinde geçici bekleme süresi uygulanır.
- **Şifre Sıfırlama Güvenliği:** Kayıt sırasında kullanıcıya özel oluşturulan/belirlenen Kurtarma Anahtarı (bulut modunda süreli sıfırlama kodu) doğrulanmadan şifre sıfırlanamaz; zamanlama saldırılarına karşı sabit zamanlı (constant-time) özet karşılaştırması yapılır.
- **Kadran Görüntüsü Güvenliği:** Seçilen fotoğraflar uygulama özel korumalı dizinine (`ApplicationDocumentsDirectory/odometer_images`) yeniden boyutlandırılarak ve rastgele UUID dosya adıyla kaydedilir.

## 4. Cihaz İçi Kadran OCR Motoru
- **Google ML Kit Text Recognition v2** kullanılır; kadran fotoğrafları hiçbir üçüncü parti yapay zeka sunucusuna gönderilmeden **tamamen cihaz içinde (offline ve gizli)** okunur.
- `OdometerOcrParser` servisi, okunan ham metin blokları içerisinden:
  - `O`/`0`, `I`/`1`, `S`/`5` gibi yaygın dijital ekran (7-segment/LCD) karakter karışıklıklarını normalize eder,
  - Saat (`09:45`), sıcaklık (`21.5°C`), trip (`124.3`) ve hız değerlerini filtreleyerek aracın mevcut kilometresine en uygun tam sayı adaylarını puanlayıp sıralar.
