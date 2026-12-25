# Rakipler ve tanıtım planı

Ölçüm: 25 Aralık 2026, Google Play Türkiye, oturum açılmamış tarayıcı. Sıralama kişiye ve güne göre değişir.

## Aramadaki yerimiz

| Arama | Sıra |
|---|---|
| yakıt gider takibi | 2 |
| araç yakıt gider takibi | 3 |
| araç gider takibi | 5 |
| araç masraf takibi | 18 |
| araç yakıt takibi | 24 |
| yakıt takip, yakıt takibi | Listede yok (ilk 25) |
| araç bakım takibi, araç muayene hatırlatma, lpg yakıt takip | Listede yok |

## Rakipler

| Uygulama | Puan | Yorum | İndirme | Not |
|---|---|---|---|---|
| Drivvo | 4,6 | 117 B | 5 Mn+ | Ücretsiz sürümde 2 araç, reklam var |
| Fuelio | 4,4 | 136 B | 5 Mn+ | Reklamsız, Dropbox yedeği, kısayol |
| Araç Bakım ve Masraf Takibi | 5,0 | 1,36 B | 100 B+ | Reklam var |
| Oto Yakıt Hesaplama | 4,4 | 3,19 B | 100 B+ | Yedek ve birden çok araç ücretli |
| Fulldepo | 3,9 | 57 | 10 B+ | Yapay zekâ ile fiş tarama, akaryakıt fiyatı, reklam var |
| Araç Bakım Takip | 4,5 | 36 | 1 B+ | Satış için PDF rapor, canlı destek, reklam var |
| Fueliz | 3,9 | - | 1 B+ | Bazı özellikler ücretli |
| GarajAI | 4,5 | 8 | 100+ | Fiş tarama, arıza kodu okuma, PDF |
| OtoLife | 4,3 | - | 10+ | Hesap istemiyor, reklamsız, 2 araç sınırı |

## Kullanıcıların rakiplerde şikâyet ettiği konular

| Şikâyet | Nerede | Bizde |
|---|---|---|
| Her düğmede reklam | Akaryakıt & Benzin Fiyat Takip | Reklam yok |
| Kaydı düzeltememe, silememe | Fulldepo, Yakıt ve Bakım Takip | Var |
| Telefon değişince kayıtların kaybolması | Oto Yakıt Hesaplama | Otomatik yedek ve yedek dosyası (1.3.0) |
| Kilometre yazmadan dolum girememe | Fuelio | Yok |
| Dolumu gidere çevirememe | Drivvo | Yok |

## Uygulamada kapatılan eksikler (1.3.0)

1. **Hesapsız başlama.** Ad, e-posta ve şifre istenmez, sonradan hesap eklenebilir.
2. **Otomatik yedek.** Kayıtlar telefonun kendi Google yedeğine girer, uygulama yeniden kurulunca geri önerilir.
3. **Puan isteme.** Google'ın puan penceresi, en az 7 gün ve 5 dolumdan sonra bir kez istenir.
4. **Paylaşma.** Garaj sayfasında "Arkadaşına gönder" ve "Uygulamayı puanla" var.
5. **Araç türü.** Otomobil, motosiklet, ticari.

## Sıra

**İlk hafta**
- Play Console'da veri güvenliği formunu `formlar.md` dosyasındaki gibi doldurun, destek e-postasını düzeltin.
- Kısa ve uzun açıklamayı `metin_tr.md` dosyasından yenileyin.
- Tanıdığınız 20-30 sürücüye gönderin. Kullananlardan dürüst yorum isteyin; karşılığında bir şey vermeyin, puan sayısı söylemeyin.

**Ocak**
- 1.3.0 sürümünü yayınlayın.
- MTV ilk taksiti ocak sonunda bitiyor: paylaşımlarda MTV, muayene ve sigorta hatırlatıcısını öne çıkarın.
- Forum ve gruplarda haftada bir iki paylaşım, her yerde farklı metinle. Önce grubun tanıtım kuralına bakın.

**Şubat ve sonrası**
- Gelen yorumların hepsine yanıt verin, en çok istenen iki şeyi yapın.
- İlk yorumlar gelip puan oturmadan reklam vermeyin.

## Kime gidelim

| Kitle | Neden | Öne çıkacak özellik |
|---|---|---|
| LPG'li araç sahipleri | 18,3 milyon otomobilin %28,9'u, yaklaşık 5,3 milyon araç | Benzin ve LPG tüketimi ayrı hesaplanır |
| Birkaç aracı olan küçük işletme | Drivvo ücretsiz sürümde 2 araçla sınırlı | 200 araca kadar ücretsiz, PDF rapor |
| Motosiklet kullananlar | Trafikteki araçların %22'si | Motosiklet türü, küçük depo |
| Model kulüpleri, forumlar | Tüketim zaten konuşuluyor | Dolum dolum gerçek tüketim |

## Hazır metinler

Bağlantı: `https://play.google.com/store/apps/details?id=fatalsoft.yakittakip`

**Tanıdıklara mesaj**

```text
Merhaba, araçların yakıt ve masraflarını takip eden bir uygulama yaptık, Google Play'de yayında. Adı Kontak, ücretsiz ve reklam yok. Birkaç dolum girip deneyebilir misin? Takıldığın ya da eksik bulduğun yeri bana yazarsan düzeltirim.
https://play.google.com/store/apps/details?id=fatalsoft.yakittakip
```

**Forum**

```text
Başlık: Yakıt ve araç gideri takibi için uygulama geliştirdim, görüşlerinizi bekliyorum

Merhaba, uygulamanın geliştiricisiyim. Aracımın gerçekte ne yaktığını ve kilometresinin kaça geldiğini görmek için Kontak'ı yaptım.

- Yakıt fişinin fotoğrafından litre, fiyat ve tutarı okuyor.
- Tüketimi iki dolu depo arasında hesaplıyor.
- Muayene, sigorta, MTV ve bakım tarihlerini hatırlatıyor.
- Hesap açmak gerekmiyor, reklam yok, birden fazla araç eklenebiliyor.

Şu an yalnızca Android'de. Eksik bulduğunuz yerleri yazarsanız sonraki sürümde ele alacağım.
https://play.google.com/store/apps/details?id=fatalsoft.yakittakip
```

**LPG grupları**

```text
Merhaba, geliştirdiğim Kontak uygulaması LPG'li araçlarda benzin ve gaz tüketimini ayrı ayrı hesaplıyor. Dolumları girdikçe iki yakıtın 100 km'de ne yaktığını ve kilometre maliyetini görüyorsunuz. Ücretsiz, reklam yok. LPG kullananların görüşü benim için önemli.
https://play.google.com/store/apps/details?id=fatalsoft.yakittakip
```

## Yapılmayacaklar

Google ödül karşılığı yorumu, satın alınmış yorum ve indirmeyi yasaklıyor. Açıklamaya anahtar kelime listesi ve isimsiz kullanıcı övgüsü de konmaz.

## Kaynaklar

- [Yorum ve indirme kuralları](https://support.google.com/googleplay/android-developer/answer/9898684)
- [Mağaza metni kuralları](https://support.google.com/googleplay/android-developer/answer/9898842)
- [Google Play sıralaması](https://support.google.com/googleplay/android-developer/answer/9958766)
- [Puan penceresi kuralları](https://developer.android.com/guide/playcore/in-app-review)
- [TÜİK Kasım 2026 araç sayıları](https://www.alomaliye.com/2026/12/15/trafige-kaydi-yapilan-tasit-sayisi-gecen-yilin-ayni-ayina-gore-yuzde-297-azaldi/)
