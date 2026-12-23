# 00 — Proje Anayasası (Project Constitution)

Bu belge, **Yakıt & Kadran Takip** uygulamasının geliştirme sürecinde uyulması zorunlu temel ilkeleri tanımlar. Tüm kodlama, tasarım ve test adımları bu anayasaya bağlıdır.

## 1. Platformlar
- **Android ve iOS** uygulaması Flutter, **web** uygulaması React ile geliştirilir. Hesap, doğrulama, biçim, çeviri ve gizleme kuralları yalnızca `lib/` altında yazılır; web bunları derlenmiş olarak kullanır (V15, spec 19).
- Projede `windows`, `linux` veya `macos` hedefleri **bulunmaz**.

## 2. Türkiye Sayı, Para ve Tarih Standartları
- Tüm parasal tutarlar, yakıt miktarları ve kilometre değerleri **Türkiye yerel formatında (`tr_TR`)** gösterilir ve girilir:
  - **Binlik ayraç:** Nokta (`.`) — Örn: `1.000.000`, `145.820 km`
  - **Ondalık ayraç:** Virgül (`,`) — Örn: `42,75 L`, `46,90 ₺`, `2.004,98 ₺`
- Giriş alanlarında (TextField) kullanıcı rakam yazarken binlik noktalar canlı olarak biçimlendirilir, ondalık kısım virgülle ayrılır. Altı sıfırlı milyonluk değerlerde (`1.000.000`) hiçbir basamak gizlenmez veya kısaltılmaz (`1M` gibi kısaltmalar kullanılmaz).

## 3. Doğal ve İnsan İşi Arayüz (Anti-AI-Slop Tasarım İlkeleri)
- Yapay zeka üretimi hissi veren mor/neon gradyanlar, aşırı parlak cam efektleri, dekoratif emojiler ve karmaşık kart yığınları **yasaktır**.
- Tasarım; gerçek bir otomotiv yol bilgisayarı ve sade bir finans defteri netliğinde, sıcak taş/kağıt zemin (`#F6F5F2`), koyu arduvaz/antrasit tipografi (`#17191C`) ve kehribar yakıt aksanı (`#C86D1F`) üzerine kurulur.
- Tüm sayısal göstergelerde `tabularFigures` (eşit genişlikli rakam hizalaması) kullanılır.

## 4. Güvenlik ve Dönüştürülebilir Mimari
- Kullanıcı şifreleri düz metin (plain-text) olarak **asla** saklanmaz ve loglanmaz.
- Uygulama **Clean Architecture (Repository Pattern)** ile yazılır:
  - İlk kurulumda kullanıcıyı sunucu/panel ayarlarıyla uğraştırmamak için donanım destekli güvenli kasa (**iOS Keychain / Android Keystore** + PBKDF2-HMAC-SHA256 tuzlu özetleme + yerel ilişkisel SQLite veritabanı) ile kutudan çıktığı anda çalışır.
  - Aynı repo içindeki `backend/` servisi (Node.js/TypeScript + JWT + Argon2/PBKDF2 + sıkı şema doğrulama) ve uygulamadaki `RemoteApi` adaptörü sayesinde tek yapılandırma ile çok kullanıcılı bulut sunucusuna geçirilebilir.

## 5. Spec-Driven Development ve Git Disiplini
- Her özellik önce `specs/` altındaki şartnameye göre doğrulanır, ardından kodlanır, analiz/test araçlarıyla (`flutter analyze`, `flutter test`) kontrol edilir ve her anlamlı adımda Git deposuna (`https://github.com/fthapaydin/yakit_takip`) anlamlı commit mesajlarıyla pushlanır.
