import '../l10n/l10n.dart';

enum DataBackendMode {
  /// Cihaz içi donanım destekli güvenli kasa (Keychain/Keystore) + SQLite.
  /// Kullanıcıdan hiçbir sunucu kurulumu istemeden anında çalışır.
  localSecure,

  /// Uygulama büyüdüğünde backend/ klasöründeki güvenli REST API'ye bağlanır.
  remoteApi,
}

class AppConfig {
  const AppConfig({
    this.mode = DataBackendMode.localSecure,
    this.apiBaseUrl = const String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'http://10.0.2.2:4000/api/v1',
    ),
  });

  final DataBackendMode mode;
  final String apiBaseUrl;

  static const String _versionCheckUrl = String.fromEnvironment(
    'VERSION_CHECK_URL',
  );
  static const String _appStoreId = String.fromEnvironment('APP_STORE_ID');

  /// Sürüm bilgisinin okunacağı adres; tanımlı değilse kontrol kapalıdır.
  String? get versionCheckUrl {
    final String url = _versionCheckUrl.isNotEmpty
        ? _versionCheckUrl
        : (mode == DataBackendMode.remoteApi ? '$apiBaseUrl/app-version' : '');
    return url.isEmpty || validateApiBaseUrl(url) != null ? null : url;
  }

  /// Mağaza sayfası. Bilerek sunucudan alınmaz (spec 18).
  static Uri? storeUrl({required bool isIOS}) => isIOS
      ? (_appStoreId.isEmpty
            ? null
            : Uri.https('apps.apple.com', '/app/id$_appStoreId'))
      : Uri.https('play.google.com', '/store/apps/details', <String, String>{
          'id': 'com.yakittakip.yakit_takip',
        });

  /// Giriş ekranında "Sunucu" seçeneği. Mağaza sürümünde ancak sunucu adresi
  /// derlemeye yazıldıysa görünür; yoksa kullanıcı işe yaramayan bir geliştirici
  /// ayarıyla karşılaşır (spec 24).
  static bool offersServer({
    bool releaseMode = const bool.fromEnvironment('dart.vm.product'),
    bool addressBuiltIn = const bool.hasEnvironment('API_BASE_URL'),
  }) => !releaseMode || addressBuiltIn;

  static const int maxFailedLoginAttempts = 5;
  static const Duration lockoutDuration = Duration(minutes: 3);
  static const int highDistanceWarningThresholdKm = 2500;

  /// Şifre ve JWT düz HTTP üzerinden gönderilmemeli: uzak sunucu için HTTPS zorunludur.
  /// Geliştirme kolaylığı için yalnızca yerel/emülatör adreslerinde HTTP kabul edilir.
  static String? validateApiBaseUrl(
    String raw, {
    bool releaseMode = const bool.fromEnvironment('dart.vm.product'),
  }) {
    final Uri? uri = Uri.tryParse(raw.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return tr(
        'Geçerli bir API adresi giriniz (ör. https://api.ornek.com/api/v1).',
      );
    }
    const Set<String> localHosts = <String>{
      'localhost',
      '127.0.0.1',
      '10.0.2.2',
      '10.0.3.2',
    };
    if (uri.scheme == 'https') return null;
    // Sürüm derlemesinde 10.0.2.2 / 10.0.3.2 gerçek cihazda yönlendirilebilir
    // LAN adresleridir: düz HTTP yalnızca geliştirme derlemesinde kabul edilir.
    if (!releaseMode && uri.scheme == 'http' && localHosts.contains(uri.host)) {
      return null;
    }
    return tr('Güvenlik için sunucu adresi https:// ile başlamalıdır.');
  }

  AppConfig copyWith({DataBackendMode? mode, String? apiBaseUrl}) {
    return AppConfig(
      mode: mode ?? this.mode,
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
    );
  }
}
