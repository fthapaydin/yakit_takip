# 04 — Arayüz ve Kullanıcı Deneyimi Şartnamesi (UI/UX Design Spec)

> **Not:** Buradaki renk, bileşen ve yerleşim kuralları [şartname 15](./15-v11-interface-redesign-spec.md) ile değişti. Belge geçmiş için duruyor.

## 1. Tasarım Felsefesi: "Yol Defteri" (Editorial Automotive Utility)
Arayüz, yapay zeka şablonlarında sık görülen parlak mor/mavi gradyanlardan, gereksiz gölgelerden ve süslü ikon yığınlarından bilinçli olarak uzak durur. İlhamını klasik araç yol bilgisayarlarının okunaklılığından ve düzenli bir muhasebe defterinin netliğinden alır.

### Renk Sistemi
- **Ana Zemin (`Background`):** `#F5F4F0` (Sıcak kırık beyaz / mat kağıt — göz yormaz)
- **Kart Yüzeyi (`Surface`):** `#FFFFFF` (İnce `1px` `#E4E2DC` kenarlıkla, abartılı gölge olmadan)
- **Birincil Koyu Ton (`Primary Ink / Slate`):** `#18222D` (Derin arduvaz lacivert-antrasit)
- **Vurgu Rengi (`Fuel Amber`):** `#C86419` (Yakıt/istasyon kehribarı — ana aksiyon ve önemli fark vurguları)
- **Olumlu / Tasarruf (`Success`):** `#1F6E43` (Koyu orman yeşili)
- **Uyarı / Tüketim Artışı (`Warning/Alert`):** `#B83A2D` (Kiremit kırmızısı)
- **İkincil Metin (`Muted`):** `#5E6670`

### Tipografi ve Rakam Kuralları
- Başlıklar ve gövde metni yüksek okunaklılığa sahip temiz sans-serif yapıda, tüm rakam gösterimleri ise **`FontFeature.tabularFigures()`** aktif edilerek hizalı sunulur.
- Kilometre sayacı görünümü gerçek kadran hissi veren koyu arduvaz kutu içinde net basamak ayrımlarıyla (`142.850 km`) yer alır.

## 2. Temel Ekranlar ve Akış

### 1. Giriş, Kayıt ve Şifremi Unuttum Ekranları
- Sade, güven veren üst başlık ve net form alanları.
- Kayıt ve şifre yenileme ekranında 5 maddelik canlı şifre güç kontrol listesi (8+ karakter, büyük harf, küçük harf, rakam, özel karakter).
- Kayıt tamamlandığında veya ayarlardan kullanıcının şifre sıfırlamada kullanabileceği **Kurtarma Kodu** net şekilde gösterilir.

### 2. Ana Panel (Özet & Son Fark Kartı)
- Üstte **Araç Seçici** (şahsi kullanımda tek araç seçili gelir, birden fazla araç varsa tek dokunuşla geçiş yapılır).
- **Son Kadran & Son İki Alım Fark Kartı (En Önemli Alan):**
  - Son kadran kilometresi (`143.520 km`)
  - Bir önceki alımdan bu yana **Yapılan Yol (`+670 km`)**
  - Son alınan yakıt (`44,20 L` • `2.070,77 ₺`) ve önceki alıma göre farkı (`-3,80 L` / `-178,03 ₺`)
  - Bu periyottaki ortalama tüketim (`6,60 L/100 km`) ve km maliyeti (`3,09 ₺/km`)
- Alt kısımda toplam özet şeritleri (Toplam yapılan KM, Toplam alınan Litre, Toplam Harcama — tamamı `1.250.400,50 ₺` formatında) ve son kayıtlar listesi.

### 3. Yakıt & Kadran Kaydı Ekleme Ekranı
1. **Kadran Fotoğrafı Bölümü:**
   - "Fotoğraf Çek" veya "Galeriden Seç" (şoförün gönderdiği ekran görüntüsü için).
   - Fotoğraf seçildiği anda OCR çalışır; tespit edilen sayılar (örn. `143.520 km`) tek dokunuşluk öneri olarak çıkar ve kadran kutusuna yerleşir.
   - Kullanıcı fotoğraf yüklemeden de doğrudan kadran kutusuna elle yazabilir.
2. **Canlı Önceki Kayıt Kıyas Şeridi:**
   - Kullanıcı yeni kilometreyi yazdığı anda kutunun hemen altında canlı olarak: *"Önceki kayıt: 142.850 km → Yapılan yol: **+670 km**"* bilgisi belirir! Hatalı/düşük km girerse anında kırmızı uyarı verir.
3. **Yakıt Miktarı ve Tutar Bölümü:**
   - `Alınan Miktar (Litre)`, `Birim Fiyat (TL/L)` ve `Toplam Tutar (TL)` kutuları. İkisi girilince üçüncüsü otomatik hesaplanır.
   - Tam Depo / Kısmi Alım seçimi, Yakıtı Alan Sürücü (şoför tanımlıysa) ve İstasyon/Not alanı.

### 4. Geçmiş & Karşılaştırma Detay Ekranı
- Şoföre veya tarih aralığına göre filtreleme.
- Her kartta kadran küçük resmi (tıklanınca tam ekran yakınlaştırmalı kanıt fotoğrafı), yapılan km farkı, litre/tutar farkı ve tüketim değişimi.

### 5. Araçlar, Şoförler ve Hesap Ayarları Ekranı
- Araç ekleme/düzenleme, araca şoför ekleme, şifre değiştirme, bağlantı modu bilgisi ve güvenli çıkış.
