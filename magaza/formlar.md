# Play Console form cevapları

Mağaza sürümünde sunucu yoktur: hesap ve kayıtlar yalnızca telefonda durur. Aşağıdaki cevaplar buna göredir. Sunuculu sürüm çıkarsa yeniden doldurulur.

## Uygulama oluşturma

| Soru | Cevap |
|---|---|
| Uygulama adı | `Kontak: Yakıt ve Araç Gideri` |
| Paket adı | `com.yakittakip.yakit_takip` |
| Varsayılan dil | Türkçe |
| Uygulama mı oyun mu | Uygulama |
| Ücretsiz mi | Ücretsiz (sonradan ücretliye çevrilemez) |
| Kategori | Otomobil ve Araçlar |
| E-posta (herkese görünür) | `fatalaosft.inc@gmail.com` |

## Gizlilik politikası

```text
https://fthapaydin.github.io/yakit_takip/gizlilik.html
```

İngilizcesi: `https://fthapaydin.github.io/yakit_takip/privacy.html`. Metin uygulamanın içinde de var (Garaj).

## Oturum açma bilgileri

Uygulamanın tamamı giriş ister. "Tüm işlevler kısıtlı" seçilir ve şu not eklenir:

```text
No test account is needed. Accounts are created and stored only on the device; nothing is sent to a server.
1. Skip the introduction and tap "Create account" ("Hesap oluştur").
2. Enter any name and any e-mail address. No verification e-mail is sent.
3. Choose any password with at least 8 characters, an upper-case letter, a lower-case letter, a digit and a symbol. Common words and your e-mail name are refused.
4. Close the recovery key screen, then add a vehicle.
All features are then available. The app follows the device language (Turkish or English).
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
