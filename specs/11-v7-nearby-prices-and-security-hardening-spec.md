# 11 — V7 Yakınımdaki İstasyon Fiyatları ve Güvenlik/Mantık Sertleştirme Şartnamesi

> **Durum (22.12.2026):** §1 "Yakınımdaki İstasyonlar" uygulamadan ve sunucudan **kaldırıldı**
> (bkz. şartname 14, V10-05). Güvenlik/mantık sertleştirme bölümleri geçerlidir.

Bu şartname; kullanıcının bulunduğu konuma göre yakın istasyonları ve fiyatlarını gösteren **Yakınımdaki İstasyonlar** özelliğini ve V6 sonrası yapılan kod denetiminde bulunan güvenlik, mantık ve arayüz hatalarının düzeltmelerini tanımlar. Şartname 07 §4'teki "Çevrimdışı Referans Motoru" bu sürümle **kaldırılmıştır** (bkz. §1.4).

---

## 1. Yakınımdaki İstasyonlar

### 1.1 Veri gerçekliği (neden istasyon bazlı "kesin" fiyat yok?)
- Türkiye'de EPDK son kullanıcı uygulamaları için istasyon bazlı açık bir fiyat API'si sunmaz. Dağıtıcılar (PO, Opet, Shell, TP, Aytemiz…) fiyatı **il (bazı illerde ilçe) bazında** belirler; aynı ildeki aynı markalı istasyonlar pratikte aynı liste fiyatını uygular.
- Bu nedenle en doğru ve sürdürülebilir yaklaşım: **istasyon konumu (OpenStreetMap) × istasyonun markası × o ildeki dağıtıcı liste fiyatı**, üzerine kullanıcının kendi taze fiş fiyatı.

### 1.2 Mimari
| Katman | Kaynak | Önbellek | Not |
|---|---|---|---|
| İstasyon konumu | OpenStreetMap Overpass API (`amenity=fuel`, `brand`) | Sunucu: ~1 km ızgara başına 24 sa | Ücretsiz, ODbL atfı zorunlu |
| İl dağıtıcı fiyatı | CollectAPI `turkeyGasoline` + `turkeyDiesel` + `turkeyLpg` | Sunucu: il başına 6 sa | Anahtar yalnızca sunucuda (`COLLECTAPI_KEY`); yerel modda kullanıcı kendi anahtarını Keychain/Keystore'a girebilir |
| Kullanıcı fişi | Son 72 saatteki kendi yakıt kayıtları (aynı ürün) | — | Marka eşleşmesiyle istasyona uygulanır |

- **Backend uç noktaları:** `GET /api/v1/fuel-prices?city=<il>` (81 il beyaz listesi, normalize DTO, `available`, `asOf`) ve `GET /api/v1/stations/nearby?lat&lng&radiusKm` (Türkiye sınır kutusu, 1–25 km).
- **Yerel mod (sunucusuz):** İstemci Overpass'a doğrudan, CollectAPI'ye (anahtar varsa) doğrudan gider.
- **Marka normalizasyonu:** `normalizeBrandKey` ("Petrol Ofisi A.Ş." / "PO" → `petrolofisi`) istemci (`NearbyFuelPriceEngine`) ve sunucuda (`fuelData.ts`) **birebir aynı** kuraldır; iki tarafta da test edilir.

