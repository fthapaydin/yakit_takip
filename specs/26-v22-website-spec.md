# 26 — V22 Web Sayfası

Mağaza yayınından sonra tanıtım sayfası, uygulamanın bugünkü haline göre yeniden yazıldı. Spec 20 §6'nın boşluk ve taşma kuralları geçerlidir.

## 1. Doğruluk

1. Birinci düğme Google Play'dir. Adres uygulamayla ortaktır (`AppConfig.storeUrl`), kaynağı ölçmek için yalnızca `utm_source` eklenir, ziyaretçi bilgisi gönderilmez.
2. iPhone uygulaması yayında değildir, sayfa öyle söylemez. Telefon ile tarayıcı arasında ortak kayıt vaat edilmez; yedek dosyası iki tarafta da açılır.
3. Mağazada henüz olmayan özellik anlatılmaz. `landing.tsx` içindeki `STORE_VERSION` mağazadaki sürümdür: 1.3.0 yayına girince değiştirilir, hesapsız başlama, otomatik yedek ve araç türü metinleri o zaman açılır.
4. Sunucusuz deneme sitesinde hesap açılamaz. Orada "Hesap oluştur" ve "Şifremi unuttum" görünmez, "Örnek hesapla dene" görünür.

## 2. Bulunabilirlik

1. `gh-pages` sitesi arama motorlarına açıktır: tek adres (canonical), site haritası, uygulama bilgisi (JSON-LD) ve 1200×630 paylaşım görseli vardır. Puan ve yorum bilgisi yazılmaz. Vercel denemesi kapalı kalır.
2. Olmayan adres, ana sayfaya dönüş bağlantılı kendi sayfasını gösterir.

## 3. Hız

Yazı tipi yalnızca Latin harfler, rakamlar ve para birimleriyle gelir (`tool/build_web_assets.py`), dosya başına 420 KB yerine 60 KB'ın altındadır. Başka alfabeler telefonun yazı tipiyle görünür.

## 4. Telefon görünümü

Küçük özellik kartları yana kayar, sayfa uzamaz. Üst çubukta indirme düğmesi her zaman görünür. Geniş ekranda mağaza için QR kod vardır.
