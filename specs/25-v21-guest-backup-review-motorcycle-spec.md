# 25 — V21 Hesapsız Kullanım, Otomatik Yedek, Puan ve Motosiklet

Sürüm 1.3.0. Kaynak: mağaza yayını sonrası rakip karşılaştırması (`magaza/TANITIM.md`).

## 1. Hesapsız kullanım (telefon)

1. Açılış sayfasındaki birinci düğme "Hesapsız başla"dır. Ad, e-posta ve şifre istenmez. "Hesap oluştur" ve "Giriş yap" altında durur.
2. Telefonda tek bir hesapsız kullanıcı vardır (`users.email = ''`). Çıkış yapılıp yeniden "Hesapsız başla" denirse aynı kayıtlar açılır.
3. Şifresi olmayan kullanıcıya e-postayla veya kurtarma anahtarıyla girilemez, şifre değiştirme gösterilmez.
4. Garaj sayfasındaki "Hesap oluştur" aynı kullanıcıya ad, e-posta ve şifre ekler. Kullanıcı kimliği değişmez, kayıtlar taşınmaz ve kaybolmaz.
5. Hesapsız kullanıcı kayıtlarını şifre sorulmadan, onaylayarak silebilir.
6. Sunucu modunda hesap zorunludur, düğme görünmez.

## 2. Otomatik yedek (Android)

1. Uygulama arka plana geçince bütün araçların yedeği (spec 24 §4 biçimi, fotoğraflar hariç) `files/auto_backup/` klasörüne yazılır. Telefonun kendi yedeği yalnızca bu klasörü alır: veritabanı, şifre özetleri, oturum ve fotoğraflar alınmaz (`backup_rules.xml`, `data_extraction_rules.xml`).
2. Kayıtlar bizim sunucumuza gitmez, kullanıcının kendi Google hesabındaki telefon yedeğine girer. Telefon yedeği kapalıysa hiçbir yere gitmez. Yedeği Android zamanlar; uygulama yüklendiğini bilemez, bu yüzden "yedeklendi" demez.
3. Varsayılan açıktır, Garaj sayfasından kapatılır. Kapatınca ve hesap silinince dosya da silinir. Demo hesap yedeklenmez.
4. Uygulama yeniden kurulunca, aracı olmayan kullanıcıya bulunan yedek önerilir. Kullanıcı "Geri yükle" demeden kayıt eklenmez.
5. Dosya sahibinin e-posta özetiyle adlandırılır. Hesaplı yedek yalnızca aynı e-postayla açılan hesaba önerilir. Hesapsız kullanan kişiye yalnızca böyle bir yedek olduğu söylenir.
6. Öneri geçilip yeni kayıt girilirse eski yedeğin üstüne yazılmaz, yanında saklanır ve Rapor → İçeri aktar bölümünden açılabilir.
7. iPhone'da ayar görünmez: iCloud yedeği uygulama verisini zaten alır.

## 3. Puan ve paylaşma

1. Google'ın puan penceresi bir kez istenir: ilk kullanımdan en az 7 gün sonra, seçili araçta en az 5 dolum varken, yeni bir dolum kaydedilince. Aynı anda bütçe uyarısı çıktıysa istenmez.
2. Öncesinde "beğendiniz mi" gibi soru sorulmaz, karşılığında bir şey verilmez (Google kuralı). Pencerenin gösterilip gösterilmediği bilinemez.
3. Garaj sayfasında "Uygulamayı puanla" mağaza sayfasını, "Arkadaşına gönder" paylaşım menüsünü açar.

## 4. Araç türü

1. Otomobil, Motosiklet, Ticari. Eski kayıtlar ve türü bilinmeyen yedekler otomobildir.
2. Telefon, web, sunucu ve yedek dosyasında `vehicleType` alanıdır. Türü bilmeyen istemci aracı düzenlerse kayıtlı tür korunur.
3. Yeni araçta Motosiklet seçilince yakıt Benzin olur, kullanıcı değiştirebilir. Hesaplar türe göre değişmez.
4. Depo alt sınırı 5 litreden 2 litreye iner (küçük motosikletler).
