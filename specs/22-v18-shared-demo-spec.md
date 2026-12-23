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

## 4. Sunucusuz yayın (GitHub Pages)

Türkiye'de bazı internet sağlayıcılarının `*.vercel.app` adreslerini açmadığı bildiriliyor. Bu yüzden aynı deneme, sunucu istemeyen bir site olarak da üretilir (`npm run pages:build` → `webapp/pages/`) ve `gh-pages` dalından yayınlanır.

1. Sunucunun yanıtlarını `webapp/src/local_api.ts` tarayıcıda verir. Bu dosya asıl siteye girmez.
2. Kayıtlar yalnızca o sekmede durur (`sessionStorage`): kimse başkasının yazdığını görmez, sekme kapanınca silinir.
3. Site alt klasörde de çalışır; adresler sayfaya göredir. Sayfa kuralları (CSP) sayfanın içindedir.
4. `webapp/tests/local_api.test.ts` aynı işlemleri gerçek sunucuya ve yerel yanıtlara yapar, farkta kırılır. `PART=sayfa npm run test:browser` bütün ekranları bu sitede dolaşır.

## 5. Eski telefonlar

1. Site iOS 14, Chrome 87 ve sonrasına göre derlenir (`vite.config.ts`). O tarayıcılarda olmayan işlevleri `webapp/public/boot.js` tamamlar.
2. Sayfa yine de açılamazsa boş kalmaz: neden, tarayıcı adı ve "Yeniden dene" düğmesi görünür. Hiçbir yere bilgi gönderilmez.
3. `PART=eski npm run test:browser` bu işlevleri silip bütün ekranları dolaşır. Gerçek eski telefonun yerini tutmaz.

## 6. Başka sayfanın içindeki kopya

`pages:build` ayrıca `webapp/embed/` üretir (claude.ai artifact). Orada dosya indirme ve fiş okuma yoktur, uygulama bunu söyler. Kopya elle yüklenir, `git push` ile güncellenmez.