### 1.3 Fiyat önceliği ve sıralama (`NearbyFuelPriceEngine.rank`)
1. **Son fişiniz** — son 72 saatte, **aynı pompa ürünü** için alınmış fiş (çift yakıtta kaydın `fuelSubType`'ı esas alınır; benzin fişi LPG fiyatı olarak gösterilmez).
2. **Dağıtıcı il fiyatı** — canlı kaynak varsa.
3. **Fiyat bilgisi yok** — liste sonuna düşer, `—` gösterilir.
- Sıralama: `En Ucuz` (fiyatlılar önce, eşitlikte yakın olan) veya `En Yakın`.
- "1 depo farkı" yalnızca en az iki fiyatlı istasyon varsa gösterilir.

### 1.4 Uydurma fiyat yasağı
- İstemci ve sunucu **hiçbir koşulda sabit/tahmini fiyat üretmez.** Eski `logisticsOffsetTl` tablosu ve sunucudaki `reference_bulletin` kaldırıldı (değerler 2024 seviyesindeydi ve kullanıcıyı yanıltıyordu).
- Kaynak yoksa `available: false` döner; arayüz bunu açıkça söyler ve yalnızca kullanıcının kendi fişlerini gösterir.

### 1.5 Konum gizliliği
- Konum yalnızca kullanıcı **"Konumumu Kullan"** dediğinde ve uygulama açıkken (`whenInUse`) alınır; arka plan konumu istenmez.
- Dış servise (Overpass/sunucu) koordinat **2 ondalığa (~1,1 km) yuvarlanarak** gider; mesafe cihazda gerçek konuma göre hesaplanır.
- İl, cihazın ters coğrafi kodlamasıyla bulunur; başarısızsa kullanıcı 81 il listesinden seçer. Seçilen il oturum boyunca korunur.
- Android: `ACCESS_COARSE_LOCATION`, `ACCESS_FINE_LOCATION`; iOS: `NSLocationWhenInUseUsageDescription`.

### 1.6 Arayüz
- "Fiyatlar" sekmesi → `NearbyPricesView`: Konumumu Kullan, İl, ürün (Motorin/Benzin/LPG), yarıçap (3/5/10 km), sıralama (Ucuz/Yakın).
- Her istasyon kartında: ad, marka, mesafe, fiyat, **fiyat kaynağı etiketi**; dokununca harita uygulamasında yol tarifi.
- Altta: "© OpenStreetMap katkıcıları (ODbL)" ve "Dağıtıcı il fiyatı istasyondaki pompa fiyatından küçük farklılık gösterebilir."
- CollectAPI anahtarı gizli alanla girilir, **asla geri gösterilmez** (yalnızca "kayıtlı" durumu + sil).

---

## 2. Backend Güvenlik Sertleştirmesi
| # | Bulgu | Düzeltme |
|---|---|---|
| B1 | IDOR: masraf/hatırlatıcı başka kullanıcının aracına, yakıt kaydı başkasının şoförüne bağlanabiliyordu | `assertOwnedVehicle` / `assertOwnedDriver` tüm yazma uçlarında |
| B2 | `PUT /fuel-entries` hiç değer doğrulamıyordu (NaN kronoloji kontrolünü atlıyordu) | POST/PUT ortak `validateFuelEntry` |
| B3 | Ham SQLite/JS hata mesajları 400 olarak istemciye sızıyordu | `HttpError` (beklenen) + diğerleri `500` ve sunucu logu |
| B4 | `pbkdf2Sync` olay döngüsünü kilitliyordu | Asenkron PBKDF2, 210.000 iterasyon (OWASP) |
| B5 | Spec 03'teki hesap bazlı limit yoktu; harita hiç temizlenmiyordu | IP (30) + hesap (10) / 15 dk; periyodik temizlik; `TRUST_PROXY` |
| B6 | Kilitlenme/423 ve zamanlama farkı hesap varlığını ele veriyordu | Var olmayan hesapta sahte özet, her durumda aynı 401/429 |
| B7 | Şifre değişince eski JWT'ler geçerli kalıyordu; kurtarma anahtarı tekrar kullanılabiliyordu | `users.token_version` (JWT `ver`), tek kullanımlık kurtarma anahtarı (yenisi döner) |
| B8 | Fiyat proxy'si önbelleksiz, zaman aşımsız, yalnızca motorin; `city` serbest | §1.2 |
| B9 | Listeler `SELECT *` ile 5 MB'lık görselleri taşıyordu, sınırsızdı | Görselsiz kolonlar, `limit/offset`, `GET /fuel-entries/:id/image` |
| B10 | Kategori/tür/uzunluk/tarih/boolean doğrulaması yoktu | Beyaz listeler (istemci kodlarıyla aynı), `strictBool`, `parseDate` (gelecek yasak) |
| B11 | Üretimde zayıf/eksik `JWT_SECRET` ile açılabiliyordu; `.env` yüklenmiyordu | `NODE_ENV=production`'da reddedilir; `--env-file-if-exists=.env` |
| B12 | `CORS: *` | Yalnızca izin listesindeki origin yankılanır |
| B13 | Kronoloji kontrolü ile yazma ayrı (yarış) | `BEGIN IMMEDIATE` işlem |
| B14 | Silmelerde olmayan kayıt da `deleted:true` | `changes === 0` → 404 |
| B15 | KVKK: hesap silme yoktu | `DELETE /api/v1/account` (şifre teyidi) |

## 3. Mobil Mantık ve Arayüz Düzeltmeleri
### 3.1 Durum (Riverpod) doğruluğu
- **Yarış durumu:** `FleetController` her yenilemede nesil (`_generation`) tutar; geç gelen eski yanıt (hızlı araç değişimi, çıkış) atılır. Oturum yalnızca kullanıcı kimliği değişince yeniden kurulur.
- **Araç değişimi:** Yeni araç seçilince önceki aracın kayıt/masraf/torpido verisi anında temizlenir.
- **Torpido:** Profil yalnızca o araca ait olarak yüklendikten sonra kaydedilebilir (başka aracın sigorta/yağ bilgisinin üzerine yazılması engellendi).
- **Şoför filtresi:** Yalnızca Geçmiş listesine uygulanır. Tüketim, güncel kadran, kronoloji doğrulaması, hatırlatıcı ilerletme, CSV içe aktarım ve dışa aktarım **her zaman tüm kayıtlarla** çalışır (önceden filtre açıkken L/100 km ve km doğrulaması yanlıştı).
### 3.2 Form doğruluğu
- Düzenlemede fiş toplamı Litre × Fiyat'tan farklıysa toplam kilidi açık gelir (indirimli tutar sessizce ezilmez).
- Silinmiş şoföre bağlı kayıt düzenlenince açılır liste çökmez.
- Tarih seçici: 1990'a kadar eski kayıt düzenlenebilir; gelecek tarih/saat seçilemez.
### 3.3 Hata geri bildirimi ve onaylar
- `runGuarded` ile tüm silme/kaydetme işlemleri hatayı SnackBar ile bildirir.
- Kayıt, araç (tüm verileriyle), şoför, masraf, hatırlatıcı silme ve çıkış için `confirmDestructive` (kırmızı buton).
- Veri yükleme hatası "İlk aracınızı ekleyin" ile karıştırılmaz: "Veriler Yüklenemedi / Tekrar Dene".
### 3.4 Güvenlik
- Uzak sunucu adresi **HTTPS zorunlu** (yalnızca `localhost`/emülatör için HTTP).
- Şifre sıfırlama sonrası yeni kurtarma anahtarı "Not Ettim" onayı alınmadan kapanmayan pencerede gösterilir.
- Ekspertiz karnesi dosya adı, plaka gizliyse maskeli plakayı kullanır.
- Çıkışta açık kalan tüm ekranlar kapatılır (kök rotaya dönülür).
### 3.5 Erişilebilirlik
- Sekme seçici `Semantics(button, selected)` ve en az 44 dp dokunma alanı; silme düğmelerine `tooltip`.

## 4. Kabul Kriterleri (Testler)
- `backend/tests/v7_security_and_nearby.test.ts`: IDOR, PUT/NaN, hata sızıntısı, sıkı boolean, hesap bazlı limit, fiyat birleştirme + önbellek + il beyaz listesi, Overpass ayrıştırma + Türkiye sınırı, marka/il normalizasyonu.
- `backend/tests/api.test.ts`: şifre sıfırlamada eski JWT ve eski kurtarma anahtarı geçersiz.
- `test/domain/v7_nearby_prices_and_hardening_test.dart`: sıralama/öncelik, 72 saat tazelik, çift yakıt ürün eşleşmesi, uydurma fiyat yokluğu, 1 depo farkı, Overpass ızgara gizliliği, CollectAPI birleştirme, HTTPS doğrulaması.
- `test/data/auth_repository_test.dart`: kurtarma anahtarı tek kullanımlık.

## 5. Bilinen Kalanlar (sonraki sürüm)
- Masraf/hatırlatıcı/şifre alt sayfalarında controller `dispose` ve çift gönderim koruması; masraf tarihi geriye alınamıyor. → **Masraf formu ve geçmiş tarih V10'da çözüldü** (hatırlatıcı/şifre sayfaları açık).
- Yedek/CSV'nin panoya otomatik kopyalanması (hassas veri) → isteğe bağlı yapılmalı.
- ~~Araç düzenleme arayüzü~~ → V10'da eklendi (spec 14).
- `home_shell_screen.dart` (1.500+ satır) ve `analytics_and_tools_screen.dart` dosyalarının alt görünümlere bölünmesi.
- Yerel SQLite veritabanı şifrelenmemiştir (Spec 03'teki "anahtar materyali Keystore'da" ifadesi yalnızca oturum için geçerlidir) → SQLCipher değerlendirilmeli.
