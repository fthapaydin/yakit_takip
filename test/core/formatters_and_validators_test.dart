import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/core/formatters/tr_formatters.dart';
import 'package:yakit_takip/core/formatters/tr_input_formatters.dart';
import 'package:yakit_takip/core/security/password_hasher.dart';
import 'package:yakit_takip/core/validators/app_validators.dart';

void main() {
  group('Türkiye (tr_TR) Rakam ve Para Formatlayıcıları', () {
    test(
      'Milyonluk sayılarda 6 sıfırı ve binlik noktaları eksiksiz gösterir',
      () {
        expect(TrFormatters.integer(1000000), '1.000.000');
        expect(TrFormatters.km(1000000), '1.000.000 km');
        expect(TrFormatters.km(745, showPlusSign: true), '+745 km');
        expect(TrFormatters.currency(1000000), '1.000.000,00 ₺');
        expect(TrFormatters.currency(2045.8), '2.045,80 ₺');
        expect(TrFormatters.liters(48.5), '48,50 L');
        expect(TrFormatters.consumption(6.453), '6,45 L/100 km');
      },
    );

    test('TR formatındaki metinleri doğru sayısal değerlere parse eder', () {
      expect(TrFormatters.parseInteger('1.000.000 km'), 1000000);
      expect(TrFormatters.parseInteger('142.850'), 142850);
      expect(TrFormatters.parseDecimal('1.000.000,75 ₺'), 1000000.75);
      expect(TrFormatters.parseDecimal('48,50 L'), 48.50);
      expect(TrFormatters.parseDecimal('1.000'), 1000.0);
    });

    test('Canlı giriş formatlayıcıları yazarken nokta ve virgül uygular', () {
      final TrIntegerInputFormatter intFormatter = TrIntegerInputFormatter();
      final TextEditingValue kmResult = intFormatter.formatEditUpdate(
        const TextEditingValue(),
        const TextEditingValue(
          text: '1000000',
          selection: TextSelection.collapsed(offset: 7),
        ),
      );
      expect(kmResult.text, '1.000.000');

      final TrDecimalInputFormatter decFormatter = TrDecimalInputFormatter();
      final TextEditingValue priceResult = decFormatter.formatEditUpdate(
        const TextEditingValue(
          text: '1.250',
          selection: TextSelection.collapsed(offset: 5),
        ),
        const TextEditingValue(
          text: '1.250.',
          selection: TextSelection.collapsed(offset: 6),
        ),
      );
      expect(priceResult.text, '1.250,');
    });
  });

  group('Şifre, Miktar ve Kadran Doğrulayıcıları', () {
    test('Zayıf şifreleri reddeder, güçlü şifreleri kabul eder', () {
      expect(AppValidators.validatePassword('12345678'), isNotNull);
      expect(AppValidators.validatePassword('sadeceharf!'), isNotNull);
      expect(
        AppValidators.validatePassword('Fatih2026!', email: 'fatih@ornek.com'),
        isNotNull,
      );
      expect(
        AppValidators.validatePassword(
          'Guclu#Sifre94',
          email: 'fatih@ornek.com',
        ),
        isNull,
      );
    });

    test('Kronolojik kadran kilometresi düşüşünü engeller', () {
      final String? err = AppValidators.validateOdometerInput(
        '142.100',
        previousKm: 142300,
      );
      expect(err, isNotNull);
      expect(err, contains('142.300 km'));

      final String? ok = AppValidators.validateOdometerInput(
        '142.950',
        previousKm: 142300,
      );
      expect(ok, isNull);
    });

    test('PBKDF2-HMAC-SHA256 şifreleme ve doğrulama tutarlı çalışır', () {
      final String salt = PasswordHasher.generateSalt();
      final String hash = PasswordHasher.hashSecret(
        'Guclu#Sifre94',
        salt: salt,
        iterations: 2000,
      );
      expect(PasswordHasher.verifySecret('Guclu#Sifre94', hash), isTrue);
      expect(PasswordHasher.verifySecret('Yanlis#Sifre94', hash), isFalse);
    });
  });
}
