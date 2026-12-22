# 07 — V3 Özgün Özellikler ve Bölgesel Akaryakıt Fiyatları API Şartnamesi

Bu şartname; klasik yakıt takip uygulamalarında bulunmayan ileri seviye algoritmaları ve Türkiye il/ilçe akaryakıt fiyatları entegrasyon mimarisini tanımlar.

---

## 1. "Yakıt Işığı Yandı" (Yedek Depo / Reserve Checkpoint) Kısmi Alım Algoritması
- **Problem:** Kısmi yakıt alan (`500 ₺` / `1.000 ₺` yükleyen) kullanıcılar depoyu ağzına kadar doldurmadığında klasik uygulamalar `L/100 km` tüketimini yanlış hesaplar veya hiç hesaplayamaz.
- **Çözüm (`isReserveLightOn`):**
  - Yakıt giriş ekranında `Kısmi Alım` seçildiğinde **"Yakıt Işığı Yandığında Aldım (Yedek Depo Referansı)"** seçeneği aktifleşir.
  - İki `Yakıt Işığı Yandı` kaydı $R_a$ ve $R_b$ ($b > a$) arasında depodaki başlangıç yakıt seviyesi aynı rezerve eşiğindedir (~6-8 L).
  - Dolayısıyla bu aralıkta tüketilen gerçek yakıt miktarı:
    $$L_{\text{gerçek}} = \sum_{k = a}^{b - 1} L_k$$
    *(Not: $R_a$'da ışık yandığında alınan yakıt ve aradaki ara kısmi alımlar, $R_b$'de tekrar ışık yanana kadar tamamen yakılmıştır!)*
  - Yapılan yol $\Delta \text{km} = \text{km}_b - \text{km}_a$ olduğundan, depo hiç fullenmese bile gerçek tüketim:
    $$C_{a \to b} = \frac{\sum_{k = a}^{b - 1} L_k}{\text{km}_b - \text{km}_a} \times 100$$
    formülüyle yüksek doğrulukla hesaplanır ve kartta `Yedek Depo (Işık→Işık) Hesabı` rozetiyle gösterilir.

---

## 2. Akıllı Suistimal, Kaçak Yakıt & Arıza Erken Uyarı Dedektörü (`FraudAndAnomalyDetector`)
Her yakıt kaydı analiz edilirken aşağıdaki güvenlik ve mekanik sağlık denetimleri otomatik çalıştırılır:
1. **Tüketim Sıçraması (%25+ Sapma):** Aracın geçmiş ortalama tüketiminden `%25` ve üzeri yüksek tüketim tespit edilirse (örn. `6,50 L/100 km` yerine `9,40 L/100 km`):
   - *Uyarı:* `"Anormal Tüketim Artışı (+%44,6): Rölantide uzun bekleme, yakıt suistimali veya enjektör/sensör arızası kontrol edilmeli."`
2. **Depo Kapasitesi Aşımı:** Girilen litre aracın tanımlı depo kapasitesini aşıyorsa (`liters > tankCapacity * 1.05`):
   - *Uyarı:* `"Depo Kapasitesi Aşımı: Aracın deposu (60,00 L) üzerinde yakıt fişi girildi (bidon/farklı araç şüphesi)."`
3. **Eski Kadran / Fiş Görüntüsü Tespiti (Görsel Tarih Doğrulaması):**
   - Yüklenen fotoğrafın çekim/değiştirilme zamanı ile beyan edilen yakıt alım tarihi arasında **48 saatten fazla fark** varsa:
   - *Uyarı:* `"Görsel Zaman Uyumsuzluğu: Yüklenen kadran fotoğrafının tarihi kayıt tarihinden X gün eski görünüyor."`
4. **Şüpheli Kısa Mesafe / Yüksek Dolum:** İki tam dolum arasında çok kısa mesafe (`< 50 km`) yapılmasına rağmen yüksek litre (`> 20 L`) alınması.

---

