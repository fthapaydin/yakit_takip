import '../../core/l10n/l10n.dart';
import '../entities/app_release.dart';

/// Yüklü sürüm. `pubspec.yaml` ile aynı olmalıdır; test denetler.
const AppVersion kAppVersion = AppVersion(1, 3, 0);

/// Sürüm notları, en yeni en üstte. Yeni sürümde buraya kayıt eklenir,
/// [kAppVersion] ve `pubspec.yaml` artırılır (spec 18).
List<AppRelease> get appReleases => <AppRelease>[
  AppRelease(
    version: const AppVersion(1, 3, 0),
    date: DateTime(2026, 12, 25),
    changes: <(String, String)>[
      (
        tr('Hesapsız başla'),
        tr('Telefonda ad, e-posta ve şifre yazmadan kayda başlanır.'),
      ),
      (
        tr('Otomatik yedek'),
        tr('Android’de kayıtlar telefonun kendi Google yedeğine eklenir.'),
      ),
      (
        tr('Motosiklet ve ticari araç'),
        tr('Araç türü seçilir, küçük depolar da yazılabilir.'),
      ),
    ],
  ),
  AppRelease(
    version: const AppVersion(1, 2, 0),
    date: DateTime(2026, 12, 23),
    changes: <(String, String)>[
      (
        tr('Aylık bütçe'),
        tr('Ay bitmeden ne kadar kaldığını özette görürsünüz.'),
      ),
      (
        tr('Yıl özeti'),
        tr('Yolunuz, gideriniz ve en pahalı ayınız paylaşılabilir tek kartta.'),
      ),
      (
        tr('Yenilenen ekranlar'),
        tr(
          'Özette yaklaşan işler ve bu ayın gideri, raporda gider dağılımı var.',
        ),
      ),
      (
        tr('Gizlilik politikası'),
        tr('Hangi bilginin nerede durduğu Garaj sayfasında yazar.'),
      ),
      (
        tr('Hesabı sil'),
        tr('Hesap, kayıtlar ve fotoğraflarla birlikte silinir.'),
      ),
      (
        tr('Kayıt denetimi'),
        tr('Hatalı değerler telefonda ve web’de aynı kurallarla durdurulur.'),
      ),
    ],
  ),
  AppRelease(
    version: const AppVersion(1, 1, 0),
    date: DateTime(2026, 12, 22),
    changes: <(String, String)>[
      (
        tr('Yeni görünüm'),
        tr('Ekranlar sadeleşti, renkler ve yazı tipi değişti.'),
      ),
      (
        tr('Türkçe ve İngilizce'),
        tr('Telefonunuzun diliyle açılır, Garaj sayfasından değişir.'),
      ),
      (
        tr('İngilizce fişler'),
        tr('Galon ve mil, litre ve kilometreye çevrilir.'),
      ),
      (tr('Zor fişler'), tr('Eğik, soluk ve yırtık fişler daha iyi okunur.')),
    ],
  ),
];

/// [seen] sürümünden sonra çıkanlar; [seen] yoksa hepsi.
List<AppRelease> releasesAfter(AppVersion? seen) => <AppRelease>[
  for (final AppRelease r in appReleases)
    if (seen == null || r.version > seen) r,
];

/// Yükleme ekranından sonra araya giren ekran.
enum StartStep { intro, whatsNew, none }

StartStep startStep({required AppVersion? lastSeen, required bool signedIn}) {
  if (lastSeen == null) {
    // Oturum varsa kullanıcı, sürüm kaydı tutulmayan eski sürümden geliyor
    return signedIn ? StartStep.whatsNew : StartStep.intro;
  }
  return lastSeen < kAppVersion ? StartStep.whatsNew : StartStep.none;
}
