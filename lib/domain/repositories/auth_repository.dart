import '../entities/app_user.dart';

abstract class AuthRepository {
  Future<AppUser?> restoreSession();

  Future<AuthRegistrationOutcome> register({
    required String fullName,
    required String email,
    required String password,
  });

  Future<AppUser> signIn({
    required String email,
    required String password,
  });

  /// Başarılı sıfırlamada eski kurtarma anahtarı geçersiz olur ve YENİ anahtar döner
  /// (tek kullanımlık anahtar; kullanıcıya mutlaka gösterilmelidir).
  Future<String> resetPasswordWithRecoveryKey({
    required String email,
    required String recoveryKey,
    required String newPassword,
  });

  Future<void> changePassword({
    required String userId,
    required String currentPassword,
    required String newPassword,
  });

  Future<void> signOut();
}
