# 13 — V9 Rol Bazlı Şoför Modu ve Çevrimdışı Senkronizasyon Kuyruğu Şartnamesi

> **Durum:** Taslak — onay bekliyor. Bu aşama sunucu tarafında kimlik, rol ve yetki modeli gerektirdiği için V7/V8'den ayrı bir sürüm olarak uygulanacaktır. Yalnızca **Merkezi Sunucu (`remoteApi`)** modunda çalışır; tek cihazlı "Cihaz Kasası" modu değişmez.

## 1. Hedef Senaryo
Şirket sahibi 10 aracı takip eder. Şoförler kendi telefonlarından giriş yapar ve:
- yalnızca **kendilerine atanmış plakaya** yakıt/kadran kaydı girebilir,
- **geçmiş kayıtları silemez/düzenleyemez** (yalnızca kendi kaydını kısa bir süre içinde düzeltebilir — bkz. §3),
- **şirket toplam harcamalarını, diğer araçları ve diğer şoförleri göremez**,
- sinyal olmayan yerde (otoyol, şantiye) kayıt girebilir; bağlantı gelince kayıt **otomatik senkronize** olur.

## 2. Veri Modeli (Backend)
```
organizations(id, name, owner_user_id, created_at)
memberships(id, org_id, user_id, role CHECK(role IN ('owner','manager','driver')),
            status CHECK(status IN ('invited','active','revoked')), created_at)
vehicle_assignments(id, org_id, vehicle_id, driver_user_id, valid_from, valid_to NULL)
driver_invites(id, org_id, code_hash, role, expires_at, used_at NULL)   -- tek kullanımlık, 72 sa
fuel_entries += org_id, created_by_user_id, client_entry_id UNIQUE(org_id, client_entry_id),
                sync_status, server_received_at
audit_log(id, org_id, actor_user_id, action, entity, entity_id, at, meta_json)
```
- Mevcut `owner_id` sütunları `org_id`'ye taşınır; tek kullanıcılı hesaplar otomatik olarak "tek kişilik organizasyon" olur (geri uyumlu göç).
- JWT'ye `org` ve `role` eklenir; **yetki her istekte sunucuda veritabanından doğrulanır** (JWT'deki rol yalnızca ipucudur; rol geri alınınca `token_version` artırılır).

## 3. Yetki Matrisi
| İşlem | owner | manager | driver |
|---|---|---|---|
| Araç ekle/sil, şoför davet et/kaldır | ✔ | ✔ (silme hariç) | ✘ |
| Tüm araçları/harcamaları/raporları görme | ✔ | ✔ | ✘ |
| Yakıt kaydı ekleme | ✔ tüm araçlar | ✔ tüm araçlar | ✔ **yalnızca aktif ataması olan araç** |
| Kendi kaydını düzeltme | ✔ | ✔ | ✔ yalnızca **15 dk** içinde ve onaylanmamışsa |
| Kayıt silme | ✔ (yumuşak silme + audit) | ✔ (yumuşak silme + audit) | ✘ |
| Görebildiği veri | hepsi | hepsi | yalnızca kendi kayıtları + atanmış aracın son kadranı (kronoloji için) |
- Şoför uç noktaları ayrı ve dar tutulur: `GET /driver/me/assignments`, `POST /driver/fuel-entries`, `GET /driver/me/entries`. Toplam maliyet, diğer araç, şoför listesi alanları bu yanıtlarda **hiç bulunmaz** (yalnızca arayüzde gizleme yeterli kabul edilmez).
- Her yetki reddi `403` + `audit_log`.

## 4. Davet Akışı
1. Sahip, `Garaj → Şoförler → Davet Et` ile 8 karakterlik tek kullanımlık kod/QR üretir (sunucuda yalnızca özeti saklanır, 72 saat geçerli).
2. Şoför uygulamada "Şoför olarak katıl" → kod + kendi e-posta/şifresi ile hesap açar → `membership(role=driver)`.
3. Sahip, şoförü bir plakaya atar (`vehicle_assignments`). Atama bitince şoförün o araca yazma yetkisi anında kalkar.

## 5. Çevrimdışı Senkronizasyon Kuyruğu (Mobil)
- Yerel SQLite tablosu: `sync_outbox(client_entry_id UUID PK, payload_json, created_at, attempts, last_error, state CHECK(state IN ('pending','sending','failed','conflict')))`.
- Kayıt girildiğinde önce **outbox'a** yazılır ve arayüzde "Gönderilmeyi bekliyor" rozetiyle hemen görünür.
- Gönderim tetikleyicileri: uygulama ön plana gelince, bağlantı geri gelince, kullanıcı "Şimdi gönder" deyince. Üstel geri çekilme (5 sn → 15 dk), en fazla 20 deneme.
- **Idempotency:** Her kayıt istemcide üretilen `client_entry_id` ile gönderilir; sunucu aynı kimliği ikinci kez alırsa `200` + mevcut kaydı döner (çift kayıt oluşmaz).
- **Çakışma:** Sunucu kronolojik km doğrulamasını yapar. Çevrimdışıyken başka cihaz daha yüksek km girdiyse `409 conflict` → kayıt `conflict` durumuna geçer, şoföre "Kilometre çakışması — düzeltin" gösterilir; **sessizce düşürülmez veya üzerine yazılmaz.**
- Kadran/fiş görseli ayrı, yeniden denenebilir yükleme (`PUT /fuel-entries/:id/image`) ile gönderilir; metin verisi görseli beklemez.
- Kuyruk, oturum kapatılırken boş değilse kullanıcı uyarılır ("3 kayıt henüz gönderilmedi").

## 6. Arayüz
- Şoför rolünde alt menü sadeleşir: **Yakıt Ekle**, **Kayıtlarım**, **Aracım** (plaka, son kadran, torpido bilgisi salt okunur). Rapor/Fiyatlar/Garaj/Masraf sekmeleri ve toplam tutarlar gösterilmez.
- Sahip panosunda: şoför bazlı son kayıt zamanı, bekleyen/çakışmalı kayıt sayısı.

## 7. Güvenlik ve KVKK
- Şoför yalnızca kendi kişisel verisini görür; sahip şoförün e-postası ve adı dışında kişisel veri görmez.
- Şoför ayrıldığında üyelik `revoked`, tüm oturumları `token_version` ile kapanır; geçmiş kayıtlar şirkette kalır (yasal saklama), şoförün hesabı silinebilir.
- Audit log silinemez ve şoför tarafından görülemez.

## 8. Kabul Kriterleri (uygulama aşamasında yazılacak testler)
- Şoför, ataması olmayan araca kayıt girince `403`; atanmış araca `201`.
- Şoförün `GET` yanıtlarında `total_cost` toplamı, diğer araç veya şoför bilgisi bulunmaz.
- Şoför silme denemesi `403` + audit kaydı; 15 dk sonrası düzeltme `403`.
- Aynı `client_entry_id` iki kez gönderilince tek kayıt oluşur.
- Çevrimdışı girilen kayıt bağlantı gelince gönderilir; km çakışmasında `conflict` durumuna düşer ve veri kaybolmaz.
- Rol geri alınınca eski JWT `401`.

## 9. Uygulama Sırası
1. Backend: organizasyon/üyelik/atama şeması + göç + yetki ara katmanı + testler.
2. Backend: şoför uç noktaları, idempotent kayıt, audit log.
3. Mobil: rol farkındalıklı gezinme, davet ile katılma.
4. Mobil: `sync_outbox` + bağlantı izleme + çakışma arayüzü.
5. Uçtan uca test (iki cihaz simülasyonu) ve spec güncellemesi.
