# Yol haritası

Son güncelleme: 26 Aralık 2026. Mağazada 1.2.0 yayında, 1.3.0 paketi hazır (`magaza/kontak-1.3.0-5.aab`, depoya girmez, yalnızca derlenen bilgisayarda durur; yeniden derlemek için `tool/magaza_paketi.ps1`).

## 1. Sıradaki: 1.3.0'ı yayınlamak

Play Console'da yapılacaklar:

- [ ] Paketi yükle, sürüm notunu [`magaza/metin_tr.md`](magaza/metin_tr.md) dosyasından yapıştır
- [ ] Kısa ve uzun açıklamayı aynı dosyadan yenile
- [ ] Veri güvenliği formunu [`magaza/formlar.md`](magaza/formlar.md) dosyasına göre düzelt (şu an "veri toplanmıyor" diyor)
- [ ] Destek e-postasını `fatalsoft.inc@gmail.com` yap

1.3.0 mağazada göründükten sonra:

- [ ] `webapp/src/landing.tsx` içinde `STORE_VERSION` değerini `1.3.0` yap, derle, test et, `gh-pages` sitesini yeniden yayınla ([şartname 26](specs/26-v22-website-spec.md))
- [ ] Mağaza sayfasını ve arama sıralarını yeniden ölç ([`magaza/TANITIM.md`](magaza/TANITIM.md))
- [ ] 20-30 tanıdık sürücüye gönder, sonra forum ve LPG grupları

## 2. Denenmemiş olanlar

- [ ] Gerçek telefon: kamera, fiş okuma, bildirim
- [ ] Google hesabına gerçek yedek ve yeni telefonda geri yükleme (emülatörde yerel yedekle çalıştı)
- [ ] Google puan penceresi (yalnızca mağazadan kurulunca çıkar)
- [ ] Web sitesinin mobil veride açılması (bir telefonda açılmamıştı, nedeni bulunamadı)
- [ ] WhatsApp bağlantı önizlemesi

## 3. Sunucu ve alan adı

Telefon ile web arasında ortak kayıt için gerekir. Mağaza sürümü sunucusuz çalışır.

- [ ] Alan adı ve Türkiye'de 2 GB bellekli Ubuntu sunucu seçimi
- [ ] Kurulum dosyaları: otomatik başlatma, HTTPS, güvenlik duvarı, güncelleme
- [ ] `backend/.env`: `SMTP_*` (e-posta doğrulama) ve `BACKUP_DIR` (başka disk)
- [ ] Uygulamayı sunucuya bağlama, gizlilik politikası ve veri güvenliği formunu buna göre yenileme

## 4. Yayın ve marka

- [ ] "Kontak" adı için TÜRKPATENT araştırması
- [ ] Mağaza anahtarı klasörünün bilgisayar dışında yedeği (kaybolursa anahtar sıfırlama gerekir)
- [ ] İngilizce mağaza sayfası (metin ve görseller `0734891` kaydında)
- [ ] iPhone sürümü (Mac gerekir, hiç derlenmedi)
- [ ] Vercel denemesi eski sürümde: güncelle veya kapat
- [ ] Çalışma dalını `main` ile birleştir

## 5. Fikirler (onay bekliyor)

- Uygulama kilidi (parmak izi veya PIN)
- Tekrarlayan giderler
- Tüketim artınca uyarı
- Belge saklama (ruhsat, poliçe)
- Şifreli yedek dosyası
- Kilometre yazmadan dolum, dolumu gidere çevirme (rakip yorumlarında istenenler)
- Ana ekran kısayolu
- Akaryakıt fiyatları ([veri kaynağı araştırması](docs/notes/yakit-fiyat-kaynaklari.md), izinli kaynak bulunamadı)
