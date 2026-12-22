# 10 — V6 Yuvarlak Uyumlu İkon, Maskeli/Blurlu Fiş-Fatura OCR, Güvenlik ve Filo Takip Şartnamesi

Bu şartname; mobil işletim sistemi ikon uyumluluğu, bozuk fiş/fatura kurtarma matematiği, gizlilik odaklı blurlu/maskeli görsel kaydı, yüksek performans ve çoklu araç **Filo Takibi** mimarisini tanımlar.

---

## 1. Mobil Uyumlu Yuvarlak / Adaptive Uygulama İkonu ve Logo
- **Sorun:** Android 8.0+ (API 26–35) cihazlarda yalnızca eski `mipmap-*/ic_launcher.png` verildiğinde sistem ikonu diğer yuvarlak sistem ikonlarının yanında keskin köşeli kare olarak gösterir. Ayrıca raster küçültme küçük boyutlarda bulanıklık yaratır.
- **Çözüm:**
  1. **Android Adaptive Icon (`mipmap-anydpi-v26/ic_launcher.xml` & `ic_launcher_round.xml`):**
     - `drawable/ic_launcher_background.xml`: Koyu karbon-arduvaz (`#141C24`) vektör arka plan.
     - `drawable/ic_launcher_foreground.xml`: `%66` güvenli maske alanı (safe-zone) içine yerleştirilmiş, saf **Android VectorDrawable** geometrisiyle çizilmiş yüksek kontrastlı **Kontak** amblemi (akıcı dairesel kadran halkası + merkezde net geometrik yakıt damlası ve bakır-kehribar `#E37B30` ibre).
     - `mipmap-*/ic_launcher_round.png`: Eski başlatıcılar için tam dairesel maskeli PNG seti.
  2. **Uygulama İçi Amblem (`KontakBrandMark`):**
     - Kare çıkartma görünümü kaldırılır; tam dairesel (`BoxShape.circle`) ve saf vektör (`CustomPainter`) olarak her piksel yoğunluğunda keskin çizilir.

---

## 2. Fiş & Fatura OCR, Bozuk Fiş Kurtarma Matematiği ve Yalın Giriş

### 2.1 Sadece Fiş / Fatura Alanını Odaklama + Dış Alanları ve Hassas Verileri Blurlayarak / Maskeleyerek Kaydetme
1. **Bölge Tespiti (`ReceiptRegion`):**
   - Google ML Kit OCR tarafından döndürülen metin bloklarının (`TextBlock.boundingBox`) birleşiminden fiş/fatura veya kadran metin gövdesinin sınır dikdörtgeni (`roiRect`) çıkarılır.
2. **Hassas Veri (PII / Ödeme) Tespiti (`redactionRects`):**
   - Fiş veya faturadaki yakıt/kilometre hesabı dışında kalan hassas satırlar (`KREDİ KARTI`, `BANKA`, `ONAY KODU`, `SLİP`, `****`, `16 haneli kart kalıbı`, `TCKN`, `VKN`, `VERGİ DAİRESİ`, `MERSİS`, `İMZA`, `ETTN`) tespit edilerek karartma/blurlama listesine eklenir.
3. **Arka Plan `Isolate` Görsel İşleme (`SecureReceiptImageProcessor`):**
   - Ana arayüz iş parçacığını (UI Thread) **hiç bloklamadan** `Isolate.run` içinde çalışır:
     - Fiş/kadran bölgesi dışındaki tüm arka plan alanlarını (masa, el, araç içi, cüzdan vb.) güçlü bulanıklaştırma (Gaussian/Box Blur) + koyu gizlilik maskesi (`%55` karartma) ile kapatır.
     - Fiş içindeki hassas ödeme/kimlik satırlarını yoğun bulanıklaştırma + maske şeridi ile okunamaz hale getirir.
     - Görseli maksimum `1280px` boyuta optimize edip sıfırdan JPEG olarak kodlar; böylece ham fotoğraftaki **tüm EXIF GPS konum ve cihaz seri no meta verileri kalıcı olarak temizlenir**.
     - Maskelenmiş görsel `getApplicationSupportDirectory()/masked_evidence/` altında rastgele `UUID.jpg` adıyla kaydedilir (galeriye sızmaz, `allowBackup="false"` ile dış yedeklemeye kapalıdır).

