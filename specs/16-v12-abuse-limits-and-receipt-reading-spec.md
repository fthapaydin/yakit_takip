# 16 — V12 Kötüye Kullanım Sınırları ve Fiş Okuma

## 1. Sunucu

| Sorun | Kural |
|---|---|
| `GET //` gibi bozuk bir adres sunucu sürecini çökertiyordu | Adres hata yakalamanın içinde okunur, `400` döner |
| Görsel alanında sınır yoktu, her base64 metin kabul ediliyordu | Yalnızca JPEG (başlık, bitiş ve ölçü denetlenir, kenar ≤ 4096 px), kayıt başına ≤ 1 MB, hesap başına ≤ 500 MB. Kota, yazmayla aynı işlem içinde denetlenir |
| Tüm uçlar 5 MB gövde kabul ediyordu | Görselli kayıt dışında 64 KB |
| `X-Forwarded-For` başındaki uydurma adresle IP sınırı aşılıyordu | Adres sağdan, güvenilir proxy sayısı kadar okunur. `TRUST_PROXY`: `false`, `true` (1) veya sayı |
| E-postayı bilen biri hesap sahibinin girişini engelleyebiliyordu | Sınır hesap + IP çiftinedir |

### Giriş sınırları (15 dakika)

- IP başına 30 deneme, hesap + IP başına 10 deneme.
- Hesaba farklı IP'lerden toplam 100 başarısız deneme; 10 hatadan sonra yanıtlar 250 ms'den 4 sn'ye kadar gecikir.
- Son 30 günde o hesaba başarıyla girmiş IP, toplam sınırdan ve gecikmeden muaftır.
- Sayaçlar bellektedir: sunucu yeniden başlarsa sıfırlanır. Birden fazla sunucu örneği çalıştırılacaksa ortak bir depoya taşınmalıdır.

## 2. Uygulama

Sunucu modunda şifre değişince dönen yeni jeton saklanır; oturum açık kalır.

## 3. Fiş okuma

1. **Satırlar konumdan kurulur.** Etiket solda, değer sağda ayrı parçalar olarak okunur; aynı hizadakiler fişin eğimi hesaba katılarak birleştirilir.
2. **Tutar önceliği:** ödenecek > genel toplam > toplam > tutar. KDV, matrah, ara toplam, indirim ve litre satırları tutar sayılmaz.
3. **Fişte yazan tutar korunur.** Çarpım yalnızca tutar okunamadığında kullanılır (spec 10'daki "her zaman çarp" kuralının yerine geçer; indirimli fişte ödenen tutar siliniyordu).
4. Üç değer birbirini tutmuyorsa hiçbiri sessizce değiştirilmez, kullanıcı uyarılır.
5. Okunamayan karaktere bitişik sayı parçası alınmaz. Aralık dışı değer (litre 0,5–1.500, birim fiyat 1–500 ₺) boş bırakılır.
6. **Fişten km yalnızca "KM" yazan yerden alınır.** Tutar, tarih, fiş no ve vergi no kilometre sayılmaz.
7. Güveni düşük km forma yazılmaz, elle yazılan km ezilmez.
8. Kişisel bilgi satır satır gizlenir: kart, TCKN, VKN, telefon (10+ hane), onay kodu; "SAYIN/ADRES/MÜŞTERİ" satırı ve altındaki iki satır.

Testler: `test/domain/v12_receipt_reading_test.dart`, `test/presentation/v12_receipt_form_test.dart`, `backend/tests/v12_abuse_limits.test.ts`.
