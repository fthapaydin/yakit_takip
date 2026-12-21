# 06 — Google Play Rakip Analizi ve v2 Üstünlük Şartnamesi

Google Play Türkiye mağazasındaki `yakıt takip` aramasında öne çıkan 8 rakip uygulama (*Drivvo*, *Fuelio*, *Fulldepo*, *Yakıt Hesapla*, *Fueliz*, *Yakıt ve Bakım Takip*, *Akaryakıt & Benzin Fiyat Takip*, *Yakıt360*) incelenmiş; hem en sevilen özellikleri hem de kullanıcıların düşük puan verme sebepleri analiz edilmiştir.

## 1. Rakiplerdeki Eksikler ve Kullanıcı Şikayetleri
1. **Çift Yakıt (LPG + Benzin) ve Elektrik/Hibrit Eksikliği:** Türkiye'de çok yaygın olan LPG + Benzin araçlarda iki yakıtın aynı araç altında ayrı ayrı girilip toplam km maliyetinin birleşik hesaplanamaması.
2. **Kayıt Düzenleme (Edit) Zorluğu:** *Drivvo* ve bazı yerli uygulamalarda yanlış girilen bir yakıt veya masraf kaydını düzenlemek için silip baştan girmek zorunda kalınması.
3. **Agresif Reklamlar ve Kısıtlayıcı Paywall'lar:** *Fueliz*'in ücretsiz kullanımı 15 kayıtla sınırlaması; *Drivvo*'nun koyu temayı (Dark Mode), fiş fotoğraflarını, 2'den fazla aracı ve CSV/Excel çıktısını ücretli aboneliğe kilitlemesi.
4. **Türkiye'ye Özgü Yasal & Periyodik Hatırlatıcıların Ana Ekranda Görünmemesi:** Kullanıcıların **TÜVTÜRK Muayene**, **MTV (Ocak/Temmuz)**, **Zorunlu Trafik Sigortası**, **Kasko**, **Egzoz Emisyon** ve **Periyodik Yağ/Filtre Bakımı** için kalan kilometre ve kalan günü doğrudan ana ekranda görmek istemesi.
5. **Parçalı Özellikler:** Bir uygulamada *Yol Yakıt Hesaplayıcı* varken kayıt geçmişi olmaması; diğerinde kayıt geçmişi varken *depo dolum hesabı*, *istasyon verimlilik kıyaslaması* veya *fiş OCR* bulunmaması.

---

## 2. Uygulamamıza Eklenen "Rakiplerin Üstünde" v2 Özellik Seti

### V2-01: Çift Yakıt (LPG + Benzin), Hibrit/Elektrik ve Kayıt Düzenleme
- Araç yakıt tiplerine **`LPG + Benzin (Çift Yakıt)`**, **`Hibrit`** ve **`Elektrik (kWh)`** eklenir.
- Çift yakıtlı araçlarda yakıt alımı sırasında o an alınan yakıt alt türü (`LPG` veya `Benzin`) seçilir.
- Kaydedilmiş tüm yakıt/kadran kayıtları sonradan **Düzenlenebilir (Edit)**; kronolojik kilometre doğrulaması düzenleme sırasında da ilgili kaydı hariç tutarak (`excludeEntryId`) kusursuz çalışır.
- **Gelişmiş Fiş & Kadran OCR (`ReceiptAndOdometerOcrParser`):** Sadece kadran kilometresini değil, yakıt fişi veya pompa ekranı fotoğrafındaki **Litre**, **Birim Fiyat** ve **Toplam Tutar (₺)** değerlerini de otomatik ayrıştırıp form alanlarına önerir.

