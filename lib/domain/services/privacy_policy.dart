import '../../core/l10n/l10n.dart';

/// Politikada herkese görünen iletişim adresi.
const String kPrivacyContactEmail = 'fatalsoft.inc@gmail.com';

/// Metnin yürürlük tarihi. Toplanan veri değişirse metinle birlikte değişir.
final DateTime kPrivacyPolicyDate = DateTime(2026, 12, 25);

typedef PolicySection = ({String title, List<String> paragraphs});

/// Gizlilik politikası. Uygulamadaki ekran ve `webapp/public/gizlilik.html`,
/// `webapp/public/privacy.html` buradan üretilir (`tool/build_privacy_pages.dart`).
List<PolicySection> privacyPolicy(AppLanguage language) =>
    language == AppLanguage.english ? _english : _turkish;

const List<PolicySection> _turkish = <PolicySection>[
  (
    title: 'Kısaca',
    paragraphs: <String>[
      'Kontak, araçlarınızın yakıt, bakım ve giderlerini tutar. Reklam göstermez, sizi izlemez, verilerinizi satmaz.',
      'Telefonda kayıtlarınız telefonunuzda durur ve bize gönderilmez. Android\'de otomatik yedek açıksa bir kopyası telefonunuzun kendi Google yedeğine girer. Kayıt yeri olarak "Sunucu" seçerseniz veya web uygulamasını kullanıyorsanız kayıtlar sunucuda durur.',
    ],
  ),
  (
    title: 'Hangi bilgiler tutulur',
    paragraphs: <String>[
      'Hesap: telefonda hesapsız kullanabilirsiniz. Hesap oluşturursanız ad soyad, e-posta ve şifreniz tutulur. Şifre ile kurtarma anahtarı okunabilir halde tutulmaz, yalnızca geri çevrilemeyen özetleri saklanır.',
      'Araçlar: plaka, araç adı, araç ve yakıt türü, kilometre ve depo hacmi. Torpido bölümüne yazarsanız sigorta ve kasko poliçe numarası, yol yardım telefonu, lastik ve yağ bilgisi.',
      'Kayıtlar: yakıt dolumları, giderler, hatırlatıcılar, istasyon adı, notlar ve eklediğiniz fotoğraflar.',
      'Sürücüler: yazarsanız sürücünün adı, telefonu ve notu. Başka birinin bilgisini giriyorsanız ona haber vermek size düşer.',
      'Konumunuz, rehberiniz ve reklam kimliğiniz okunmaz.',
    ],
  ),
  (
    title: 'Fiş ve sayaç fotoğrafları',
    paragraphs: <String>[
      'Fotoğraf, telefonunuzda veya tarayıcınızda okunur. Okumak için başka bir yere gönderilmez.',
      'Kart numarası, vergi ve kimlik numarası, adres gibi satırlar kayıttan önce karartılır, fotoğraftaki konum ve cihaz bilgisi silinir. Uygulama yalnızca bu karartılmış hali saklar. Galerinizdeki asıl fotoğrafa dokunulmaz.',
      'Karartma otomatiktir ve bir satırı kaçırabilir. Kaydetmeden önce fotoğrafa bakın, gerekirse kaldırın.',
      'Telefonda yazıyı Google ML Kit okur. Görüntü telefondan çıkmaz, ancak Google bu aracın çalışmasıyla ilgili cihaz modeli, uygulama sürümü ve hata kodu gibi teknik bilgiler toplayabilir.',
    ],
  ),
  (
    title: 'Bilgiler neden kullanılır',
    paragraphs: <String>[
      'Kayıtlarınız size tüketim, gider ve hatırlatıcı göstermek için kullanılır. Dayanağı, istediğiniz hizmeti sunmaktır (KVKK madde 5/2-c).',
      'Sunucu, hesabınızı deneme yanılmayla açmaya çalışanları durdurmak için istek yapan IP adresini kısa süre bellekte tutar. Dayanağı, güvenliği sağlamaktaki meşru menfaattir (KVKK madde 5/2-f).',
    ],
  ),
  (
    title: 'Kimlerle paylaşılır',
    paragraphs: <String>[
      'Bilgileriniz reklam veya analiz şirketleriyle paylaşılmaz. Yetkili bir makam yasal olarak isterse verilmesi gerekebilir.',
      'Sunucuda hesap açarken adresinize doğrulama kodu gönderilir. Bu e-postayı taşıyan sağlayıcı (Gmail kullanılıyorsa Google) adresinizi ve kodu görür.',
      'Android\'de otomatik yedek: araçlar, kayıtlar, sürücüler ve torpido bilgileri, telefonunuzda Google yedeği açıksa sizin Google hesabınıza yüklenir. Fotoğraflar, şifreniz ve oturumunuz bu yedeğe girmez, biz bu yedeği göremeyiz. Garaj sayfasından kapatabilirsiniz.',
      'PDF, tablo ve yedek dosyalarını siz oluşturur, kime göndereceğinize siz karar verirsiniz.',
      'Telefonda başka birinin sunucu adresini yazarsanız oradaki kayıtlardan o sunucuyu işleten sorumludur.',
    ],
  ),
  (
    title: 'Çerez ve tarayıcı kaydı',
    paragraphs: <String>[
      'Web uygulaması yalnızca oturumunuzu açık tutan tek bir çerez kullanır. Çerez 30 dakika işlem yapılmazsa, en geç 12 saatte veya çıkış yapınca geçersiz olur. Dil, tema, gördüğünüz son sürüm, hesap numaranız ve son işlem zamanınız tarayıcınızda saklanır.',
      'Reklam veya izleme çerezi yoktur.',
    ],
  ),
  (
    title: 'Ne kadar saklanır, nasıl silinir',
    paragraphs: <String>[
      'Kayıtlar siz silene kadar durur. Bir kaydı silince fotoğrafı da silinir.',
      'Garaj sayfasında "Hesabı sil" hesabınızı, araçlarınızı, bütün kayıtları ve fotoğrafları kaldırır. Bu işlem geri alınamaz.',
      'Sunucu her gün yedek alır. Sildiğiniz bilgiler yedeklerde yaklaşık 14 gün daha durur, sonra yedekle birlikte silinir.',
      'Kayıtlar telefonunuzdaysa uygulamayı kaldırmak da onları siler. Otomatik yedek açıksa Google yedeğindeki kopya kalır ve uygulamayı yeniden kurunca size sorularak geri yüklenir. Otomatik yedeği kapatınca veya kayıtlarınızı silince telefondaki yedek dosyası hemen silinir, Google hesabınızdaki kopya telefonun sonraki yedeğinde yenilenir. O kopyayı Google hesabınızın yedekler bölümünden de silebilirsiniz. iPhone\'da iCloud yedeği açıksa Apple uygulama verilerini de yedekleyebilir.',
    ],
  ),
  (
    title: 'Haklarınız',
    paragraphs: <String>[
      'KVKK madde 11 uyarınca bilgilerinizin işlenip işlenmediğini öğrenebilir, bir kopyasını, düzeltilmesini veya silinmesini isteyebilir, işlenmesine itiraz edebilirsiniz. Avrupa Birliği\'ndeyseniz GDPR kapsamındaki haklarınız da geçerlidir.',
      'Kayıtlarınızı Rapor sayfasındaki "Aktar" bölümünden kendiniz indirebilirsiniz. Diğer istekleriniz için bize yazın, en geç 30 gün içinde yanıtlarız. Yanıttan memnun kalmazsanız Kişisel Verileri Koruma Kurulu\'na başvurabilirsiniz.',
    ],
  ),
  (
    title: 'Değişiklikler',
    paragraphs: <String>[
      'Bu metin değişirse tarihi de değişir ve yeni hali burada yayınlanır.',
    ],
  ),
];

