# 12 — V8 Tek Tuşla PDF Muhasebe & Filo Raporu Şartnamesi

## 1. Amaç
CSV/JSON ve metin karnesine ek olarak, muhasebeciye veya yönetime **WhatsApp / E-posta / Drive** ile doğrudan gönderilebilecek, plaka bazlı yakıt + masraf + km maliyeti + **UTTS %20 KDV** tablosu içeren tek sayfalık (gerekirse çok sayfalı) A4 PDF rapor.

## 2. Kullanıcı Akışı
`Rapor & Araçlar → Aktarım → PDF Muhasebe & Filo Raporu`
1. Dönem: **Bu Ay** / **Geçen Ay** (varsayılan — muhasebe kapanışı) / **Yıl Başından**.
2. Kapsam (2+ araç varsa): **Tüm filo** veya **Yalnızca seçili araç**.
3. Seçenekler: *Yakıt alım dökümünü ekle*, *Plakaları maskele* (`34 *** 23`).
4. **PDF Oluştur ve Paylaş** → sistem paylaşım sayfası (WhatsApp, Gmail, Outlook, Drive…). Paylaşım metninde genel toplam ve indirilebilir KDV özeti bulunur.

## 3. Hesap Kuralları (`FleetReportBuilder`)
- Her aracın **tüm** kayıtları analiz edilir, sonra döneme göre süzülür. Böylece dönemin ilk dolumunun mesafesi, dönem öncesindeki son kayda göre doğru hesaplanır.
- Aracın ilk (taban) kaydı mesafe üretmez.
- `Mesafe` = dönemdeki dolumların `distanceDeltaKm` toplamı.
- `L/100 km` = (mesafe üreten dolumların litresi) / mesafe × 100.
- `Diğer Masraf` = dönemdeki masraf kayıtlarının toplamı.
- `TL/km` = (yakıt + diğer masraf) / mesafe.
- **UTTS KDV:** yalnızca `isUttsVerified` fişlerde; `Matrah = Tutar / 1,20`, `KDV = Tutar − Matrah`.
- Satırlar toplam maliyete göre azalan; döküm tarih sırasına göre artan sıralanır.

## 4. PDF Biçimi (`PdfReportService`)
- A4 yatay, başlık: rapor adı, kullanıcı/şirket adı, dönem, üretim zamanı.
- KPI şeridi: Araç, Toplam Mesafe, Toplam Yakıt, Yakıt Gideri, Diğer Masraf, Genel Toplam, Maliyet/km.
- Tablolar: Plaka Bazlı Özet (+TOPLAM), UTTS %20 KDV Ayrıştırması (+TOPLAM), isteğe bağlı Yakıt Alım Dökümü.
- Alt bilgi: "Bilgi amaçlıdır, resmi muhasebe kaydı yerine geçmez." + sayfa numarası.
- **Font:** Türkçe karakterler için gömülü **PT Sans** (`assets/fonts`, ParaType serbest lisansı). Fontta ₺ glifi olmadığından tutarlar `1.234,56 TL` biçimindedir. Türkiye sayı standardı (Anayasa §2) korunur.

## 5. Gizlilik
- PDF uygulamanın özel **geçici** dizinine (`getTemporaryDirectory()/reports`) yazılır; galeriye veya ortak belleğe kaydedilmez.
- Plaka maskeleme seçeneği; kadran/fiş görselleri PDF'e eklenmez.
- (V7 ile birlikte) CSV/JSON yedekleri artık **panoya otomatik kopyalanmaz**.

## 6. Kabul Kriterleri
`test/domain/v8_pdf_report_test.dart`: dönem dışı kayıt/masraf hariç tutma, dönem başı mesafesi, taban kayıt, UTTS KDV, filo toplamları, "Geçen Ay" sınırları, Türkçe adla geçerli `%PDF-` çıktısı.
