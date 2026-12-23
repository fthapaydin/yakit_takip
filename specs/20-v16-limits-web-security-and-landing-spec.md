# 20 — V16 Sınırlar, Web Güvenliği ve Karşılama Sayfası

## 1. Amaç

1. Bir kayıt telefonda, web'de ve sunucuda **aynı kuralla** kabul veya reddedilir.
2. Hiçbir hesap sınırsız kayıt açamaz, hiçbir form bozuk değer saklayamaz.
3. Ortak bilgisayarda açık kalan oturum başkasının eline geçmez.
4. Karşılama sayfası uygulamanın yaptığını gösterir, yapmadığını anlatmaz.

## 2. Kayıt kuralları

Tek kaynak `lib/core/validators/record_rules.dart`. Telefon deposu her yazmadan önce, web her gönderimden önce çağırır. Sunucu (`backend/src/app.ts`) aynı kuralı kendisi uygular, istemciye güvenmez. Üçü de `specs/cases/record_cases.json` dosyasındaki aynı örneklerle sınanır.

| Kayıt | Kural |
|---|---|
| Araç | Ad 2-60, plaka 4-16 (harf, rakam, boşluk, tire), km 0-9.999.999, depo 5-1.500 |
| Sürücü | Ad 2-80, telefon en çok 20 (rakam, boşluk, `+ ( ) - . /`), not 300 |
| Yakıt | Km 0-9.999.999, miktar 0,5-1.500, fiyat 1-500, tutar 1-10.000.000, istasyon 80, not 500, tür yalnızca LPG, benzin, elektrik |
| Gider | Tutar 1-10.000.000, başlık 1-80, not 500, en çok 10 yıl geriye |
| Hatırlatıcı | Başlık 1-80, km veya tarih zorunlu, en çok 10 yıl ileri, aralık 100-500.000 km ve 1-120 ay |
| Torpido | Alanlar 200, parça notu 2.000, lastik türü listeden |

1. Yakıt ve gider tarihi 24 saatten fazla ileri olamaz.
2. Metinlerden görünmeyen denetim ve yazı yönü karakterleri çıkarılır. Tek satırlık alanda satır sonu boşluğa döner.
3. Sayı beklenen yerde metin, metin beklenen yerde nesne kabul edilmez.
4. Sayaç aracın başlangıç kilometresinden küçükse uyarı çıkar, kayıt engellenmez: kullanıcı eski kayıtlarını girebilir.

## 3. Hesap sınırları

| Tür | En çok |
|---|---|
| Araç | 200 |
| Sürücü | 200 |
| Yakıt kaydı | 20.000 |
| Gider | 20.000 |
| Hatırlatıcı | 1.000 |
| Fotoğraf (sunucu) | 500 MB |

Sınır dolduğunda kayıt eklenmez, ileti hangi sınır olduğunu yazar. Eski kayıtların görülmesi, düzenlenmesi ve silinmesi sürer.

## 4. Deneme sınırları

1. Sunucuda sayaç IPv6 adresinin ilk 64 bitine göre tutulur; tek ağ, adres değiştirerek hakkını çoğaltamaz.
2. Kurtarma anahtarı aynı anda gelen iki istekle iki kez kullanılamaz.
3. Telefonda ("Bu cihaz") şifre değiştirme, hesap silme ve kurtarma anahtarı denemeleri de girişle aynı kilide bağlıdır: 5 hatadan sonra 3 dakika.

## 5. Web oturumu

1. 30 dakika işlem yapılmazsa oturum sunucuda da kapanır. Açık formdaki yazılar silinir.
2. Bir sekmede çıkış yapılınca veya başka hesapla girilince diğer sekmeler de o anda kapanır.
3. Çerez HTTPS'te `__Host-` önekiyle verilir; alt alan adı çerezi değiştiremez.
4. Yazma istekleri yalnızca `application/json` kabul eder.
5. Seçilen dosyanın gerçekten fotoğraf olduğu ilk baytlarından anlaşılır, uzantıya güvenilmez.
6. Sunucu gelen JPEG içindeki konum ve cihaz bilgisini (EXIF, XMP, yorum) kendisi de siler.

## 6. Karşılama sayfası

1. **Kapsam:** yalnızca uygulamada çalışan özellikler. Kullanıcı sayısı, yorum, ödül, fiyat, mağaza bağlantısı yok.
2. **Tek örnek araç:** sayfadaki sayılar aynı örnek araçtan, uygulamanın kendi hesap motoruyla çıkar. "Dolum ekle" düğmesi örneğe dolum ekler; sayaç, grafikler, istasyonlar ve sürücüler birlikte değişir. Örnekler "ÖRNEK" yazar.
3. **Bölümler:**
   1. Açılış: başlık, hesap açma, dönen kilometre sayaçlı gösterge.
   2. Tarayıcı ve telefon görünümü yan yana; sekmeler ikisini birlikte değiştirir. Altında iki taraf arasındaki farklar.
   3. Fişten kayda: satırlar sırayla okunur, form dolar.
   4. Özellikler: tüketim, aylık gider, bakım, istasyon, sürücü, torpido, UTTS, km karnesi. Her biri kendi örnek verisini gösterir.
   5. Yol hesabı ve filo.
   6. Gizlilik ve güvenlik, sorular, hesap açma.
   7. Alt bilgi: iletişim adresi, sayfa bölümleri, hesap bağlantıları, gizlilik politikası, dil, sürüm. Adres `kPrivacyContactEmail` ile aynıdır.
4. **Hareket:** sayfa açılınca sayaç 0'dan örnek aracın kilometresine döner, tutarlar sayarak artar. Bölümler kaydırdıkça yerine oturur. Başlığın altındaki sarı yol çizgisi sayfada gelinen yeri gösterir. Cihazda hareket azaltma açıksa son hal doğrudan görünür. Hareket olmadan da her şey okunur.
5. **Dil:** başlık ne olduğunu söyler, slogan değildir.
6. **Aralık:** bölüm iç boşluğu geniş ekranda 48, dar ekranda 36 pikseli geçmez.
7. **Sorular:** aynı anda yalnızca bir yanıt açıktır. Açık soruya yeniden basınca kapanır.
8. **Altyapı:** hareketler tarayıcının kendi özellikleriyle yapılır, ek kütüphane ve satır içi stil yoktur. Sayfa başlığı, açıklaması ve paylaşım bilgisi bulunur; `robots.txt` yalnızca `/api/` yolunu kapatır.

## 7. Testler

| Ne | Nerede |
|---|---|
| Ortak örnekler | `test/core/record_rules_test.dart`, `webapp/tests/core.test.ts`, `backend/tests/v16_limits.test.ts` |
| Telefonun alan testleri, JavaScript'e derlenmiş | `npm run test:rules` (`webapp/`) |
| Web istemcisi gerçek sunucuya karşı | `webapp/tests/server.test.ts` |
| Gerçek tarayıcıda baştan sona | `npm run test:browser` (`webapp/`) |