const List<PolicySection> _english = <PolicySection>[
  (
    title: 'In short',
    paragraphs: <String>[
      'Kontak keeps track of fuel, maintenance and costs for your vehicles. It shows no ads, does not track you and does not sell your data.',
      'On your phone, your records stay on the phone and are not sent to us. On Android, if automatic backup is on, a copy is included in your phone\'s own Google backup. If you choose "Server" as the place to keep them, or use the web app, they are kept on the server.',
    ],
  ),
  (
    title: 'What is stored',
    paragraphs: <String>[
      'Account: you can use the phone app without one. If you create an account, your full name, email and password are kept. The password and recovery key are never kept in readable form, only as hashes that cannot be reversed.',
      'Vehicles: plate, vehicle name, vehicle and fuel type, mileage and tank size. If you fill in the glovebox: insurance policy numbers, roadside assistance phone, tyre and oil details.',
      'Records: fill-ups, expenses, reminders, station names, notes and the photos you add.',
      'Drivers: the name, phone and note of a driver, if you enter them. If you enter someone else\'s details, it is up to you to let them know.',
      'Your location, contacts and advertising ID are not read.',
    ],
  ),
  (
    title: 'Receipt and odometer photos',
    paragraphs: <String>[
      'Photos are read on your phone or in your browser. They are not sent anywhere to be read.',
      'Lines such as card numbers, tax and identity numbers and addresses are blacked out before saving, and location and device details are removed from the photo. The app keeps only this version. The original in your gallery is not touched.',
      'This happens automatically and can miss a line. Look at the photo before saving and remove it if needed.',
      'On the phone, text is read by Google ML Kit. The image stays on the phone, but Google may collect technical information about how the tool runs, such as device model, app version and error codes.',
    ],
  ),
  (
    title: 'Why it is used',
    paragraphs: <String>[
      'Your records are used to show you consumption, costs and reminders. The basis is providing the service you asked for (GDPR Article 6(1)(b)).',
      'To stop people guessing their way into your account, the server keeps the IP address of requests in memory for a short time. The basis is our legitimate interest in security (GDPR Article 6(1)(f)).',
    ],
  ),
  (
    title: 'Who it is shared with',
    paragraphs: <String>[
      'Your data is not shared with advertising or analytics companies. We may have to hand it over if an authority with the legal power to do so requires it.',
      'When you open an account on the server, a verification code is sent to your address. The provider that carries this email (Google, if Gmail is used) sees your address and the code.',
      'Automatic backup on Android: vehicles, records, drivers and glovebox details are uploaded to your own Google account if Google backup is on for your phone. Photos, your password and your session are not included, and we cannot see this backup. You can turn it off on the Garage page.',
      'You create PDF, spreadsheet and backup files yourself, and you decide who receives them.',
      'If you enter someone else\'s server address on your phone, whoever runs that server is responsible for the records on it.',
    ],
  ),
  (
    title: 'Cookies and browser storage',
    paragraphs: <String>[
      'The web app uses a single cookie that keeps you signed in. It expires after 30 minutes without activity, after 12 hours at most, or when you sign out. Language, theme, the last version you saw, your account number and the time of your last activity are stored in your browser.',
      'There are no advertising or tracking cookies.',
    ],
  ),
  (
    title: 'How long it is kept and how to delete it',
    paragraphs: <String>[
      'Records stay until you delete them. Deleting a record also deletes its photo.',
      '"Delete account" on the Garage page removes your account, vehicles, all records and photos. This cannot be undone.',
      'The server makes a backup every day. Data you delete stays in the backups for about 14 more days and is then removed with them.',
      'If records are kept on your phone, uninstalling the app deletes them too. If automatic backup is on, the copy in your Google backup remains, and the app offers to restore it when you install it again. Turning automatic backup off or deleting your records removes the backup file from the phone at once; the copy in your Google account is refreshed with the phone\'s next backup. You can also delete that copy in the backups section of your Google account. On iPhone, Apple may include app data in your iCloud backup if that is turned on.',
    ],
  ),
  (
    title: 'Your rights',
    paragraphs: <String>[
      'You can ask whether your data is processed, get a copy, have it corrected or deleted, and object to its processing, under Article 11 of the Turkish data protection law (KVKK) and, if you are in the European Union, under the GDPR.',
      'You can download your records yourself under "Transfer" on the Reports page. For anything else, write to us and we will reply within 30 days. If you are not satisfied with the reply, you can complain to the Turkish Personal Data Protection Board or your local authority.',
    ],
  ),
  (
    title: 'Changes',
    paragraphs: <String>[
      'If this text changes, its date changes too and the new version is published here.',
    ],
  ),
];

