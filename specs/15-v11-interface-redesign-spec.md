# 15 — V11 Arayüz Yenileme

Bu belge, spec 04 ve 09'daki renk, bileşen ve yerleşim kurallarının yerine geçer. Veri, hesap ve güvenlik kuralları değişmez.

## 1. Neden

Önceki tasarım (krem zemin + turuncu vurgu + koyu lacivert kart, her bilgi için ayrı yuvarlak kart, kalın küçük başlıklar) hazır şablon izlenimi veriyordu. Ekranlarda gereğinden fazla açıklama, etiket ve ikon vardı; "Yakıt Ekle" düğmesi listedeki rakamların üstünü kapatıyordu.

## 2. Yön

Araçtan gelen üç somut öğe: **mekanik kilometre sayacı**, **Türk plakası**, **yol işareti sarısı**. Geri kalan her şey sessiz bir defterdir.

| Rol | Açık | Koyu |
|---|---|---|
| Zemin | `#E9EEEF` | `#07191D` |
| Yüzey | `#FFFFFF` | `#0F272D` |
| Üst panel (petrol) | `#0B4450` | `#0B343D` |
| Metin / ikincil / soluk | `#0C2429` / `#47636A` / `#577077` | `#E6F0F1` / `#9DB8BD` / `#7F9CA2` |
| Bağlantı ve seçim (petrol) | `#0B5563` | `#7CC7D2` |
| Sinyal sarısı (yalnızca ana düğme ve seçili sekme) | `#FFC21A` | `#FFC21A` |
| İyi / dikkat / kötü | `#2F6B1F` / `#7A5200` / `#AD3218` | `#A5CF7E` / `#FFCE56` / `#F59077` |

Tüm metin çiftleri en az 4,5:1 kontrast taşır. Sarı, metin rengi olarak açık zeminde kullanılmaz.

## 3. Kurallar

1. **Kart yığını yok.** Bilgi, ekranı kenardan kenara kaplayan düz bantlarda, ince çizgiyle ayrılmış satırlar halinde durur.
2. **Bir ekranda tek sarı düğme** vardır. İçeriğin üstünde yüzen düğme yoktur.
3. **Ayrıntı istendiğinde açılır.** Listede tarih, yer, tutar, tüketim görünür; satıra dokununca kalan bilgi ve Düzenle/Sil gelir.
4. **Açıklama cümlesi yazılmaz.** Yalnızca veri kaybını önleyen veya geri alınamaz sonucu anlatan metin kalır (kurtarma anahtarı, silme onayı).
5. **Boş değer gösterilmez.** Verisi olmayan satır ("—", "0,00 ₺") listeye girmez.
6. **Uydurma değer yok.** Hesaplayıcı yalnızca aracın kendi kayıtlarından dolar; kayıt yoksa alan boştur.
7. Başlıklar cümle düzenindedir ("Gider ekle"), büyük harfli etiket kullanılmaz.
8. Yazı tipi Inter olarak kalır; rakamlar sabit genişliktedir.

## 4. Düzeltilen hatalar

- Ana ekrandaki hatırlatıcı en acil olanı değil, son ekleneni gösteriyordu.
- Alt pencerelerdeki (hatırlatıcı, gider, araç, sürücü, şifre, veri kaynağı) hata mesajları pencerenin arkasında kalıyor, görünmüyordu.
- "Sistem" görünüm seçimi uygulama yeniden açılınca "Açık"a dönüyordu.
- Elektrikli araçta miktar ve tüketim "L" ile yazılıyordu.
- Hesaplayıcı araç değişince eski aracın değerlerini tutuyor, örnek rakamları gerçekmiş gibi gösteriyordu.
- Arama Türkçe "İ/I" harflerinde sonuç bulamıyordu.
- Araç değiştirirken veri yüklenemezse hata gösterilmiyordu.
- Gider formunda fiş seçilip vazgeçilince fotoğraf cihazda kalıyordu.
- Grafikler tema değişince eski renkte kalabiliyordu.