### V2-02: Türkiye Araç Masraf Defteri & Bakım / Yasal Hatırlatıcılar
- **Araç Masrafları (`vehicle_expenses`):**
  - Türkiye'ye özel hazır kategoriler: `Periyodik Bakım`, `Tamir & Parça`, `Lastik`, `TÜVTÜRK Muayene`, `MTV (Motorlu Taşıtlar Vergisi)`, `Trafik Sigortası`, `Kasko`, `HGS / Köprü / Otoyol`, `Otopark & Yıkama`, `Diğer`.
  - Fiş/fatura fotoğrafı ekleme, kilometre bilgisi ve not desteği.
  - **Gerçek Toplam Sahip Olma Maliyeti (TCO):** Sadece yakıt değil, `Yakıt + Bakım/Vergi/Sigorta` dahil gerçek `₺/km` toplam maliyet hesabı!
- **KM ve Tarih Bazlı Hatırlatıcılar (`service_reminders`):**
  - Tek tıkla Türkiye şablonları: *Periyodik Yağ & Filtre Bakımı (+10.000 / +15.000 km)*, *TÜVTÜRK Araç Muayenesi*, *Zorunlu Trafik Sigortası*, *Kasko Yenileme*, *MTV Taksiti*, *Triger / Ağır Bakım*.
  - Aracın güncel kadranına göre **kalan kilometreyi** (örn. `Bakıma 1.450 km kaldı` veya `320 km gecikti`) ve **kalan günü** otomatik hesaplayıp **doğrudan Ana Özet Ekranında** uyarı şeridi olarak gösterir.

### V2-03: 3 Modlu Akıllı Yol & Depo Hesaplayıcı
Seçili aracın gerçek ortalama tüketimini otomatik kullanan 3 araç:
1. **Yolculuk Maliyeti & Kişi Başı Paylaşım:** Gidilecek mesafe (`km`), tüketim (`L/100 km`) ve litre fiyatına göre toplam gereken yakıt (`L`), toplam tutar (`₺`) ve araçtaki yolcu sayısına göre **kişi başı düşen ücret (`₺/kişi`)**.
2. **Bütçe ile Menzil Hesabı:** *"1.500,00 ₺'lik yakıt alırsam kaç litre gelir ve tahmini kaç km yol yaparım?"*
3. **Kalan Depo Dolum Hesaplayıcı:** Depo kapasitesi ve mevcut doluluk yüzdesi kaydırıcısı (`%0 - %90`) ile depoyu tam doldurmak için gereken litre ve `₺` tutarı.

### V2-04: Görsel Analiz Grafikleri, İstasyon & Şoför Kıyaslaması
- Özel çizim yüksek performanslı yerel Flutter grafikleri (`CustomPainter`):
  - **Aylık Harcama Grafiği:** Son 6 ayın Yakıt ve Bakım/Masraf karşılaştırmalı çubuk grafiği (`1.000.000,00 ₺` TR formatlı).
  - **Tüketim (`L/100 km`) ve Birim Fiyat (`₺/L`) Trend Çizgisi:** Tüketimin ortalamaya göre yeşil (tasarruflu) / kehribar / kırmızı renk kodlu analizi.
  - **İstasyon Verimlilik Sıralaması:** Kayıt girilen istasyonların ortalama birim fiyatı ve o istasyondan alınan yakıtla elde edilen ortalama tüketim kıyaslaması.
  - **Şoför Performans Özeti:** Birden fazla sürücü varsa sürücü başına yapılan toplam yol (`km`), alınan yakıt (`L`) ve ortalama tüketim (`L/100 km`) tablosu.

### V2-05: Gece Sürüşü Koyu Tema (Dark Mode) & Ücretsiz CSV / JSON Dışa-İçe Aktarım
- Araç içinde gece kullanımında göz yormayan **"Gece Asfaltı" Koyu Tema (`AppTheme.dark()`)** ve tek dokunuşla tema geçişi (Sistem / Açık / Koyu).
- Hiçbir kayıt sınırı veya abonelik kilidi olmadan:
  - Muhasebe ve filo raporlaması için **Türkçe Excel uyumlu CSV dışa aktarma / kopyalama / paylaşma**,
  - Tam veri taşınabilirliği için **JSON Tam Yedek Dışa Aktarma ve İçe Aktarma (Restore)** + dış CSV yakıt kaydı içe aktarma.
