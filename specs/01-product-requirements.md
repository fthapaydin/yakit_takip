# 01 — Ürün Gereksinimleri Şartnamesi (Product Requirements Spec)

## 1. Ürün Özeti ve Çözülen Problem
Araç sahiplerinin (şahsi kullanımda) veya araçlarını şoförlere teslim eden yöneticilerin, her yakıt (benzin, motorin, LPG) alımında:
1. Kadran (kilometre sayacı) ekran görüntüsünü / fotoğrafını yükleyerek ya da elle kilometre girerek,
2. Alınan yakıt miktarını (litre) ve tutarını kaydederek,
3. Bir sonraki yakıt alımında **önceki alımdan bu yana kaç kilometre yol yapıldığını**, **yakıt ve maliyet farkının ne kadar olduğunu**, **100 km'deki ortalama tüketimi (L/100 km)** ve **kilometre başına maliyeti (TL/km)** şeffaf biçimde görmesini sağlayan mobil uygulamadır.

## 2. Kullanıcı Profilleri ve Kullanım Modları
1. **Şahsi Araç Sahibi (Birincil Öncelik):**
   - Uygulamaya kayıt olup giriş yaptıktan sonra doğrudan kendi aracını ekler ve saniyeler içinde yakıt/kadran kaydı girmeye başlar. Ekstra rol karmaşasıyla karşılaşmaz.
2. **Şoför / Ekip Takibi (Genişletilebilir Mod):**
   - Kullanıcı dilerse aracına şoför(ler) tanımlayabilir ve her yakıt kaydında yakıtı alan kişiyi ("Kendim" veya kayıtlı bir şoför, örn. "Ahmet Yılmaz") seçebilir.
   - Böylece şoförün gönderdiği kadran fotoğrafı sisteme işlendiğinde, o şoförün iki yakıt alımı arasında kaç km yaptığı ve tüketim farkı net olarak izlenir.

## 3. Fonksiyonel Gereksinimler

### FR-01: Kimlik Doğrulama ve Hesap Güvenliği
- **Kayıt Ol (Sign Up):** Ad Soyad, E-posta adresi, güçlü şifre, şifre tekrarı ve hesap kurtarma anahtarı/sorusu ile kayıt.
- **Giriş Yap (Sign In):** E-posta ve şifre ile güvenli oturum açma, hatalı deneme sınırlaması, oturum hatırlama.
- **Şifremi Unuttum (Forgot Password):** Kayıtlı e-posta ve kurtarma doğrulaması (bulut modunda sıfırlama kodu) üzerinden yeni güçlü şifre belirleme.
- **Çıkış Yap (Sign Out) & Şifre Değiştirme:** Aktif oturumu güvenli biçimde sonlandırma ve mevcut şifreyi doğrulayarak şifre güncelleme.

### FR-02: Araç ve Şoför Yönetimi
- Araç ekleme/düzenleme: Araç adı/marka-model (örn. `VW Passat 2.0 TDI`), plaka (örn. `34 ABC 123`), yakıt tipi (`Motorin`, `Benzin`, `LPG`), depo kapasitesi (opsiyonel, doğrulama sınırı için) ve başlangıç kilometresi.
- İsteğe bağlı şoför listesi tanımlama (Ad Soyad, Telefon/Not) ve yakıt kayıtlarını şoföre göre filtreleyebilme.

### FR-03: Kadran Fotoğrafı & Cihaz İçi OCR ile Kilometre Girişi
- Kullanıcı yakıt kaydı eklerken:
  - **Kamera ile çekim** veya **Galeriden ekran görüntüsü/fotoğraf seçimi** yapabilir (ör. WhatsApp'tan şoförün attığı kadran görüntüsü).
  - Görüntü seçildiğinde cihaz içi **Google ML Kit Text Recognition** çalışır ve fotoğraftaki olası kilometre sayılarını (örn. `142.850`) tespit edip tıklanabilir öneri çipleri olarak sunar ve alanı otomatik doldurur.
  - Kullanıcı okunan değeri onaylayabilir, klavyeyle düzeltebilir veya hiç fotoğraf yüklemeden **doğrudan elle** kilometre girebilir.
  - Yüklenen kadran görüntüsü kayda kanıt olarak eklenir; geçmişte tam ekran yakınlaştırılarak incelenebilir.

### FR-04: Yakıt Alımı ve Akıllı Üçlü Hesaplama
- Giriş alanları:
  - **Kadran Kilometresi (km)**
  - **Alınan Yakıt Miktarı (Litre)**
  - **Litre Birim Fiyatı (TL/L)**
  - **Toplam Ödenen Tutar (TL)**
  - **Dolum Durumu:** Tam Depo (varsayılan) / Kısmi Alım
  - **Tarih & Saat**, **İstasyon / Not**, **Sürücü** (şoför varsa)
- Litre, Birim Fiyat ve Toplam Tutar alanlarından herhangi ikisi girildiğinde üçüncüsü otomatik hesaplanır.

### FR-05: Fark, Mesafe ve Tüketim Analizi
- **İlk Kayıt:** Başlangıç referans noktası olarak işaretlenir (`Başlangıç Kadranı`).
- **Sonraki Her Kayıt:** Bir önceki kayda kıyasla otomatik olarak şunları üretir ve ekranda vurgular:
  1. **Yapılan Yol (KM Farkı):** `Yeni KM - Önceki KM` (Örn: `+685 km yol yapıldı`)
  2. **Miktar ve Tutar Farkı:** Önceki yakıt alışına göre litre farkı (`+4,20 L` / `-2,15 L`) ve toplam tutar farkı (`+210,50 ₺`)
  3. **Ortalama Tüketim:** `100 km`'de yakılan litre (`L/100 km`) ve bir önceki periyoda göre tüketim değişimi (`-0,40 L/100 km daha tasarruflu` veya `+0,65 L/100 km artış`)
  4. **Kilometre Maliyeti:** `1 km` başına düşen yakıt maliyeti (`TL/km`)
