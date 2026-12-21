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

  static const int maxFailedLoginAttempts = 5;
  static const Duration lockoutDuration = Duration(minutes: 3);
  static const int highDistanceWarningThresholdKm = 2500;

  AppConfig copyWith({
    DataBackendMode? mode,
    String? apiBaseUrl,
  }) {
    return AppConfig(
      mode: mode ?? this.mode,
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
    );
  }
}
