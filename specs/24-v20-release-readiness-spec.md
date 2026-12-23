# 24 — V20 Yayına Hazırlık

## 1. Kurallar

1. Mağaza sürümünde giriş ekranı sunucu adresi sormaz. "Sunucu" seçeneği yalnızca adres derlemeye yazıldıysa (`--dart-define=API_BASE_URL=https://…`) veya deneme derlemesinde görünür (`AppConfig.offersServer`).
2. Android sürümü, `android/key.properties` varsa mağaza anahtarıyla, yoksa deneme anahtarıyla imzalanır. Deneme anahtarlı sürüm mağazaya yüklenmez.
3. iPhone açılış ekranı ilk andan itibaren petrol rengidir, beyaz ekran görünmez.

## 2. Mağaza anahtarı

Anahtar bir kez oluşturulur ve iki ayrı yerde saklanır. Anahtar ve şifresi depoya konmaz.

```powershell
keytool -genkeypair -v -keystore android/magaza.jks -alias magaza -keyalg RSA -keysize 2048 -validity 10000
```

`android/key.properties`:

```properties
storeFile=magaza.jks
storePassword=...
keyAlias=magaza
keyPassword=...
```

## 3. Yayından önce kalanlar

| İş | Neden |
|---|---|
| Uygulamanın adı | "Kontak" adıyla aynı işi yapan ve otomobille ilgili başka ürünler var. Ad, simge altındaki yazı, belgeler ve uygulama kimliği birlikte değişir |
| Uygulama kimliği (`com.yakittakip.yakit_takip`) | İlk yayından sonra değiştirilemez |
| Mağaza anahtarı | §2 |
| Sunucu ve alan adı (HTTPS) | Web uygulaması ve telefon ile web arasında ortak kayıt için gerekir. Yalnızca telefon sürümü sunucusuz yayınlanabilir |
| `SMTP_*` ve `BACKUP_DIR` | Boşken e-posta doğrulanmaz, yedek aynı diskte durur (spec 23) |
| Gerçek telefonda deneme | Kamera, fiş okuma ve bildirim masaüstü testlerinde çalışmaz |
| iPhone sürümü | Mac'te derlenmesi gerekir, hiç derlenmedi |
