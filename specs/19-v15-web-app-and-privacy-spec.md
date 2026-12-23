# 19 — V15 Web Uygulaması ve Gizlilik Politikası

## 1. Yaklaşım

Web arayüzü `webapp/` klasöründe **React** ile yazılmıştır. Hesaplar, doğrulama, sayı ve tarih biçimi, çeviriler, fiş kuralları, gizleme, CSV ve PDF ikinci kez yazılmaz: `webapp/core/` mobil uygulamanın Dart kodunu JavaScript'e derler, React bunu çağırır. İki uygulama aynı kayıt için aynı sayıyı ve aynı uyarıyı gösterir. Yeni bir ekran ise iki tarafta ayrıca yazılır.

| Dosya | İş |
|---|---|
| `webapp/core/core.dart` → `core.js` | Hesap, doğrulama, biçim, çeviri; sayfayla yüklenir |
| `webapp/core/media.dart` → `media.js` | Fiş yorumlama, gizleme, PDF; ilk fotoğrafta veya raporda yüklenir |
| `webapp/src/` | Ekranlar, oturum, sunucu istekleri |

Renkler ve yazı tipi (Inter) mobil temayla aynıdır, test karşılaştırır.

Tarayıcıda kayıtlar cihazda değil **sunucuda** durur. Telefon uygulaması aynı sunucuya bağlanırsa (Giriş → kayıtların yeri → Sunucu) iki yerde aynı kayıtlar görünür. "Bu cihaz" seçili telefondaki kayıtlar web'de görünmez; JSON yedeğiyle taşınır.

## 2. Telefonla farklar

| Özellik | Telefon | Web |
|---|---|---|
| Kayıtların yeri | Cihaz veya sunucu | Sunucu |
| Fiş okuma | ML Kit | Tesseract, kullanıcının tarayıcısında |
| Bildirim | Var | Yok; hatırlatıcılar özet sayfasının üstünde görünür |
| Dışarı aktarma | Paylaşım menüsü | Dosya indirme |
| Sürüm kontrolü | Var | Yok, web her zaman günceldir |
| Tanıtım | Ayrı ekran | Karşılama sayfasının altında |

## 3. Düzen

900 pikselden geniş ekranda alt menü yerine solda petrol kenar menüsü çıkar, özet iki sütuna ayrılır, alttan açılan formlar ortada pencere olur, tek sayfalık formlar okunur genişlikte ortalanır. Daha dar pencerede telefon düzeni aynen kullanılır. Kural: tek sarı düğme, düz defter satırları.

## 4. Güvenlik

1. Oturum `HttpOnly`, `Secure`, `SameSite=Strict` çerezdedir; JavaScript jetonu göremez. Çerezle gelen istek `X-Kontak-Client: web` başlığı ister (CSRF). Telefon eskisi gibi `Authorization` başlığı kullanır.
2. Sayfa ve API aynı adresten sunulur (`WEB_ROOT`). CSP yalnızca kendi kaynaklarına izin verir; harici betik, yazı tipi veya CDN yoktur.
3. Fiş fotoğrafı telefonda telefonun, web'de tarayıcının içinde okunur ve gizlenir; sunucuya yalnızca gizlenmiş hali gider. Okuyucu kart satırını atlayabildiği veya bozuk okuduğu için iki uygulamada da kural aynıdır (`OdometerOcrParser.privacyMaskFor`): yalnızca zararsız olduğu anlaşılan satırlar (yakıt, tutar, tarih, plaka, istasyon) net kalır, okunmayan her yer bulanıktır. Net kalacak satır yoksa fotoğraf saklanmaz.
4. Alan uzunlukları `lib/core/validators/input_limits.dart` içindedir; telefon ve web formları buradan okur, test sunucudaki sınırla karşılaştırır. Şifre kuralı, fotoğraf boyutu, içe aktarma (5 MB) ve panonun 60 saniye sonra temizlenmesi de iki tarafta aynıdır.
5. Satır içi stil ve betik yasaktır. `wasm-unsafe-eval` yalnızca fiş okuyucu içindir.
6. Statik dosya sunumu `WEB_ROOT` dışına çıkamaz, nokta ile başlayan dosyaları vermez.

## 5. Sunucuya eklenenler

`GET /auth/me`, `GET|PUT /vehicles/:id/glovebox`, `GET /expenses/:id/image`, gider kaydında `receiptImageBase64`, yakıt kaydını düzenlerken fotoğraf değiştirme ve kaldırma. Fotoğraf kotası yakıt ve gider fotoğraflarını birlikte sayar.

## 6. Tarayıcıda fiş okuma (`webapp/public/ocr/reader.js`)

1. Fotoğraf en çok 20 saniye okunur; benekli, yazısız görüntüde okuyucu dakikalarca takılabiliyor. Süre dolarsa değerler elle girilir.
2. Yan duran fişin yönü önce küçük kopyada bulunur. Silik yazı koyulaştırılıp yeniden okunur. 1,5 dereceden eğik fiş düzeltilip yeniden okunur ve düzeltilmiş hali saklanır.
3. Gerçek araç kadranlarında okuma telefondan zayıftır; kilometre çoğu zaman elle girilir.

## 7. Gizlilik politikası

1. Metin tek yerdedir: `lib/domain/services/privacy_policy.dart`. Uygulamadaki ekran ve herkese açık `webapp/public/gizlilik.html` ile `webapp/public/privacy.html` buradan üretilir (`dart run tool/build_privacy_pages.dart`); test uyuşmazlığı yakalar.
2. Metin yalnızca uygulamanın gerçekten yaptığını yazar. Toplanan veri değişirse metin aynı değişiklikte güncellenir.
3. Kayıt ekranından, Garaj'dan ve web karşılama sayfasından açılır.
4. Kullanıcı hesabını ve bütün kayıtlarını Garaj'dan, şifresini girerek siler. Cihazda ve sunucuda geri dönüşü yoktur.

## 8. Telefonda fotoğraf izinleri

1. Galeri için izin istenmez: Android'de sistemin fotoğraf seçicisi, iOS'ta PHPicker açılır ve uygulama yalnızca seçilen fotoğrafı görür. Bildirimde depolama veya medya izni yoktur.
2. Kamera izni ilk "Fişi çek" dokunuşunda istenir. Reddedilirse uygulama nedenini yazar, galeriden seçmek çalışmaya devam eder.

## 9. Karşılama sayfası

Kuralları [`20-v16-limits-web-security-and-landing-spec.md`](./20-v16-limits-web-security-and-landing-spec.md) §6'dadır.
