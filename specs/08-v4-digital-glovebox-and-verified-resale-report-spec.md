# 08 — V4 Dijital Torpido Gözü, Lastik Sicili ve Doğrulanmış Ekspertiz Karnesi Şartnamesi

Bu şartname, araştırma listesindeki kalan özgün modülleri (**Dijital Torpido & Lastik/Yağ/Poliçe Sicili** ve **İkinci El Satış / Doğrulanmış KM & Bakım Ekspertiz Karnesi**) tanımlar.

## 1. Dijital Torpido Gözü ve Lastik / Sıvı Sicili (`vehicle_glovebox_profiles`)
Araç sahiplerinin sanayide, lastikçide veya yol yardım anında ihtiyaç duyduğu tüm teknik ve acil durum bilgilerini tek kartta saklar:
- **Motor & Sıvı Spesifikasyonları:** Motor yağı viskozitesi / kodu (örn. `5W-30 Tam Sentetik LL-04`), yağ kapasitesi (`L`), antifriz / şanzıman notu, silecek ölçüsü veya parça kodları.
- **Yazlık / Kışlık Lastik Takibi:**
  - Aktif lastik seti (`Yazlık`, `Kışlık`, `4 Mevsim`),
  - Lastik ebadı ve önerilen basınç (örn. `215/55 R17 • Ön 34 / Arka 34 PSI`),
  - Son lastik değişim kilometresi (`tireMountedAtKm`) → Aracın güncel kadranından otomatik çıkarılarak **mevcut lastik setiyle kaç km yol yapıldığı** canlı gösterilir (`Bu lastik setiyle 14.250 km yapıldı`).
- **Sigorta, Kasko & Acil Yol Yardım:**
  - Sigorta / Kasko şirketi ve poliçe numarası,
  - Acil çekici / asistans telefon numarası ve akü takılış tarihi.

## 2. İkinci El Satış & "Doğrulanmış KM / Ekspertiz Sicil Karnesi" (`VerifiedVehiclePassportService`)
Aracı satarken alıcıya veya filo denetçisine tek dokunuşla sunulabilen ve panoya / dosyaya aktarılabilen doğrulanmış araç özeti:
1. **Kadran Fotoğraf Kanıt Oranı:** Toplam yakıt/kadran kayıtlarının kaç tanesinin fotoğraflı olduğu ve ilk kayıttan son kayda kadar **hiçbir kilometre geri düşüşü olmadan** kronolojik doğrulandığı bilgisi.
2. **Gerçek Uzun Dönem Tüketim Karnesi:** Genel ortalama (`L/100 km`), şehir içi ve uzun yol kırılımı.
3. **Kayıtlı Bakım ve Servis Geçmişi:** Yapılan periyodik bakımlar ve tarih/kilometre dökümü.
4. **Gizlilik Modu (`hideFinancialAmounts`):** Alıcıya rapor paylaşırken ödenen `₺` tutarlarını ve plakayı isteğe bağlı maskeleyip yalnızca kilometre doğruluğunu, tüketimi ve yapılan bakımları gösterme özelliği.
