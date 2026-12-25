import '../entities/app_user.dart';

abstract class AuthRepository {
  Future<AppUser?> restoreSession();

  /// Telefondaki hesapsız kullanıcıyı açar, yoksa oluşturur.
  Future<AppUser> startAsGuest();

  /// Sunucu e-posta doğruluyorsa [EmailCodeRequired] fırlatır. [guestId]
  /// verilirse yeni hesap açılmaz, hesapsız kullanıcıya e-posta ve şifre eklenir.
  Future<AuthRegistrationOutcome> register({
    required String fullName,
    required String email,
    required String password,
    String? guestId,
  });

  Future<AuthRegistrationOutcome> verifyEmail({
    required String ticket,
    required String code,
  });

  Future<void> resendEmailCode(String ticket);

  Future<AppUser> signIn({required String email, required String password});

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

  /// Hesabı, araçları, kayıtları ve fotoğrafları geri dönüşsüz siler.
  /// Hesapsız kullanıcının şifresi yoktur, [password] okunmaz.
  Future<void> deleteAccount({
    required String userId,
    required String password,
  });

  Future<void> signOut();
}
