# V18: Paylaşılan deneme yayını

Amaç: siteyi, hesap açtırmadan ve gerçek kayıt göstermeden bir bağlantıyla göstermek.

## 1. Kurallar

1. Yayında yalnızca örnek hesap vardır (`webapp/scripts/sample-data.mjs`). Giriş formu dolu gelir ve kayıtların silineceğini söyler. Bu bilgi asıl siteye konmaz, `demo:build` paketin kopyasına ekler.
2. Şifre bilerek kısadır (123456); kayıt kuralları değişmez, yalnızca örnek hesaba doğrudan yazılır. Hesap açma, şifre sıfırlama, şifre değiştirme ve hesap silme sunucuda kapalıdır (403): hesap ortaktır, kişi bilgisi toplanmaz.
3. Vercel'de kalıcı disk yoktur. Her sunucu kopyası paketteki hazır kayıtlarla açılır, sonradan eklenenler kopya kapanınca silinir. Kimlikler ve oturum anahtarı bütün kopyalarda aynıdır, oturum düşmez.
4. Örnek tarihler kopya açılırken tam gün olarak ileri alınır, "6 gün kaldı" haftalar sonra da doğru görünür.
5. Oturum anahtarı her paketlemede yeniden üretilir, yalnızca `.vercel/` içinde durur ve depoya girmez.
6. Sayfalar asıl sunucudaki güvenlik başlıklarıyla gider (`SITE_HEADERS`), arama motorlarına kapalıdır.

Gerçek kullanıcılar için uygun değildir. Onun için diski kalıcı bir sunucuda `backend/` çalıştırılır.

## 2. Yayınlama

```bash
cd webapp
npm run build
npm run demo:build
npx vercel deploy --prebuilt --prod --yes --project kontak-demo
```

## 3. Deneme

`backend/tests/v18_demo.test.ts`: iki kopyada ortak oturum, kapalı uçlar, ileri alınan tarihler.