### 2.2 Bozuk / Silik Fiş & Fatura Otomatik Hesaplama Kuralı
- Fiş veya e-Arşiv faturada alt toplam satırı yıpranmış, silik, katlanmış veya yanlış okunmuş olsa bile:
  - **`Alınan Miktar (Litre)`** ve **`Litre Birim Fiyatı (₺/L)`** okunduğunda (veya girildiğinde), sistem bozuk toplam satırına güvenmez; **`Toplam Tutar = Litre × Birim Fiyat`** çarpımını otomatik hesaplayıp kilitli/doğrulanmış olarak yazar. *(V12: fişte okunan tutar korunur, çarpım yalnızca tutar okunamadığında kullanılır; bkz. spec 16.)*
  - Faturada `%20 KDV` hariç birim fiyat yer alıyorsa KDV dahil pompa karşılığını veya miktar × birim fiyat çarpımını tutarlı biçimde tamamlar.
- **Aradaki Mesafe (`Yapılan Yol`) Otomatik Hesabı:**
  - Yeni kadran kilometresi okunduğu veya girildiği anda bir önceki kayıttan farkı (`Yeni KM - Önceki KM`) anında hesaplanır.
- **Diğer Alanların Kapatılması (Odaklanmış Form):**
  - Yakıt kayıt ekranında yalnızca **Fiş/Kadran Tara**, **Kadran KM (+Yapılan Mesafe)**, **Alınan Litre**, **Litre Fiyatı** ve **Otomatik Hesaplanan Toplam Tutar** açıktır.
  - Sürücü, istasyon, dolum tipi, sürüş koşulu, UTTS ve not gibi ikincil alanlar varsayılan olarak **kapalı (`Ek Detaylar` akordeonu altında gizli)** gelir.

---

## 3. Çoklu Araç ve Filo Takip Sistemi (`Filo Özeti`)
Kullanıcı tek bir şahsi araç yerine **birden fazla araç (2'den 100+ araca kadar filo)** kaydettiğinde:
1. **Tek Sorguda Optimize SQL Filo Motoru (`listFleetVehicleMetrics`):**
   - Her araç için ayrı ayrı sorgu (`N+1` problemi) çalıştırmak yerine, SQLite `GROUP BY` ve pencere/alt sorgularıyla tüm araçların `Son KM`, `Toplam Yapılan Mesafe`, `Toplam Litre`, `Toplam Yakıt + Gider Maliyeti`, `Ortalama Tüketim (L/100 km)` ve `Varsayılan Sürücü` metriklerini **tek veritabanı sorgusunda** milisaniyeler içinde getirir.
2. **Ana Ekranda `Tüm Filo` & Hızlı Araç Geçiş Şeridi:**
   - Kullanıcının 2 veya daha fazla aracı varsa `Özet` ekranının en üstünde yatay hızlı geçiş çubuğu (`Tüm Filo (X)` | `34 ABC 123` | `06 FL 402` | `+ Araç`) belirir.
   - **`Tüm Filo` Seçildiğinde:**
     - Filo genel toplam kartı: **Toplam Araç**, **Filo Toplam Mesafe (`km`)**, **Filo Toplam Yakıt (`L`)**, **Filo Toplam Harcama (`₺`)**.
     - Plaka / araç / sürücü arama kutusu.
     - Her aracın son kadranını, son yapılan mesafesini, `L/100 km` ortalamasını, uyarı durumunu ve **tek dokunuşla o araca Yakıt Ekle (`+ Yakıt`)** butonunu içeren optimize filo kartları listelenir (`ListView.builder` + `cacheWidth` küçük resim optimizasyonu).
