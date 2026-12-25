# Google Play'e yükleme

## Bu klasörde ne var

| Dosya | Ne işe yarar |
|---|---|
| `metin_tr.md` | Ad, kısa ve uzun açıklama, sürüm notu |
| `TANITIM.md` | Rakipler, aramadaki yerimiz, tanıtım planı ve hazır metinler |
| `gorsel/simge_512.png` | Mağaza simgesi |
| `gorsel/tr` | Kapak, 7 telefon ve 4 tablet görüntüsü |
| `formlar.md` | Play Console sorularının cevapları |
| `kontak-1.3.0-5.aab` | Yüklenecek paket, 2. adımda oluşur (depoya girmez) |

## 1. Geliştirici hesabı

[play.google.com/console](https://play.google.com/console) adresinden açılır. Tek seferlik 25 dolar ve kimlik doğrulaması ister, 18 yaş şartı vardır.

**Kişisel hesap mı, şirket hesabı mı:** Kişisel hesapta yasal adınız ve ödeme profilinizdeki adres mağazada görünebilir. Ayrıca 13 Kasım 2023'ten sonra açılan kişisel hesaplar 5. adımdaki testi yapmadan yayına çıkamaz. Şirketiniz varsa şirket hesabı daha uygundur.

## 2. Paketi oluştur

Proje klasöründe:

```powershell
powershell -ExecutionPolicy Bypass -File tool\magaza_paketi.ps1
```

Anahtar 23.12.2026'da oluşturuldu: kullanıcı klasörünüzde `magaza-anahtari\magaza.jks`. Komut onu kullanır, yeniden şifre sormaz. Başka bir bilgisayarda önce bu klasörü aynı yere kopyalayın, komut şifreyi bir kez sorar.

Anahtar dosyasını ve şifresini bilgisayarın dışında da saklayın. Kaybolursa yeni sürüm yüklemek için Google'dan anahtar sıfırlama istemek gerekir.

## 3. Uygulamayı oluştur ve formları doldur

"Uygulama oluştur" deyin, sonra `formlar.md` dosyasındaki cevapları sırayla girin.

Metinler ve görseller Play Console'da **Grow users → Store presence → Store listing** bölümüne girilir (Türkçe menüde mağaza girişi; adlar biraz farklı olabilir):

| Alan | Nereden kopyalanır | Kullanıcı nerede görür |
|---|---|---|
| Uygulama adı | `metin_tr.md` | Aramada ve sayfanın en üstünde, simgenin yanında |
| Kısa açıklama | `metin_tr.md` | Mağaza sayfasında, sayfayı açınca ilk okunan yazı |
| Uzun açıklama | `metin_tr.md` | "Bu uygulama hakkında" bölümüne dokununca |
| Simge, kapak, ekran görüntüleri | `gorsel/` | Aynı sayfada |

İlk sürüm yalnızca Türkçe girilir, çeviri eklenmez; İngilizcesi sonraki güncellemede gelecek. Sürüm notu buraya değil, paketi yüklediğiniz sayfadaki "Release notes" alanına yazılır. Bu metinler sonradan yeni paket yüklemeden değiştirilebilir. Telefonda simgenin altında yalnızca "Kontak" yazar.

**Paket adı (`fatalsoft.yakittakip`) bir daha değiştirilemez.** Uygulamanın görünen adı sonradan değişebilir.

## 4. Önce kendi telefonunda dene

"Dahili test" bölümüne paketi yükleyin, kendi Gmail adresinizi test listesine ekleyin, çıkan bağlantıdan uygulamayı kurun. Bilgisayarda denenemeyen şunlara bakın:

- [ ] Fiş çek: litre, birim fiyat ve tutar doğru yazılıyor mu
- [ ] Karartılmış fotoğraf: kart numarası görünmüyor mu
- [ ] Hatırlatıcı ekle: bildirim izni soruluyor, bildirim geliyor mu
- [ ] Yedek dosyası al, uygulamayı silip kur, geri yükle
- [ ] PDF ve Excel tablosunu paylaş
- [ ] Uygulamayı kapatıp aç: oturum ve kayıtlar duruyor mu

## 5. Kapalı test (kişisel hesapta zorunlu)

En az **12 kişi** teste katılmalı ve **14 gün aralıksız** testte kalmalı. Biri ayrılırsa sayı düşer, 15 ve üzeri kişi eklemek güvenlidir. Her birinin Google hesabı ve Android telefonu gerekir.

Geri bildirimleri not alın: yayın başvurusunda testçileri nasıl bulduğunuz, ne dedikleri ve neyi değiştirdiğiniz sorulur.

## 6. Yayın

Test bitince "Üretim erişimi için başvur". Google cevabın genellikle 7 gün içinde geldiğini söylüyor. Onaydan sonra ülke olarak önce Türkiye'yi seçip yayınlayın.

## Yeni sürüm çıkarırken

`pubspec.yaml` içindeki sürümü ve `+` işaretinden sonraki sayıyı artırın, `kAppVersion` ve sürüm notlarını güncelleyin, 2. adımdaki komutu çalıştırın.

Görselleri yenilemek için:

```bash
STORE_SHOTS=<klasör> flutter test test/store_shots_test.dart
python tool/build_store_images.py <klasör>
```

## Kaynaklar

- [Hesap türü, ücret, kimlik](https://support.google.com/googleplay/android-developer/answer/6112435), [herkese görünen bilgiler](https://support.google.com/googleplay/android-developer/answer/10841920)
- [12 kişi ve 14 gün şartı](https://support.google.com/googleplay/android-developer/answer/14151465)
- [Uygulama oluşturma](https://support.google.com/googleplay/android-developer/answer/9859152), [görsel ölçüleri](https://support.google.com/googleplay/android-developer/answer/9866151)
- [Hedef Android sürümü](https://support.google.com/googleplay/android-developer/answer/11926878): en az 36, uygulama 36