## 3. Türkiye UTTS & Muhasebe KDV (%20) Raporu + Zam Kuyruk Simülatörü + Sürüş Koşulu / Sefer
1. **UTTS & %20 KDV Muhasebe Ayrıştırması (`isUttsVerified`):**
   - Kayıtlarda **UTTS (Ulusal Taşıt Tanıma Sistemi) Fişi** işareti ve sürüş koşulu (`Şehir İçi`, `Uzun Yol`, `Karma`) seçimi bulunur.
   - Analiz ve CSV dışa aktarım ekranında işletme/şirket araçları için otomatik **KDV Hariç Net Matrah (`Tutar / 1,20`)** ve **İndirilebilir %20 KDV Tutarı (`Tutar - Matrah`)** tablosu üretilir.
2. **Zam / İndirim Kuyruk Değeri Simülatörü:**
   - *"Bu gece litreye +2,15 ₺ zam bekleniyor"* senaryosunda aracın kalan depo boşluğuna göre:
     - **Zam öncesi doldurursan net kazancın (`₺`)** ve **İndirim beklersen net kazancın (`₺`)** saniyesinde hesaplanır (*"42,00 L boşluk için net fark: 90,30 ₺"*).
3. **Sefer / Görev Kârlılık Hesaplayıcı & Şehir İçi / Uzun Yol Tüketim Kıyaslaması:**
   - Başlangıç KM, Bitiş KM, HGS/Köprü gideri ve Sefer Geliri girilerek tek seferin net yakıt maliyeti ve net kârı (`₺`) hesaplanır; ayrıca `Şehir İçi` ve `Uzun Yol` dolumlarının ortalama tüketim farkı raporlanır.

---

## 4. Türkiye İl / İlçe Bölgesel Akaryakıt Fiyatları API Mimarisi
Türkiye'de EPDK doğrudan son kullanıcı mobil uygulamaları için açık/ücretsiz bir JSON REST uç noktası sunmamaktadır; dağıtıcı siteleri (Opet, Petrol Ofisi, Shell, Aytemiz, TP) ise doğrudan istemci isteklerini CORS/WAF ile kısıtlar. En güvenli ve sürdürülebilir üretim mimarisi **3 katmanlı Hibrit Proxy** yapısıdır:

1. **Katman 1 — Kendi Backend Proxy Uç Noktamız (`GET /api/v1/fuel-prices?city=istanbul`):**
   - Sunucu tarafında `COLLECTAPI_KEY` ortam değişkeni tanımlandığında doğrudan **CollectAPI (`https://api.collectapi.com/gasPrice/turkeyGasoline`, `turkeyDiesel`, `turkeyLpg`)** servisinden il/ilçe bazlı güncel dağıtıcı fiyatlarını çeker, 6 saat süreyle önbelleğe (cache) alır ve API anahtarını mobil istemcide asla ifşa etmez.
2. **Katman 2 — Kullanıcıların Kendi Girdiği İstasyon Kayıtları (Kitle Kaynaklı Gerçek Pompa Fiyatı):**
   - Uygulamada yakıt kaydı girilirken yazılan istasyon ve birim fiyatlar yerel istasyon fiyat listesini anında günceller.
3. **~~Katman 3 — Çevrimdışı Türkiye Büyükşehir & Dağıtıcı Karşılaştırma Referans Motoru~~ (V7'de kaldırıldı — uydurma fiyat üretiyordu; bkz. [`11`](./11-v7-nearby-prices-and-security-hardening-spec.md) §1.4):**
   - API anahtarı henüz girilmemişken bile seçilen şehir için büyük dağıtıcıların (TP, Aytemiz, Lukoil, Petrol Ofisi, Opet, Shell) fiyat makasını ve **"En ucuz istasyondan 1 depo (55 L) alımda kaç ₺ tasarruf edileceğini"** gösterir; ayarlardan CollectAPI anahtarı veya Backend adresi girildiğinde canlı veriye geçer.
