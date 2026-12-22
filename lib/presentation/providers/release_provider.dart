import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../data/datasources/local/secure_session_vault.dart';
import '../../data/datasources/remote/remote_api_client.dart';
import '../../domain/entities/app_release.dart';
import '../../domain/services/release_notes.dart';
import 'auth_provider.dart';

class ReleaseMemory {
  const ReleaseMemory({this.lastSeen, this.postponed});

  /// Tanıtımı veya yenilikleri en son hangi sürümde gördü.
  final AppVersion? lastSeen;

  /// "Sonra" denen güncelleme.
  final AppVersion? postponed;
}

class ReleaseMemoryNotifier extends Notifier<ReleaseMemory> {
  static const String lastSeenKey = 'last_seen_version';
  static const String _postponedKey = 'postponed_update';

  late Future<void> _loaded;

  /// Kayıt okununca tamamlanır; açılış ekranı bunu bekler.
  Future<void> get loaded => _loaded;

  @override
  ReleaseMemory build() {
    final SessionVault vault = ref.watch(sessionVaultProvider);
    _loaded = Future<void>.microtask(() => _restore(vault));
    return const ReleaseMemory();
  }

  Future<void> _restore(SessionVault vault) async {
    ReleaseMemory memory;
    try {
      memory = ReleaseMemory(
        lastSeen: AppVersion.tryParse(await vault.read(lastSeenKey)),
        postponed: AppVersion.tryParse(await vault.read(_postponedKey)),
      );
    } catch (_) {
      // Okunamıyorsa her açılışta tanıtım göstermektense hiç gösterme
      memory = const ReleaseMemory(lastSeen: kAppVersion);
    }
    if (ref.mounted) state = memory;
  }

  Future<void> markSeen() async {
    state = ReleaseMemory(lastSeen: kAppVersion, postponed: state.postponed);
    await _write(lastSeenKey, kAppVersion);
  }

  Future<void> postpone(AppVersion version) async {
    state = ReleaseMemory(lastSeen: state.lastSeen, postponed: version);
    await _write(_postponedKey, version);
  }

  Future<void> _write(String key, AppVersion version) async {
    try {
      await ref.read(sessionVaultProvider).write(key, '$version');
    } catch (_) {
      // Yazılamazsa ekran bir sonraki açılışta yeniden görünür
    }
  }
}

final NotifierProvider<ReleaseMemoryNotifier, ReleaseMemory>
releaseMemoryProvider = NotifierProvider<ReleaseMemoryNotifier, ReleaseMemory>(
  ReleaseMemoryNotifier.new,
);

/// Sürüm bilgisini getirir; testte değiştirilir.
final Provider<Future<Map<String, Object?>> Function(String url)>
versionFetcherProvider =
    Provider<Future<Map<String, Object?>> Function(String url)>(
      (Ref ref) =>
          (String url) => RemoteApiClient(baseUrl: url).getJson(''),
    );

/// Bekleyen güncelleme. Adres tanımlı değilse ağa çıkılmaz; hata olursa
/// uygulama güncelleme yokmuş gibi çalışır.
final FutureProvider<AppUpdate?> appUpdateProvider = FutureProvider<AppUpdate?>(
  (Ref ref) async {
    final String? url = ref.watch(
      appConfigProvider.select((AppConfig c) => c.versionCheckUrl),
    );
    if (url == null) return null;
    try {
      return AppUpdate.evaluate(
        await ref.read(versionFetcherProvider)(url),
        current: kAppVersion,
      );
    } catch (_) {
      return null;
    }
  },
);

/// Uygulamanın mağaza sayfası; iOS'ta mağaza kimliği verilmediyse null.
Uri? get storeUrl =>
    AppConfig.storeUrl(isIOS: defaultTargetPlatform == TargetPlatform.iOS);

Future<bool> openStore() async {
  final Uri? url = storeUrl;
  if (url == null) return false;
  try {
    return await launchUrl(url, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
