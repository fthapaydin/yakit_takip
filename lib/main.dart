import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'presentation/providers/auth_provider.dart';
import 'presentation/screens/auth/sign_in_screen.dart';
import 'presentation/screens/home/home_shell_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: YakitTakipApp()));
}

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

class YakitTakipApp extends ConsumerWidget {
  const YakitTakipApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Çıkışta/oturum düşünce üstte açık kalmış ekranlar (yakıt formu, torpido vb.)
    // giriş ekranının üzerinde kalmasın: kök rotaya dön.
    ref.listen<String?>(
      authControllerProvider.select((AuthState s) => s.user?.id),
      (String? previous, String? next) {
        if (previous != null && next == null) {
          rootNavigatorKey.currentState?.popUntil(
            (Route<dynamic> r) => r.isFirst,
          );
        }
      },
    );
    final AuthState authState = ref.watch(authControllerProvider);
    final ThemeMode themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      navigatorKey: rootNavigatorKey,
      title: 'Kontak',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      locale: const Locale('tr', 'TR'),
      supportedLocales: const <Locale>[Locale('tr', 'TR'), Locale('en', 'US')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: authState.isInitializing
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : (authState.user == null
                ? const SignInScreen()
                : const HomeShellScreen()),
    );
  }
}
