# 17 — V13 Dil Desteği, Açılış ve Karşılama

## 1. Dil

1. Türkçe ve İngilizce. İlk açılışta telefonun dili alınır (Türkçe değilse İngilizce); Garaj'dan veya karşılama sayfasından değiştirilir ve hatırlanır.
2. Ekrandaki her metin `tr('Türkçe metin')` ile yazılır. Karşılığı `lib/core/l10n/en.dart` dosyasındadır; eksik veya kullanılmayan çeviri `test/core/l10n_test.dart` ile yakalanır.
3. Değişken `{0}`, çoğul `{0|day|days}` ile yazılır.
4. Sayı biçimi dile uyar: `1.000.000,00 ₺` / `₺1,000,000.00`. Anayasadaki biçim kuralı Türkçe için aynen geçerlidir. Sayı alanları da seçili dilin ayracını kullanır.
5. Hazır başlıklar (hatırlatıcı ve gider türü) her zaman Türkçe saklanır, ekranda çevrilir. Kullanıcının yazdığı metin çevrilmez.
6. Sunucu Türkçe yanıt verir; bilinen iletiler uygulamada çevrilir.
7. PDF, CSV ve km karnesi seçili dilde üretilir. JSON yedek dilden bağımsızdır. CSV Türkçede `;`, `01.12.2026`, `1.800,00`; İngilizcede `,`, `2026-12-01`, `1800.00` yazar ve hangi dilde alınırsa alınsın geri yüklenebilir (`v13_csv_round_trip_test.dart`).
8. Uzaklık her iki dilde km, para birimi ₺'dir.

## 2. Açılış

Sistemin açılış ekranı ile uygulamanınki aynı petrol rengindedir. Anahtar "kapalı"dan "kontak"a döner (1 sn), ardından ad belirir. Veri hâlâ hazır değilse ince bir çubuk görünür. Telefonda animasyonlar kapalıysa dönüş atlanır.

## 3. Karşılama

Oturum yokken ilk sayfa. Tek resim uygulamanın işini anlatır: fişte okunan satırlar sarı, altında sayaç. Fiş "ÖRNEK FİŞ" diye işaretlidir. Tek sarı düğme "Hesap oluştur", altında "Giriş yap".

## 4. İngilizce fiş

1. İngilizce etiketler (TOTAL, SUBTOTAL, VAT, QUANTITY, PRICE, INVOICE…) okuyucunun ortak etiketlerine çevrilir; spec 16'daki kurallar aynen uygulanır. Uygulamanın dili fark etmez.
2. **Galon** litreye çevrilir (£ fişte İngiliz, diğerlerinde ABD galonu) ve kullanıcıya söylenir.
3. **Peni:** £ fişte 20'den büyük birim fiyat penidir (146.9p → £1.469).
4. **Mil** yalnızca "MI" veya "MILES" yazıyorsa km'ye çevrilir.
5. **Yabancı para:** £, $ veya € fişte litre ve km doldurulur, tutar yazılmaz; "Fişte £62,43 yazıyor, ₺ tutarını girin" denir. Kur uydurulmaz.
6. Türkçe etiketli fişte okunan £ veya € işareti yanlış okunmuş ₺ sayılır.
7. VISA/DEBIT, AUTH CODE, VAT NO, telefon ve CUSTOMER / BILL TO satırları da gizlenir.

Testler: `test/core/l10n_test.dart`, `test/domain/v13_english_receipt_test.dart`, `test/widget_test.dart`.
