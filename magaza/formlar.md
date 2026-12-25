# Play Console form cevapları

Mağaza sürümünde sunucu yoktur: hesap ve kayıtlar telefonda durur. Android'in kendi yedeği açıksa kayıtların bir kopyası kullanıcının Google hesabına girer, biz göremeyiz. Aşağıdaki cevaplar buna göredir. Sunuculu sürüm çıkarsa yeniden doldurulur.

## Uygulama oluşturma

| Soru | Cevap |
|---|---|
| Uygulama adı | `Araç Yakıt Gider Takibi Kontak` |
| Paket adı | `fatalsoft.yakittakip` |
| Varsayılan dil | Türkçe |
| Uygulama mı oyun mu | Uygulama |
| Ücretsiz mi | Ücretsiz (sonradan ücretliye çevrilemez) |
| Kategori | Otomobil ve Araçlar |
| E-posta (herkese görünür) | `fatalsoft.inc@gmail.com` |

## Gizlilik politikası

```text
https://fthapaydin.github.io/yakit_takip/gizlilik.html
```

İngilizcesi: `https://fthapaydin.github.io/yakit_takip/privacy.html`. Metin uygulamanın içinde de var (Garaj).

## Oturum açma bilgileri

1.3.0'dan beri uygulama hesapsız da açılır ("Hesapsız başla"), hazır kayıtları görmek için demo hesap gerekir. "Oturum açma bilgisi ekle" formuna şunlar yazılır:

| Alan | Değer |
|---|---|
| Ad | `Demo account` |
| Kullanıcı adı, e-posta | `review@example.com` |
| Şifre | `Kontak#2026` |

Hesap uygulamanın içinde hazırdır (`lib/data/services/demo_account.dart`), 1.2.0 (4) ve sonraki paketlerde çalışır. "Erişim için gereken diğer bilgiler" alanı (288 karakter):

```text
1. Tap "Skip" (Geç), then "Sign in" (Giriş yap).
2. Enter the e-mail and password above and tap "Sign in".
The demo account opens with sample vehicles, fill-ups, expenses and reminders. No code, e-mail or internet connection is needed.
All features are free and available in this account.
```

## Kısa bildirimler

| Bildirim | Cevap |
|---|---|
| Reklam | Hayır, reklam yok |
| Hedef yaş grubu | 18 yaş ve üzeri |
| Reklam kimliği | Hayır (uygulamada `AD_ID` izni yok) |
| Finansal özellikler | Uygulamam finansal özellik sunmuyor (gider defteri tutar, ödeme veya kredi yok) |
| Sağlık | Sağlık özelliği yok |
| Kamu uygulaması | Hayır |
| Haber uygulaması | Hayır |

## İçerik derecelendirme anketi

Kategori: "Yardımcı program, üretkenlik, iletişim veya diğer". Şiddet, cinsellik, küfür, uyuşturucu, kumar, kullanıcılar arası mesaj veya paylaşım, konum paylaşımı, dijital satın alma sorularının hepsine **Hayır**.

## Veri güvenliği

Kayıtlar telefondan çıkmadığı için "toplanan veri" sayılmaz. Fiş okuyan Google ML Kit ise kendi çalışmasıyla ilgili teknik bilgi gönderir ve Google bunun da bildirilmesini ister.

| Soru | Cevap |
|---|---|
| Uygulama veri topluyor veya paylaşıyor mu | Evet |
| Aktarımda şifreleniyor mu | Evet |
| Hesap oluşturma | Uygulama hesap oluşturmaya izin vermiyor (aşağıya bakın) |
| Kullanıcı verinin silinmesini isteyebiliyor mu | Hayır (ML Kit'in teknik kayıtları için bir yol yok) |

Yalnızca şu üç tür işaretlenir. Üçünde de: **toplanıyor**, paylaşılmıyor, geçici işlenmiyor, zorunlu, amaç **Analiz**.

| Bölüm | Tür |
|---|---|
| Uygulama bilgileri ve performansı | Teşhis |
| Uygulama bilgileri ve performansı | Diğer uygulama performansı verileri |
| Cihaz kimlikleri veya diğer kimlikler | Cihaz kimlikleri veya diğer kimlikler |

Bu eşleme, Google'ın yayımladığı listeye göre bizim yorumumuzdur; Google türleri tek tek eşlemiyor.

**Otomatik yedek (1.3.0):** Kayıtların kopyası kullanıcının kendi Google hesabındaki telefon yedeğine girer, bize gelmez ve biz okuyamayız. Google'ın form sayfası telefon yedeğinden söz etmiyor; en yakın örneği, kullanıcının kendi Drive'ına yüklediği ve uygulamanın erişmediği verinin bildirilmeyebileceğidir. Bu yüzden ek tür işaretlenmez. Bu da bizim yorumumuzdur, gizlilik politikasında açıkça yazar.

**Hesap sorusu:** Google, çevrimdışı oluşturulup kullanılan hesapları "uygulama hesabı" saymıyor, bu yüzden hesap silme sayfası istenmez. İnceleme yine de isterse uygulamada Garaj → "Hesabı sil" var; o durumda ayrı bir web sayfası da gerekir.

## Yapay zekâ bildirimi

Mağaza görseli yüklerken Play Console sorabilir. Ekran görüntüleri uygulamanın gerçek ekranlarıdır, örnek kayıtlarla çekildi. Kapak ve başlıklar koddan çizildi, resim üreten bir yapay zekâ kullanılmadı. Metin ve yerleşim yapay zekâ yardımıyla hazırlandı; kutunun metnini okuyup buna göre işaretleyin.

## Kaynaklar

- [Veri güvenliği formu](https://support.google.com/googleplay/android-developer/answer/10787469)
- [ML Kit'in topladığı veriler](https://developers.google.com/ml-kit/android-data-disclosure)
- [Hesap silme şartı](https://support.google.com/googleplay/android-developer/answer/13327111)
- [Uygulama içeriği bildirimleri](https://support.google.com/googleplay/android-developer/answer/9859455)
- [Finansal özellikler](https://support.google.com/googleplay/android-developer/answer/13849271), [sağlık](https://support.google.com/googleplay/android-developer/answer/14738291)
- [Yapay zekâ bildirimi](https://support.google.com/googleplay/android-developer/answer/17262077)
