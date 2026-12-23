# 23 — V19 E-posta Doğrulaması, Yedek, Aylık Bütçe ve Yıl Özeti

## 1. E-posta doğrulaması (sunucu)

1. `SMTP_*` doluysa kayıt isteği hesap açmaz: `202 {verificationRequired, ticket, email, minutes}` döner ve adrese 6 haneli kod gider. Hesap `POST /auth/verify-email {ticket, code}` ile açılır.
2. Kod 15 dakika geçerlidir, veritabanında yalnızca özeti durur. Yanlış deneme sayısı sınırlıdır, yeni kod dakikada bir istenebilir (`POST /auth/resend-code`).
3. `SMTP_*` boşsa doğrulama yapılmaz ve hesap doğrudan açılır.
4. Telefonda "Bu cihaz" seçiliyken doğrulama istenmez; hesap cihazdan çıkmaz.

## 2. Günlük yedek (sunucu)

1. Çalışan sunucu günde bir yedek alır, yedeği açıp denetler, son 14 günü saklar (`BACKUP_KEEP`). Denetimden geçmeyen dosya eskisinin yerine geçmez.
2. Varsayılan klasör veritabanının yanındadır. Disk bozulmasına karşı `BACKUP_DIR` başka bir diski göstermelidir.
3. Geri dönüş: sunucu durdurulur, `npm run restore -- <dosya>`. Yerine geçilen veritabanı silinmez, yanına ayrılır.

## 3. Aylık bütçe

1. Araç başınadır, isteğe bağlıdır, 1 ile 10.000.000 ₺ arasıdır.
2. Harcanan: bu takvim ayının yakıtı ve giderleri. Gelecek ay sıfırdan başlar.
3. %80'de sarı, bütçe aşılınca kırmızı. Tam bütçe kadar harcamak aşmak değildir.
4. Uyarı yalnızca kaydedilen kayıt bir üst basamağa geçirince, bir kez gösterilir.

## 4. Yıl özeti

1. Yıl içindeki km, yakıt, gider, ortalama tüketim, en pahalı ay ve en çok gidilen istasyon.
2. Yılın km'si önceki yılın son kilometresinden başlar; aradaki boşluk 60 günü geçiyorsa yılın ilk kaydından başlar.
3. Görsel 1080×1350 PNG'dir. Plaka, sürücü ve not yazılmaz. Cihazda çizilir, hiçbir yere gönderilmez.

## 5. Ortalamaların tek kaynağı (`lib/domain/services/fuel_analysis_engine.dart`)

1. Tüketim iki tam depo (veya iki yedek ışığı) arasında ölçülür: aradaki bütün litreler ÷ aradaki yol. Kısmi dolum tek başına sonuç vermez.
2. Ortalama, ölçülen aralıkların toplam litresi ÷ toplam yoludur; aralık ortalamalarının ortalaması değildir. Şehir içi, uzun yol, istasyon ve sürücü ortalamaları da böyledir.
3. Çift yakıtlı araçta iki yakıtın miktarı tek ortalamada toplanmaz, aynı yol iki kez sayılmaz.
4. Hiç ölçüm yoksa yalnızca 1000 km ve 4 dolumdan sonra yaklaşık değer gösterilir ve yaklaşık olduğu yazılır.
5. Km maliyetine takip başlamadan önceki giderler girmez.
6. Özet, filo, rapor, PDF ve web aynı hesabı kullanır.

## 6. Deneme

`specs/cases/calculation_cases.json` elle hesaplanmış örneklerdir. Aynı dosyayı hem Dart testi (`test/domain/v19_calculations_test.dart`) hem derlenmiş web kodunun testi (`webapp/tests/core.test.ts`) okur; ikisi ayrışırsa test kırılır.
