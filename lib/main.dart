import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/l10n/l10n.dart';
import 'core/theme/app_theme.dart';
import 'data/datasources/remote/remote_api_client.dart';
import 'data/services/photo_store.dart';
import 'domain/entities/app_release.dart';
import 'domain/services/release_notes.dart';
import 'presentation/providers/auth_provider.dart';
import 'presentation/providers/auto_backup_provider.dart';
import 'presentation/providers/release_provider.dart';
import 'presentation/screens/home/home_shell_screen.dart';
import 'presentation/screens/start/intro_screen.dart';
import 'presentation/screens/start/loading_screen.dart';
import 'presentation/screens/start/update_screen.dart';
import 'presentation/screens/start/welcome_screen.dart';
import 'presentation/screens/start/whats_new_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: YakitTakipApp()));
}

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

class YakitTakipApp extends ConsumerStatefulWidget {
  const YakitTakipApp({super.key});

  @override
  ConsumerState<YakitTakipApp> createState() => _YakitTakipAppState();
}

class _YakitTakipAppState extends ConsumerState<YakitTakipApp> {
  bool _introDone = false;
  bool _settingsLoaded = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    RemoteApiClient.sessionExpiredSignal.addListener(_onSessionExpired);
    _lifecycle = AppLifecycleListener(
      onHide: () => unawaited(ref.read(autoBackupProvider.notifier).run()),
    );
    // Açılış bunu beklemez
    unawaited(PhotoStore.locate());
    // Dil okunmadan metin gösterilmez; ekran sonradan dil değiştirmesin
    Future.wait<void>(<Future<void>>[
      ref.read(languageProvider.notifier).loaded,
      ref.read(releaseMemoryProvider.notifier).loaded,
    ]).whenComplete(() {
      if (!mounted) return;
      setState(() => _settingsLoaded = true);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    RemoteApiClient.sessionExpiredSignal.removeListener(_onSessionExpired);
    super.dispose();
  }

  /// Sunucu jetonu reddetti: kullanıcıyı giriş ekranına döndür.
  void _onSessionExpired() {
    if (ref.read(authControllerProvider).user == null) return;
    ref.read(authControllerProvider.notifier).signOut();
  }

  /// Metinler `tr()` ile okunur, yani Flutter dile bağımlı widget'ları
  /// bilemez: dil değişince açık ekranların hepsi yeniden çizilir.
  void _rebuildAll() {
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
  }

  Widget _firstScreen({required bool signedIn, required AppUpdate? update}) {
    if (update != null && update.required) return UpdateScreen(update: update);
    final AppVersion? seen = ref.watch(releaseMemoryProvider).lastSeen;
    void done() => ref.read(releaseMemoryProvider.notifier).markSeen();
    return switch (startStep(lastSeen: seen, signedIn: signedIn)) {
      StartStep.intro => IntroScreen(onDone: done),
      StartStep.whatsNew => WhatsNewScreen(
        releases: releasesAfter(seen),
        onDone: done,
      ),
      StartStep.none =>
        signedIn ? const HomeShellScreen() : const WelcomeScreen(),
    };
  }

  @override
  Widget build(BuildContext context) {
    // Giriş yapınca giriş formu, çıkınca açık kalmış ekranlar (yakıt formu,
    // torpido vb.) yeni ana sayfanın üzerinde kalmasın: kök rotaya dön.
    ref.listen<String?>(
      authControllerProvider.select((AuthState s) => s.user?.id),
      (String? previous, String? next) {
        if (previous != next) {
          rootNavigatorKey.currentState?.popUntil(
            (Route<dynamic> r) => r.isFirst,
          );
        }
      },
    );
    // Yanıt gelene kadar başka bir ekran açılmış olabilir
    ref.listen<AsyncValue<AppUpdate?>>(appUpdateProvider, (_, next) {
      if (next.value?.required ?? false) {
        rootNavigatorKey.currentState?.popUntil(
          (Route<dynamic> r) => r.isFirst,
        );
      }
    });
    ref.listen<AppLanguage>(languageProvider, (_, _) => _rebuildAll());
    final AppLanguage language = ref.watch(languageProvider);
    final AuthState authState = ref.watch(authControllerProvider);
    final AppUpdate? update = ref.watch(appUpdateProvider).value;
    final ThemeMode themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      navigatorKey: rootNavigatorKey,
      title: 'Kontak',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      locale: language == AppLanguage.english
          ? const Locale('en', 'GB')
          : const Locale('tr', 'TR'),
      supportedLocales: const <Locale>[Locale('tr', 'TR'), Locale('en', 'GB')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // Geçişte iki sayfa da yarı saydamken arkadan siyah görünmesin
      home: ColoredBox(
        color: AppColors.petrol,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: authState.isInitializing || !_settingsLoaded || !_introDone
              ? LoadingScreen(
                  onIntroDone: () => setState(() => _introDone = true),
                )
              : _firstScreen(signedIn: authState.user != null, update: update),
        ),
      ),
    );
  }
}
