# 24 — V20 Yayına Hazırlık

## 1. Kurallar

1. Mağaza sürümünde giriş ekranı sunucu adresi sormaz. "Sunucu" seçeneği yalnızca adres derlemeye yazıldıysa (`--dart-define=API_BASE_URL=https://…`) veya deneme derlemesinde görünür (`AppConfig.offersServer`).
2. Android sürümü, `android/key.properties` varsa mağaza anahtarıyla, yoksa deneme anahtarıyla imzalanır. Deneme anahtarlı sürüm mağazaya yüklenmez.
3. iPhone açılış ekranı ilk andan itibaren petrol rengidir, beyaz ekran görünmez.

## 2. Mağaza anahtarı ve paketi

`tool/magaza_paketi.ps1` anahtarı bir kez oluşturur (şifreyi kullanıcı yazar), paketi derler ve deneme anahtarıyla imzalanmışsa durur. Anahtar proje klasörünün dışında durur, `android/key.properties` ve `*.aab` depoya girmez. Yükleme adımları, mağaza metinleri, görseller ve form cevapları: [`magaza/YAYIN.md`](../magaza/YAYIN.md).

Mağaza incelemesi için hazır demo hesap vardır (`lib/data/services/demo_account.dart`): bilgileriyle giriş yapılınca telefonda örnek kayıtlarla oluşur, sunucuya bağlanmaz. Giriş bilgileri `magaza/formlar.md` ile aynı olmalıdır, `test/data/v21_demo_account_test.dart` denetler.

## 3. Yayından önce kalanlar

| İş | Neden |
|---|---|
| Uygulamanın adı | Karar: Kontak (23.12.2026), mağaza başlığı "Araç Yakıt Gider Takibi Kontak". Aynı adı kullanan başka araç uygulamaları var, marka tescili araştırılmadı. Görünen ad mağazada sonradan değişebilir |
| Uygulama kimliği (`fatalsoft.yakittakip`) | Karar (23.12.2026), iPhone sürümünde de aynı. İlk yüklemeden sonra değiştirilemez |
| Mağaza anahtarı | §2 |
| Sunucu ve alan adı (HTTPS) | Web uygulaması ve telefon ile web arasında ortak kayıt için gerekir. Yalnızca telefon sürümü sunucusuz yayınlanabilir |
| `SMTP_*` ve `BACKUP_DIR` | Boşken e-posta doğrulanmaz, yedek aynı diskte durur (spec 23) |
| Gerçek telefonda deneme | Kamera, fiş okuma ve bildirim masaüstü testlerinde çalışmaz |
| iPhone sürümü | Mac'te derlenmesi gerekir, hiç derlenmedi |

## 4. Yedek dosyası (sürüm 3)

1. Hesaptaki bütün araçları, kayıtlarını, torpido bilgilerini ve sürücüleri içerir. Fotoğraflar girmez, ekranda yazar.
2. Telefonda ve web'de aynı dosyadır; biri diğerinin yedeğini açar. Tek araçlık eski dosyalar (sürüm 1 ve 2) açılmaya devam eder. En fazla 20 MB.
3. Geri yüklerken plakası aynı olan araca eklenir, yoksa araç oluşturulur. Zaten olan kayıt ikinci kez eklenmez. Aynı gün aynı tutarda iki gider iki kayıttır, ikisi de gelir.
4. Dolu torpido bilgisinin üstüne yazılmaz, bitmiş hatırlatıcı geri gelmez.
5. Kayıtlar telefondaysa Garaj sayfası son yedeğin tarihini gösterir.

## 5. Telefon

1. Fotoğraf, kayıttaki tam yolda değil uygulamanın bugünkü klasöründe aranır (iPhone her güncellemede klasörü taşır).
2. Bildirim simgesi tek renk ayrı bir şekildir (`ic_notification`); renkli uygulama simgesi durum çubuğunda beyaz leke olur.

## 6. Aynı durakta iki yakıt

1. LPG + benzinli araçta aynı kilometreye her yakıttan birer dolum girilebilir. Aynı yakıtın ikincisi, daha düşük kilometre ve yakıt türü yazılmamış kayıt eskisi gibi reddedilir. Kural telefonda, web'de, sunucuda ve deneme sitesinde aynıdır.
2. Aradaki yol bir kez sayılır: ikinci dolumun yolu 0'dır ve ekranda yazılmaz. Tüketim her yakıtın kendi dolumları arasında ölçülür. Yaklaşık km maliyetine ilk duraktaki dolumların ikisi de girmez.
3. Km karnesi iki yakıtı tutarsızlık saymaz.
4. Yedek ve tablo içe aktarılırken "zaten var" kararı kilometre ve yakıt türüyle verilir. Tablodaki yakıt türü sütunu LPG + benzinli araca aktarılırken okunur.
