import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../data/datasources/local/app_database.dart';
import '../../data/datasources/local/secure_session_vault.dart';
import '../../data/datasources/remote/remote_api_client.dart';
import '../../data/repositories/hybrid_auth_repository.dart';
import '../../data/services/reminder_notification_service.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/repositories/auth_repository.dart';

class AuthState {
  const AuthState({
    this.user,
    this.isInitializing = true,
    this.isSubmitting = false,
    this.errorMessage,
    this.pendingRecoveryKey,
  });

  final AppUser? user;
  final bool isInitializing;
  final bool isSubmitting;
  final String? errorMessage;

  /// Yeni kayıt sonrasında kullanıcının not etmesi için tek seferlik gösterilen kurtarma anahtarı.
  final String? pendingRecoveryKey;

  AuthState copyWith({
    AppUser? user,
    bool clearUser = false,
    bool? isInitializing,
    bool? isSubmitting,
    String? errorMessage,
    bool clearError = false,
    String? pendingRecoveryKey,
    bool clearRecoveryKey = false,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      isInitializing: isInitializing ?? this.isInitializing,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      pendingRecoveryKey: clearRecoveryKey
          ? null
          : (pendingRecoveryKey ?? this.pendingRecoveryKey),
    );
  }
}

final Provider<AppDatabase> appDatabaseProvider = Provider<AppDatabase>((
  Ref ref,
) {
  return AppDatabase();
});

final Provider<SessionVault> sessionVaultProvider = Provider<SessionVault>((
  Ref ref,
) {
  return HardwareSecureSessionVault();
});

class AppConfigNotifier extends Notifier<AppConfig> {
  @override
  AppConfig build() => const AppConfig();

  void updateMode(DataBackendMode mode, {String? apiBaseUrl}) {
    state = state.copyWith(
      mode: mode,
      apiBaseUrl: apiBaseUrl ?? state.apiBaseUrl,
    );
  }
}

final NotifierProvider<AppConfigNotifier, AppConfig> appConfigProvider =
    NotifierProvider<AppConfigNotifier, AppConfig>(AppConfigNotifier.new);

final Provider<RemoteApiClient> remoteApiClientProvider =
    Provider<RemoteApiClient>((Ref ref) {
      final AppConfig cfg = ref.watch(appConfigProvider);
      return RemoteApiClient(baseUrl: cfg.apiBaseUrl);
    });

final Provider<AuthRepository> authRepositoryProvider =
    Provider<AuthRepository>((Ref ref) {
      return HybridAuthRepository(
        database: ref.watch(appDatabaseProvider),
        sessionVault: ref.watch(sessionVaultProvider),
        config: ref.watch(appConfigProvider),
        remoteClient: ref.watch(remoteApiClientProvider),
      );
    });

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    final AuthRepository repo = ref.watch(authRepositoryProvider);
    Future<void>.microtask(() => _restore(repo));
    return const AuthState(isInitializing: true);
  }

  Future<void> _restore(AuthRepository repo) async {
    try {
      final AppUser? restored = await repo.restoreSession();
      state = AuthState(user: restored, isInitializing: false);
    } catch (_) {
      state = const AuthState(isInitializing: false);
    }
  }

  Future<bool> signIn({required String email, required String password}) async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final AppUser user = await ref
          .read(authRepositoryProvider)
          .signIn(email: email, password: password);
      state = AuthState(user: user, isInitializing: false);
      return true;
    } on AppException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Giriş sırasında beklenmeyen bir hata oluştu.',
      );
      return false;
    }
  }

  Future<String?> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final AuthRegistrationOutcome outcome = await ref
          .read(authRepositoryProvider)
          .register(fullName: fullName, email: email, password: password);
      state = AuthState(
        user: outcome.user,
        isInitializing: false,
        pendingRecoveryKey: outcome.recoveryKey,
      );
      return outcome.recoveryKey;
    } on AppException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      return null;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Kayıt işlemi sırasında bir hata oluştu.',
      );
      return null;
    }
  }

  /// Başarılıysa kullanıcıya gösterilmesi gereken YENİ kurtarma anahtarını döndürür.
  Future<String?> resetPassword({
    required String email,
    required String recoveryKey,
    required String newPassword,
  }) async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final String nextKey = await ref
          .read(authRepositoryProvider)
          .resetPasswordWithRecoveryKey(
            email: email,
            recoveryKey: recoveryKey,
            newPassword: newPassword,
          );
      state = state.copyWith(isSubmitting: false, clearError: true);
      return nextKey;
    } on AppException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      return null;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Şifre sıfırlama işlemi tamamlanamadı.',
      );
      return null;
    }
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final AppUser? currentUser = state.user;
    if (currentUser == null) return false;
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      await ref
          .read(authRepositoryProvider)
          .changePassword(
            userId: currentUser.id,
            currentPassword: currentPassword,
            newPassword: newPassword,
          );
      state = state.copyWith(isSubmitting: false, clearError: true);
      return true;
    } on AppException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Şifre güncellenirken bir hata oluştu.',
      );
      return false;
    }
  }

  void dismissRecoveryKeyBanner() {
    state = state.copyWith(clearRecoveryKey: true);
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }

  Future<void> signOut() async {
    // Bu kullanıcının hatırlatıcı bildirimleri sonraki kullanıcıya görünmesin
    await ref.read(reminderNotificationServiceProvider).cancelAll();
    await ref.read(authRepositoryProvider).signOut();
    state = const AuthState(isInitializing: false);
  }
}

final NotifierProvider<AuthController, AuthState> authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const String _themeKey = 'preferred_theme_mode';

  @override
  ThemeMode build() {
    final SessionVault vault = ref.watch(sessionVaultProvider);
    Future<void>.microtask(() async {
      final String? saved = await vault.read(_themeKey);
      if (saved == 'dark') {
        state = ThemeMode.dark;
      } else if (saved == 'light') {
        state = ThemeMode.light;
      }
    });
    return ThemeMode.light;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    final String code = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
    await ref.read(sessionVaultProvider).write(_themeKey, code);
  }

  Future<void> toggleLightDark() async {
    await setThemeMode(
      state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark,
    );
  }
}

final NotifierProvider<ThemeModeNotifier, ThemeMode> themeModeProvider =
    NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);
