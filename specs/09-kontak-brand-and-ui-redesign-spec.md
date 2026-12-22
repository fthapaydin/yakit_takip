# 09 — "Kontak" Marka Kimliği ve Arayüz Yeniden Tasarım Şartnamesi (Brand & UI Overhaul Spec)

> **Not:** Buradaki renk, bileşen ve yerleşim kuralları [şartname 15](./15-v11-interface-redesign-spec.md) ile değişti. Belge geçmiş için duruyor.

## 1. Marka Kimliği: **Kontak**
Google Play Store'daki rakip incelemesinde mevcut uygulamaların tamamının jenerik isimler (*Yakıt Takip, Yakıt Hesapla, Fulldepo, Yakıt360, Yakıt Ofisi*) kullandığı görülmüştür.
- **Uygulama Adı:** **Kontak**
- **Konumlandırma:** Sürücü diline yakın, samimi, aracın yakıt, kadran, bakım ve masraf sicilini tek noktada tutan yalın yol defteri.
- **Logo & Uygulama İkonu:**
  - Koyu mat arduvaz-antrasit (`#141C24`) zemin üzerinde İsviçre saat/otomotiv göstergelerinden (Dieter Rams / klasik takometre) ilham alan minimalist kadran yayı,
  - Merkezinde yakıt damlası formuyla bütünleşen yanık bakır-kehribar (`#D46A1E`) kadran ibresi.
  - Yapay zeka klişesi olan neon parlamalar, mor/mavi gradyanlar, 3D plastik efektler ve logo içi yazılar kullanılmaz.

---

## 2. Canlı Emülatör Görsel Denetim Bulguları (Düzeltilecek Hatalar)
Android 15 (`1080x2400`) emülatör ekran görüntülerinde tespit edilen somut hatalar:
1. **Sağdan Taşma Hatası (`RIGHT OVERFLOWED BY 9.3 PIXELS`):**
   - `Analiz -> Hesapla -> Sefer Hesabı` sonuç kutusundaki `Row` bileşeni dar alanda `9.3 px` taşma üretmiştir.
2. **Orta Harften Kırılan `SegmentedButton` Sekmeleri:**
   - Material 3 `SegmentedButton` bileşeni seçildiğinde soluna onay (`✓`) ikonu eklediği için 4'lü sekmede `"Fiyatl / ar"`, `"Hesa / pla"`, `"CSV/ / Yedek"` şeklinde kelimeleri ortadan ikiye bölmüştür.
   - Ayrıca varsayılan soluk mavi (`#D4E4F8`) dolgu rengi uygulamanın sıcak taş/kehribar kimliğiyle uyumsuzdur.
3. **"Yapay Zeka Şablonu" Hissi Veren Unsurlar:**
   - Alt menüdeki `Analiz` ikonunun yapay zeka yıldız/parıltı (`Icons.insights` ✨) sembolü taşıması.
   - `Hesapla` sekmesinde `"1. ... 2. ... 3. ... 4. ... 5. ..."` şeklinde numaralandırılmış 5 ayrı kartın ders kitabı / sohbet botu çıktısı gibi alt alta yığılması.
   - Her kartın altında 2–3 cümlelik öğretici açıklama paragraflarının (*"Araçlarınızın yakıt alımlarını...", "Herhangi iki alanı girdiğinizde...", "Yukarıdaki depo doluluğuna göre..."*) yer alması.
4. **Boş Ekran (Empty State) ve Koyu Tema Kontrast Eksikleri:**
   - Araç eklenmemişken `Bakım` ve `Dışa Aktar` sekmelerinde aksiyon butonu olmadan düz metin gösterilmesi.
   - Koyu temada (`ThemeMode.dark`) sabit açık gri (`AppColors.surfaceMuted`) ve koyu mürekkep (`AppColors.ink`) renklerinin bazı kartlarda kontrast kaybına yol açması.

---

## 3. Yeni Tasarım Kuralları

### Kural 1 — "Sıfır Açıklama Kalabalığı" (Micro-Copy Disiplini)
- Form ve kart başlıkları **en fazla 2–4 kelimeden** oluşur (`Kadran`, `Yakıt & Tutar`, `Yolculuk`, `Pompa Fiyatları`).
- Kullanıcının zaten anladığı akışları anlatan açıklama cümleleri kaldırılır; yalnızca veri veya tek satırlık net durum etiketi gösterilir.

### Kural 2 — Özel Sekme Çubuğu (`KontakTrackTabs`) ve İkonografi
- Tüm `SegmentedButton` kullanımları kaldırılarak yerine kelime kırmayan, onay ikonuyla metni sıkıştırmayan, taş/antrasit dokulu özel **`KontakTrackTabs`** bileşeni kullanılır.
- Alt navigasyondaki `Icons.insights` (✨) kaldırılır; yerine net mekanik gösterge çubuğu (`Icons.equalizer_rounded`) ve **`Rapor`** etiketi getirilir.

### Kural 3 — Birleşik Enstrüman Tarzı "Rapor" Ekranı
- **Hesaplayıcı:** 5 kartı alt alta yığmak yerine üstte yatay mod seçici (`Yolculuk` • `Bütçe` • `Depo` • `Zam Farkı` • `Sefer`) bulunan **tek bir odaklanmış hesaplama konsolu** olarak çalışır. Sonuç alanı dikey hiyerarşiyle tasarlanarak milyonluk rakamlarda (`10.000.000,00 ₺`) bile taşma yapmaz.
- **Grafikler:** Yatay kılavuz çizgili, net sütun/nokta hizalı ve tek bakışta okunan yalın finansal/tüketim kartlarına dönüştürülür.
- **Koyu Tema Uyumu:** Tüm yüzey, kenarlık ve rozet renkleri `KontakTokens.of(context)` üzerinden aktif temaya (`Açık` / `Koyu`) göre dinamik üretilir.
