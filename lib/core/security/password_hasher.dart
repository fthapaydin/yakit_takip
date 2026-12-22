import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Şifreleri ve kurtarma anahtarlarını düz metin saklamamak için
/// PBKDF2-HMAC-SHA256 + kriptografik rastgele salt ve sabit zamanlı karşılaştırma sağlar.
class PasswordHasher {
  const PasswordHasher._();

  static const int defaultIterations = 60000;
  static const int derivedKeyLength = 32;
  static const String _recoveryAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  static String generateSalt({int length = 16}) {
    final Random random = Random.secure();
    final Uint8List bytes = Uint8List(length);
    for (int i = 0; i < length; i++) {
      bytes[i] = random.nextInt(256);
    }
    return base64UrlEncode(bytes);
  }

  /// Kullanıcıya hesap kurtarma ("Şifremi Unuttum") için gösterilecek okunaklı anahtar:
  /// Örn: "K7M4-9P2X-W3R8"
  static String generateRecoveryKey() {
    final Random random = Random.secure();
    final StringBuffer buffer = StringBuffer();
    for (int group = 0; group < 3; group++) {
      if (group > 0) buffer.write('-');
      for (int i = 0; i < 4; i++) {
        buffer.write(
          _recoveryAlphabet[random.nextInt(_recoveryAlphabet.length)],
        );
      }
    }
    return buffer.toString();
  }

  static String normalizeRecoveryKey(String input) {
    return input.replaceAll('-', '').replaceAll(' ', '').trim().toUpperCase();
  }

  static String hashSecret(
    String secret, {
    required String salt,
    int iterations = defaultIterations,
  }) {
    final Uint8List passwordBytes = Uint8List.fromList(utf8.encode(secret));
    final Uint8List saltBytes = Uint8List.fromList(utf8.encode(salt));
    final Uint8List derived = _pbkdf2Sha256(
      passwordBytes,
      saltBytes,
      iterations,
      derivedKeyLength,
    );
    return '$iterations:$salt:${base64UrlEncode(derived)}';
  }

  static bool verifySecret(String candidateSecret, String encodedHash) {
    final List<String> parts = encodedHash.split(':');
    if (parts.length != 3) return false;
    final int? iterations = int.tryParse(parts[0]);
    if (iterations == null || iterations <= 0) return false;

    final String salt = parts[1];
    final String expectedB64 = parts[2];
    final String candidateEncoded = hashSecret(
      candidateSecret,
      salt: salt,
      iterations: iterations,
    );
    final String candidateB64 = candidateEncoded.split(':').last;
    return constantTimeEquals(candidateB64, expectedB64);
  }

  static bool constantTimeEquals(String a, String b) {
    final List<int> aBytes = utf8.encode(a);
    final List<int> bBytes = utf8.encode(b);
    if (aBytes.length != bBytes.length) {
      return false;
    }
    int diff = 0;
    for (int i = 0; i < aBytes.length; i++) {
      diff |= aBytes[i] ^ bBytes[i];
    }
    return diff == 0;
  }

  static Uint8List _pbkdf2Sha256(
    Uint8List password,
    Uint8List salt,
    int iterations,
    int dkLen,
  ) {
    final Hmac hmac = Hmac(sha256, password);
    const int hashLen = 32;
    final int blockCount = (dkLen / hashLen).ceil();
    final BytesBuilder output = BytesBuilder();

    for (int block = 1; block <= blockCount; block++) {
      final Uint8List blockIndex = Uint8List(4)
        ..[0] = (block >> 24) & 0xff
        ..[1] = (block >> 16) & 0xff
        ..[2] = (block >> 8) & 0xff
        ..[3] = block & 0xff;

      final Uint8List initialMessage = Uint8List(salt.length + 4)
        ..setRange(0, salt.length, salt)
        ..setRange(salt.length, salt.length + 4, blockIndex);

      List<int> u = hmac.convert(initialMessage).bytes;
      final Uint8List t = Uint8List.fromList(u);

      for (int i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (int j = 0; j < hashLen; j++) {
          t[j] ^= u[j];
        }
      }
      output.add(t);
    }

    return Uint8List.fromList(output.takeBytes().sublist(0, dkLen));
  }
}
