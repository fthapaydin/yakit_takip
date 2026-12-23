# 02 — Alan Kuralları, Hesaplamalar ve Doğrulama Şartnamesi (Domain & Validation Spec)

## 1. Türkiye (`tr_TR`) Rakam ve Para Biçimlendirme Kuralları

| Veri Türü | Ondalık Basamak | Örnek Gösterim | Açıklama |
| :--- | :---: | :--- | :--- |
| Kilometre (Kadran / Fark) | `0` | `1.245.680 km` / `+742 km` | Binlik ayraç nokta (`.`), tam sayı |
| Yakıt Miktarı (Litre) | `2` | `48,50 L` | Binlik nokta, ondalık virgül (`,`) |
| Birim Fiyat (TL/L) | `2` | `46,85 ₺/L` | Binlik nokta, ondalık virgül (`,`) |
| Toplam Tutar (TL) | `2` | `1.000.000,00 ₺` | Altı sıfır ve tüm binlik noktalar tam gösterilir |
| Ortalama Tüketim | `2` | `6,45 L/100 km` | Ondalık virgül |
| KM Başına Maliyet | `2` | `3,02 ₺/km` | Ondalık virgül |

### Canlı Giriş Biçimlendirici (`TrNumberInputFormatter`) Kuralları
1. Kullanıcı tam sayı (kilometre) yazarken `1000000` tuşladığında giriş kutusunda anında `1.000.000` görünür.
2. Ondalıklı alanlarda (Litre, Fiyat, Tutar) hem virgül (`,`) hem de klavyedeki nokta (`.`) tuşu ondalık ayraç olarak akıllıca virgüle dönüştürülür (maksimum 2 ondalık basamak), tam kısım ise üçerli gruplar halinde nokta ile ayrılır (`1250,50` -> `1.250,50`).
3. Yapıştırılan metinlerdeki (`paste`) para birimi sembolleri ve boşluklar temizlenip güvenli şekilde parse edilir.

## 2. Kimlik ve Şifre Doğrulama Kuralları
- **E-posta:** Geçerli RFC uyumlu e-posta formatı, küçük harfe normalize edilir (`trim` + `toLowerCase`).
- **Şifre Politikası (Zorunlu):**
  - En az **8**, en fazla **64** karakter
  - En az **1 büyük harf** (`A-Z`, Türkçe büyük harfler dahil)
  - En az **1 küçük harf** (`a-z`, Türkçe küçük harfler dahil)
  - En az **1 rakam** (`0-9`)
  - En az **1 özel karakter** (`!@#$%^&*(),.?":{}|<>_-+=[]/\~`)
  - Yaygın zayıf kalıplar (`123456`, `qwerty`, e-posta ön ekiyle aynı şifre) reddedilir.
- Kayıt ve şifre yenileme ekranında bu kurallar kullanıcı yazarken canlı kontrol listesiyle gösterilir.

## 3. Miktar ve Kadran Doğrulama Kuralları (Validation Rules)
1. **Kadran Kilometresi (`odometerKm`):**
   - Zorunlu alan; tam sayı; `0 <= odometerKm <= 9.999.999`.
   - **Kronolojik Tutarlılık Kuralı:**
     - Kendisinden önceki tarihteki kaydın kilometresinden **büyük olmalıdır** (`odometerKm > prevRecord.odometerKm`). Eşit veya küçükse kayıt engellenir ve açık hata mesajı verilir: *"Girilen kilometre (142.100 km), bir önceki kayıttan (142.300 km) düşük veya eşit olamaz."*
     - Geçmiş tarihli ara kayıt ekleniyorsa kendisinden sonraki kaydın kilometresinden de **küçük olmalıdır** (`odometerKm < nextRecord.odometerKm`).
     - LPG + benzinli araçta aynı kilometrede öbür yakıtın dolumu kabul edilir (spec 24 §6).
   - **Anomali Uyarısı (Yumuşak Kontrol):** İki yakıt alımı arasındaki fark `2.500 km` üzerindeyse kullanıcıya *"Son alımdan bu yana 3.400 km fark görünüyor. Kadran değerinin doğru olduğundan emin misiniz?"* onay diyaloğu gösterilir.
2. **Yakıt Miktarı (`liters`):**
   - Zorunlu alan; `0,50 L <= liters <= 1.500,00 L`.
   - Aracın tanımlı bir depo kapasitesi varsa (örn. `60 L`) ve girilen miktar kapasitenin `%15` fazlasını aşıyorsa kullanıcıya onay uyarısı gösterilir.
3. **Birim Fiyat (`pricePerLiter`) ve Toplam Tutar (`totalCost`):**
   - `1,00 ₺ <= pricePerLiter <= 500,00 ₺`
   - `1,00 ₺ <= totalCost <= 10.000.000,00 ₺`
   - Üçlü tutarlılık: `|liters * pricePerLiter - totalCost| <= max(1,00 ₺, totalCost * 0,01)` (pompa yuvarlama farklarına `%1` veya `1 ₺` tolerans tanınır; aşarsa kullanıcı uyarılır).

## 4. Hesaplama Formülleri
Kronolojik sıralı kayıtlar $R_1, R_2, \dots, R_n$ için ($n \ge 2$):
- **Yapılan Kilometre ($\Delta \text{km}_n$):**
  $$\Delta \text{km}_n = \text{km}_n - \text{km}_{n-1}$$
- **Alınan Miktar Farkı ($\Delta L_n$):**
  $$\Delta L_n = L_n - L_{n-1}$$
- **Ödenen Tutar Farkı ($\Delta T_n$):**
  $$\Delta T_n = T_n - T_{n-1}$$
- **100 KM Ortalama Yakıt Tüketimi ($C_n$):**
  - Tam depo alımda: $C_n = \frac{L_n}{\Delta \text{km}_n} \times 100$
  - Kısmi alımlar birikmişse: Son tam depodan bu tam depoya kadar alınan toplam litre / toplam yapılan km $\times 100$; henüz tam depo referansı yoksa anlık periyot karşılığı olarak hesaplanır ve etiketi belirtilir.
- **KM Başına Yakıt Maliyeti ($M_n$):**
  $$M_n = \frac{T_n}{\Delta \text{km}_n}$$