/// Herkese açık sayfa. Betik ve dış kaynak içermez.
String privacyPageHtml(AppLanguage language) {
  final bool en = language == AppLanguage.english;
  String esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
  final String date =
      '${kPrivacyPolicyDate.day.toString().padLeft(2, '0')}.'
      '${kPrivacyPolicyDate.month.toString().padLeft(2, '0')}.'
      '${kPrivacyPolicyDate.year}';
  final StringBuffer body = StringBuffer();
  for (final PolicySection s in privacyPolicy(language)) {
    body.writeln('<h2>${esc(s.title)}</h2>');
    for (final String p in s.paragraphs) {
      body.writeln('<p>${esc(p)}</p>');
    }
  }
  final String title = en ? 'Privacy policy' : 'Gizlilik politikası';
  return '''
<!DOCTYPE html>
<html lang="${language.code}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>$title | Kontak</title>
<link rel="icon" type="image/png" href="favicon.png">
<link rel="stylesheet" href="policy.css">
</head>
<body>
<header><div><a class="brand" href="./">Kontak</a><a href="${en ? 'gizlilik' : 'privacy'}" lang="${en ? 'tr' : 'en'}">${en ? 'Türkçe' : 'English'}</a></div></header>
<main>
<h1>$title</h1>
<p class="date">$date</p>
$body<h2>${en ? 'Contact' : 'İletişim'}</h2>
<p>${en ? 'The data controller is the developer of Kontak.' : 'Veri sorumlusu Kontak uygulamasının geliştiricisidir.'} <a href="mailto:$kPrivacyContactEmail">$kPrivacyContactEmail</a></p>
</main>
</body>
</html>
''';
}
