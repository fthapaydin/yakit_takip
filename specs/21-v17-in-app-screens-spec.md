# 21 — V17 Uygulama İçi Ekranlar

## 1. Amaç

1. Uygulama açılınca aracın durumu tek bakışta anlaşılır: kilometre, tüketim, bu ayın gideri, yaklaşan iş.
2. Web ve telefon aynı bölümleri, aynı sırayla ve aynı sayılarla gösterir.
3. Yeni bilgi yalnızca kullanıcının kendi kayıtlarından çıkar. Dış fiyat, tahmini piyasa değeri, puan veya öğüt yoktur.

## 2. Ortak hesaplar (`lib/domain/services/vehicle_insights.dart`)

| Hesap | Kural |
|---|---|
| Bu ay | Ayın 1'inden bugüne yakıt + gider. Karşılaştırma geçen ayın **aynı gününe kadar** olan kısmıyladır; iki dönem de boşsa gösterilmez |
| Gider dağılımı | Yakıt ve her gider kategorisi, büyükten küçüğe, toplamın payı olarak |
| Hatırlatıcı ilerlemesi | Aralığın dolan kısmı (0-1). Km ve tarihten hangisi ileriyse o. Başlangıcı bilinmiyorsa çizgi çizilmez |
| Dolu depo menzili | Depo kapasitesi ÷ ortalama tüketim. İkisinden biri yoksa gösterilmez |
| Ödenen birim fiyat | Son 10 dolumun fiyatı. Çift yakıtlı araçta (LPG + benzin) karışacağı için gösterilmez |

## 3. Ekranlar

1. **Özet:** petrol panelde dönen sayaç, üç gösterge (ortalama tüketim, km maliyeti, bu ay), "Yakıt ekle" (sarı) ve "Gider ekle". Altında yaklaşan işler (en çok 3, ilerleme çizgisiyle), aylık gider, son dolumlar, toplamlar.
2. **Geçmiş:** aranan ve süzülen kayıtların özeti (dolum, miktar, tutar) üstte; ay başlığında ay toplamı.
3. **Bakım:** her hatırlatıcıda türünün simgesi ve ilerleme çizgisi; giderlerin üstünde dağılım.
4. **Rapor:** aylık gider, tüketim, ödenen birim fiyat, dağılım, istasyonlar, sürücüler. Hesap sonucu petrol kutuda durur.
5. **Garaj:** araç kartları (km, tüketim), seçili araç işaretli; ayarlar simgeli satırlar.

## 4. Görünüm

1. Bölümler yuvarlak köşeli karttır (14), düğme ve alanlar 10. Renkler ve yazı tipi değişmez, ekranda tek sarı düğme kuralı sürer.
2. Anlam yalnızca renkle verilmez: gecikme ve yaklaşma yazıyla da söylenir.
3. Hareket kısadır: sayaç döner, sayılar sayar, sütun ve çizgiler bir kez uzar. Sistemde hareket azaltma açıksa hiçbiri oynamaz.
4. 320 pikselden geniş hiçbir ekranda yatay taşma olmaz. 900 pikselden genişte bölümler iki sütuna ayrılır.

## 5. Deneme

`npm run demo` (webapp) derlenmiş siteyi bellekteki örnek hesapla açar; `npm run test:browser` aynı örnek kayıtlarla ekranları dolaşır.

Telefonda `test/presentation/v17_screens_test.dart` beş sekmeyi örnek kayıtlarla açar: 320, 390 ve 1280 genişlik, açık ve koyu tema, iki dil, iki kat büyütülmüş yazı. `SHOTS=klasör` verilirse ekranları PNG olarak da yazar.

## 6. Düzeltilen hatalar

1. Geçmiş araması İngilizce ayraçla yazılan kilometreyi ("48,516") bulmuyor, tek başına "." ise bütün kayıtları getiriyordu.
2. Büyütülmüş yazıda alt menü ve grafik açıklaması taşıyor, dolum ve hatırlatıcı satırları okunmuyordu. Tutar ve kalan süre artık alt satıra geçer.
3. Web'de tutar ile ₺ işareti ayrı satırlara düşebiliyordu.
