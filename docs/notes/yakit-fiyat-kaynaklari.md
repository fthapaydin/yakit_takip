# Gerçek yakıt fiyatı kaynakları — araştırma notu (22.12.2026)

Durum: ertelendi. Fiyat özelliği uygulamadan ve sunucudan kaldırıldı (şartname 14, V10-05).
Kaldırılmadan önce uygulama canlı fiyatı yalnızca CollectAPI anahtarı varsa gösteriyordu
(anahtarsız istek 401 dönüyordu); istasyon konumları OpenStreetMap/Overpass'tan geliyordu.
Geri getirilirse kod geçmişi: `87e42b9` (V7) ve sonrası.

## Denenen kaynaklar

| Kaynak | Kapsam | Ürünler | Erişim | Sonuç |
|---|---|---|---|---|
| Opet `api.opet.com.tr/api/fuelprices/prices?ProvinceCode=<plaka>` | İl + **ilçe** | Kurşunsuz 95, Motorin UltraForce | JSON, anahtarsız | Çalışıyor; `Last-Modified` aynı gün. Ankara Merkez: 76,04 / 90,26 ₺ |
| Petrol Ofisi `petrolofisi.com.tr/akaryakit-fiyatlari` | 81 il (+ il sayfaları) | V/Max 95, V/Max Diesel, Gazyağı, Kalorifer, Fuel Oil, **Otogaz** | HTML tablo | Çalışıyor. Ankara: 76,00 / 90,30 / Otogaz 46,59 ₺ |
| EPDK pompa fiyatları (`lisans.epdk.gov.tr/.../pompaFiyatlariOzetSorgula.xhtml`) | İstasyon bazlı, resmî (Bayi Otomasyon Sistemi) | Benzin 95, Motorin, diğer | Form + **reCAPTCHA** | Otomatik çekilemez (CAPTCHA aşılmaz) |
| CollectAPI | İl/ilçe | Benzin, motorin, LPG | Ücretli anahtar | Mevcut entegrasyon; anahtarsız 401 |
| Shell (`turkiyeshell.com/pompatest/`) | — | — | — | 404; doğru uç bulunamadı, doğrulanmadı |
| OSM Overpass | İstasyon konumu + `brand` etiketi | — | Ücretsiz | Kadıköy 1,5 km: Opet, PO, Shell |

## Önerilen tasarım (yapılacaksa)

- Fiyatlar backend'de (`backend/src/fuelData.ts`) sunucu tarafında çekilir, ~1 saat önbelleklenir;
  istemci yalnızca kendi API'mizi çağırır (kullanıcı başına dağıtıcıya istek gitmez).
- OSM istasyonu markasıyla eşlenir: Opet → ilçe fiyatı, Petrol Ofisi → il fiyatı.
  Fiyatı bilinmeyen markalarda (Shell, BP, TotalEnergies, Aytemiz…) **"fiyat yok"** yazılır; tahmin/uydurma değer gösterilmez.
- Her fiyatın yanında kaynak ve son güncelleme zamanı gösterilir.
- CollectAPI isteğe bağlı yedek olarak kalır.

## Riskler

- Opet ve PO uçları resmî/dokümante API değil; haber vermeden değişebilir veya kullanım
  koşullarıyla çelişebilir. Yayına almadan önce dağıtıcılardan izin/iş birliği istenmeli
  ya da lisanslı bir veri sağlayıcı seçilmeli.
- Kaynak kırılırsa uygulama "veri yok" göstermeli, eski fiyatı tarihiyle birlikte sunmalı.
