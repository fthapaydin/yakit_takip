# Korumalar ve sınırlar: ne nerede

Kuralların gerekçesi şartnamelerdedir ([11](../specs/11-v7-nearby-prices-and-security-hardening-spec.md), [16](../specs/16-v12-abuse-limits-and-receipt-reading-spec.md), [19](../specs/19-v15-web-app-and-privacy-spec.md), [20](../specs/20-v16-limits-web-security-and-landing-spec.md)). Bu sayfa yalnızca yerlerini gösterir.

## Hepsinde ortak

| Kural | Değer | Dosya |
|---|---|---|
| Kayıt kuralları | Km 0-9.999.999, miktar 0,5-1.500, birim fiyat 1-500 ₺, tutar 1-10.000.000 ₺, ileri tarih yok | [`record_rules.dart`](../lib/core/validators/record_rules.dart), sunucuda [`app.ts`](../backend/src/app.ts) |
| Yazı uzunlukları | Ad 80, araç adı 60, not 500, istasyon 80 | [`input_limits.dart`](../lib/core/validators/input_limits.dart) |
| Hesap başına kayıt | 200 araç, 200 sürücü, 20.000 dolum, 20.000 gider, 1.000 hatırlatıcı | aynı dosya ve `app.ts` (`ACCOUNT_LIMITS`) |
| Şifre | 8-64 karakter, büyük ve küçük harf, rakam, sembol; yaygın kalıp ve e-posta adı olmaz | [`app_validators.dart`](../lib/core/validators/app_validators.dart), [`security.ts`](../backend/src/security.ts) |
| İçe aktarma | En çok 5 MB | [`backup_codec.dart`](../lib/domain/services/backup_codec.dart) |
| Fiş fotoğrafı | Kart, vergi no gibi satırlar bulanık saklanır, konum bilgisi silinir | [`secure_receipt_image_processor.dart`](../lib/data/services/secure_receipt_image_processor.dart), [`photo.ts`](../webapp/src/photo.ts) |

## Mobil (Android ve iOS)

| Koruma | Dosya |
|---|---|
| 5 yanlış şifrede 3 dakika kilit; şifre değiştirme, hesap silme ve kurtarma da aynı kilitte | [`app_config.dart`](../lib/core/config/app_config.dart), [`hybrid_auth_repository.dart`](../lib/data/repositories/hybrid_auth_repository.dart) |
| Şifre düz saklanmaz (PBKDF2, 60.000 tur) | [`password_hasher.dart`](../lib/core/security/password_hasher.dart) |
| Oturum bilgisi Android Keystore / iOS Keychain içinde | [`secure_session_vault.dart`](../lib/data/datasources/local/secure_session_vault.dart) |
| Uzak sunucu adresi yalnızca `https` | `app_config.dart` (`validateApiBaseUrl`) |

## Yalnızca Android

| Koruma | Dosya |
|---|---|
| İzinler: internet, kamera, yeniden başlatma sonrası bildirim. Konum, rehber, depolama izni yok | [`AndroidManifest.xml`](../android/app/src/main/AndroidManifest.xml) |
| Veriler bulut yedeğine ve cihazdan cihaza aktarıma girmez | aynı dosya ve [`data_extraction_rules.xml`](../android/app/src/main/res/xml/data_extraction_rules.xml) |

## Web

| Koruma | Dosya |
|---|---|
| 30 dakika işlem yapılmazsa oturum kapanır, bir sekmede çıkınca hepsi kapanır | [`store.tsx`](../webapp/src/store.tsx) |
| Oturum çerezini sayfadaki kod okuyamaz, başka site kullanamaz | [`api.ts`](../webapp/src/api.ts), `app.ts` (`setSessionCookie`) |
| Yalnızca kendi dosyalarını yükler, başka site içine gömülemez | [`static_site.ts`](../backend/src/static_site.ts) (`SITE_HEADERS`) |

## Backend

| Koruma | Değer | Dosya |
|---|---|---|
| Giriş denemesi (15 dk) | IP başına 30, hesap + IP başına 10, hesap başına toplam 100; 10 hatadan sonra yanıt gecikir | [`auth_guard.ts`](../backend/src/auth_guard.ts) |
| İstek sayısı | IP başına dakikada 300 | `app.ts` |
| İstek boyutu | 64 KB, fotoğraf 1 MB, hesap başına 500 MB fotoğraf | `app.ts` |
| Oturum | 12 saat; şifre değişince eskileri geçersiz | [`security.ts`](../backend/src/security.ts) |
| Şifre saklama | PBKDF2-SHA512, 210.000 tur | `security.ts` |
| Yetki | Her sorgu hesabın kendi kayıtlarıyla sınırlı | `app.ts` (`owner_id`) |
| E-posta doğrulaması | Hesap ancak adrese giden 6 haneli kodla açılır; 15 dakika geçerli. `SMTP_*` boşsa **kapalıdır** | [`mailer.ts`](../backend/src/mailer.ts), `app.ts` |
| Günlük yedek | Kayıtlar ve fotoğraflar, son 14 gün. `BACKUP_DIR` boşsa **aynı diskte** durur, disk bozulursa o da gider | [`backup.ts`](../backend/src/backup.ts), geri dönüş `npm run restore` |
| Fotoğraf | Yalnızca gerçek JPEG, içindeki konum ve cihaz bilgisi sunucuda da silinir | [`jpeg.ts`](../backend/src/jpeg.ts) |

## Henüz olmayanlar

1. Mağaza anahtarı oluşturulmadı; o zamana kadar Android sürümü deneme anahtarıyla imzalanır. Yayından önce şart ([nasıl](../specs/24-v20-release-readiness-spec.md)).
2. Uygulama kilidi (parmak izi, yüz, PIN) yok; telefonu açık bulan kayıtları görür.
3. Telefondaki veritabanı ve dışa aktarılan yedek dosyası şifreli değil.
4. Deneme sayaçları bellekte: sunucu yeniden başlayınca sıfırlanır.
