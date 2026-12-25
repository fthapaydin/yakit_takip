class AppException implements Exception {
  const AppException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AppUser {
  const AppUser({
    required this.id,
    required this.fullName,
    required this.email,
    required this.createdAt,
  });

  final String id;
  final String fullName;
  final String email;
  final DateTime createdAt;

  /// Hesap oluşturmadan kullanan kişi (spec 25 §1).
  bool get isGuest => email.isEmpty;

  factory AppUser.fromMap(Map<String, Object?> map) {
    return AppUser(
      id: map['id']! as String,
      fullName: (map['full_name'] ?? map['fullName'])! as String,
      email: map['email']! as String,
      createdAt: DateTime.parse(
        (map['created_at'] ?? map['createdAt'])! as String,
      ).toLocal(),
    );
  }
}

/// Sunucu adresi doğrulamadan hesap açmaz: kod e-postayla gider, hesap
/// [ticket] ve kodla açılır.
class EmailCodeRequired implements Exception {
  const EmailCodeRequired({
    required this.ticket,
    required this.email,
    required this.minutes,
  });

  final String ticket;
  final String email;
  final int minutes;
}

class AuthRegistrationOutcome {
  const AuthRegistrationOutcome({
    required this.user,
    required this.recoveryKey,
  });

  final AppUser user;
  final String recoveryKey;
}
