import '../l10n/l10n.dart';
import '../config/app_config.dart';
import '../formatters/tr_formatters.dart';
import 'input_limits.dart';

/// Aynı kilometrede başka bir dolum varsa onun yakıtı bu dolumla aynı mı?
enum SameStop { none, otherFuel, sameFuel }

class PasswordCheckResult {
  const PasswordCheckResult({
    required this.hasMinLength,
    required this.hasMaxLength,
    required this.hasUppercase,
    required this.hasLowercase,
    required this.hasDigit,
    required this.hasSpecialChar,
    required this.isNotWeakPattern,
  });

  final bool hasMinLength;
  final bool hasMaxLength;
  final bool hasUppercase;
  final bool hasLowercase;
  final bool hasDigit;
  final bool hasSpecialChar;
  final bool isNotWeakPattern;

  bool get isValid =>
      hasMinLength &&
      hasMaxLength &&
      hasUppercase &&
      hasLowercase &&
      hasDigit &&
      hasSpecialChar &&
      isNotWeakPattern;

  String? get firstErrorMessage {
    if (!hasMinLength) return tr('Şifre en az 8 karakter olmalıdır.');
    if (!hasMaxLength) return tr('Şifre en fazla 64 karakter olabilir.');
    if (!hasUppercase) return tr('Şifre en az 1 büyük harf içermelidir.');
    if (!hasLowercase) return tr('Şifre en az 1 küçük harf içermelidir.');
    if (!hasDigit) return tr('Şifre en az 1 rakam içermelidir.');
    if (!hasSpecialChar) {
      return tr('Şifre en az 1 özel karakter (!@#\$%^&* vb.) içermelidir.');
    }
    if (!isNotWeakPattern) {
      return tr('Şifre çok yaygın bir kalıp veya e-posta adresinizi içeremez.');
    }
    return null;
  }
}

class FuelEntryValidationSummary {
  const FuelEntryValidationSummary({
    this.hardErrors = const <String>[],
    this.softWarnings = const <String>[],
  });

  final List<String> hardErrors;
  final List<String> softWarnings;

  bool get isValid => hardErrors.isEmpty;
  bool get requiresConfirmation =>
      hardErrors.isEmpty && softWarnings.isNotEmpty;
}

class AppValidators {
  const AppValidators._();

  static final RegExp _emailRegex = RegExp(
    r'^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$',
  );
  static final RegExp _upperRegex = RegExp(r'[A-ZÇĞİÖŞÜ]');
  static final RegExp _lowerRegex = RegExp(r'[a-zçğıöşü]');
  static final RegExp _digitRegex = RegExp(r'[0-9]');
  static final RegExp _specialRegex = RegExp(
    r'[!@#\$%\^&\*\(\),\.\?":\{\}\|<>_\-\+=\[\]\\/~`+;]',
  );

  static const List<String> _bannedSubstrings = <String>[
    '123456',
    '654321',
    'qwerty',
    'asdfgh',
    'password',
    'parola',
    '111111',
    '000000',
  ];

  static String? validateFullName(String? value) {
    final String trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return tr('Ad Soyad alanı boş bırakılamaz.');
    }
    if (trimmed.length < 3) {
      return tr('Ad Soyad en az 3 karakter olmalıdır.');
    }
    if (trimmed.length > 80) {
      return tr('Ad Soyad 80 karakteri aşamaz.');
    }
    return null;
  }

  static String? validateEmail(String? value) {
    final String trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return tr('E-posta adresi zorunludur.');
    }
    if (trimmed.length > InputLimits.email || !_emailRegex.hasMatch(trimmed)) {
      return tr('Geçerli bir e-posta adresi giriniz (örn. ad@ornek.com).');
    }
    return null;
  }

  static PasswordCheckResult evaluatePassword(
    String password, {
    String? email,
  }) {
    final String lower = password.toLowerCase();
    bool notWeak = !_bannedSubstrings.any(lower.contains);

    if (notWeak && email != null && email.contains('@')) {
      final String localPart = email.split('@').first.trim().toLowerCase();
      if (localPart.length >= 3 && lower.contains(localPart)) {
        notWeak = false;
      }
    }

    return PasswordCheckResult(
      hasMinLength: password.length >= 8,
      hasMaxLength: password.length <= 64,
      hasUppercase: _upperRegex.hasMatch(password),
      hasLowercase: _lowerRegex.hasMatch(password),
      hasDigit: _digitRegex.hasMatch(password),
      hasSpecialChar: _specialRegex.hasMatch(password),
      isNotWeakPattern: notWeak,
    );
  }

  static String? validatePassword(String? value, {String? email}) {
    final String raw = value ?? '';
    if (raw.isEmpty) {
      return tr('Şifre alanı boş bırakılamaz.');
    }
    return evaluatePassword(raw, email: email).firstErrorMessage;
  }

  static String? validatePasswordConfirmation(
    String? confirmation,
    String originalPassword,
  ) {
    if ((confirmation ?? '').isEmpty) {
      return tr('Şifre tekrarını giriniz.');
    }
    if (confirmation != originalPassword) {
      return tr('Girilen şifreler birbiriyle eşleşmiyor.');
    }
    return null;
  }

  static String? validateOdometerInput(
    String? raw, {
    int? previousKm,
    int? nextKm,
    SameStop sameStop = SameStop.none,
  }) {
    final int? km = TrFormatters.parseInteger(raw);
    if (km == null) {
      return tr('Geçerli bir kadran kilometresi giriniz.');
    }
    if (km < 0 || km > 9999999) {
      return tr('Kilometre 0 ile 9.999.999 km arasında olmalıdır.');
    }
    if (km == previousKm || km == nextKm) {
      if (sameStop == SameStop.otherFuel) return null;
      if (sameStop == SameStop.sameFuel) return _fuelTaken;
    }
    if (previousKm != null && km <= previousKm) {
      return tr(
        'Girilen kilometre ({0}), bir önceki kayıttan ({1}) düşük veya eşit olamaz.',
        <Object?>[TrFormatters.km(km), TrFormatters.km(previousKm)],
      );
    }
    if (nextKm != null && km >= nextKm) {
      return tr(
        'Girilen kilometre ({0}), sonraki tarihli kayıttan ({1}) büyük veya eşit olamaz.',
        <Object?>[TrFormatters.km(km), TrFormatters.km(nextKm)],
      );
    }
    return null;
  }

  static String get _fuelTaken =>
      tr('Bu kilometrede bu yakıtla dolum zaten var.');

  static String? validateLitersInput(String? raw) {
    final double? liters = TrFormatters.parseDecimal(raw);
    if (liters == null) {
      return tr('Alınan yakıt miktarını (litre) giriniz.');
    }
    if (liters < 0.5 || liters > 1500.0) {
      return tr('Miktar 0,50 ile 1.500,00 arasında olmalıdır.');
    }
    return null;
  }

  static String? validateUnitPriceInput(String? raw) {
    final double? price = TrFormatters.parseDecimal(raw);
    if (price == null) {
      return tr('Litre birim fiyatını giriniz.');
    }
    if (price < 1.0 || price > 500.0) {
      return tr('Birim fiyat 1,00 ₺ ile 500,00 ₺ arasında olmalıdır.');
    }
    return null;
  }

  static String? validateTotalCostInput(String? raw) {
    final double? total = TrFormatters.parseDecimal(raw);
    if (total == null) {
      return tr('Toplam ödenen tutarı giriniz.');
    }
    if (total < 1.0 || total > 10000000.0) {
      return tr('Toplam tutar 1,00 ₺ ile 10.000.000,00 ₺ arasında olmalıdır.');
    }
    return null;
  }

  /// Tüm kayıt alanlarını hem kesin hatalar (hardErrors) hem de anomali uyarıları
  /// (softWarnings) açısından bütünleşik denetler.
  static FuelEntryValidationSummary validateFuelEntry({
    required int? odometerKm,
    required double? liters,
    required double? pricePerLiter,
    required double? totalCost,
    int? previousKm,
    int? nextKm,
    SameStop sameStop = SameStop.none,
    int? initialKm,
    double? vehicleTankCapacityLiters,
  }) {
    final List<String> errors = <String>[];
    final List<String> warnings = <String>[];

    if (odometerKm == null) {
      errors.add(tr('Kadran kilometresi zorunludur.'));
    } else {
      if (odometerKm < 0 || odometerKm > 9999999) {
        errors.add(tr('Kilometre 0 ile 9.999.999 km arasında olmalıdır.'));
      }
      final bool atNeighbor = odometerKm == previousKm || odometerKm == nextKm;
      final bool otherFuel = atNeighbor && sameStop == SameStop.otherFuel;
      if (atNeighbor && sameStop == SameStop.sameFuel) {
        errors.add(_fuelTaken);
      }
      if (previousKm != null && odometerKm <= previousKm && !otherFuel) {
        errors.add(
          tr(
            'Girilen kilometre ({0}), önceki kayıttan ({1}) büyük olmalıdır.',
            <Object?>[TrFormatters.km(odometerKm), TrFormatters.km(previousKm)],
          ),
        );
      }
      if (nextKm != null && odometerKm >= nextKm && !otherFuel) {
        errors.add(
          tr(
            'Girilen kilometre ({0}), sonraki kayıttan ({1}) küçük olmalıdır.',
            <Object?>[TrFormatters.km(odometerKm), TrFormatters.km(nextKm)],
          ),
        );
      }
      // Eski kayıtlar da girilebildiği için engellenmez, yalnızca sorulur
      if (previousKm == null && initialKm != null && odometerKm < initialKm) {
        warnings.add(
          tr('Sayaç, aracın başlangıç kilometresinden ({0}) düşük.', <Object?>[
            TrFormatters.km(initialKm),
          ]),
        );
      }
      if (previousKm != null && odometerKm > previousKm) {
        final int deltaKm = odometerKm - previousKm;
        if (deltaKm > AppConfig.highDistanceWarningThresholdKm) {
          warnings.add(
            tr(
              'Son yakıt alımından bu yana {0} gibi yüksek bir fark görünüyor.',
              <Object?>[TrFormatters.km(deltaKm)],
            ),
          );
        }
      }
    }

    if (liters == null || liters < 0.5 || liters > 1500.0) {
      errors.add(tr('Miktar 0,50 ile 1.500,00 arasında olmalıdır.'));
    } else if (vehicleTankCapacityLiters != null &&
        vehicleTankCapacityLiters > 0 &&
        liters > vehicleTankCapacityLiters * 1.15) {
      warnings.add(
        tr(
          'Girilen miktar ({0}), aracın tanımlı depo kapasitesini ({1}) aşıyor.',
          <Object?>[
            TrFormatters.liters(liters),
            TrFormatters.liters(vehicleTankCapacityLiters),
          ],
        ),
      );
    }

    if (pricePerLiter == null || pricePerLiter < 1.0 || pricePerLiter > 500.0) {
      errors.add(tr('Birim fiyat 1,00 ₺ ile 500,00 ₺ arasında olmalıdır.'));
    }

    if (totalCost == null || totalCost < 1.0 || totalCost > 10000000.0) {
      errors.add(
        tr('Toplam tutar 1,00 ₺ ile 10.000.000,00 ₺ arasında olmalıdır.'),
      );
    }

    if (liters != null && pricePerLiter != null && totalCost != null) {
      final double expectedTotal = liters * pricePerLiter;
      final double diff = (expectedTotal - totalCost).abs();
      final double tolerance = (totalCost * 0.015) > 2.0
          ? (totalCost * 0.015)
          : 2.0;
      if (diff > tolerance) {
        warnings.add(
          tr(
            'Litre × Birim Fiyat çarpımı ({0}) ile girilen toplam tutar ({1}) arasında fark var.',
            <Object?>[
              TrFormatters.currency(expectedTotal),
              TrFormatters.currency(totalCost),
            ],
          ),
        );
      }
    }

    return FuelEntryValidationSummary(
      hardErrors: errors,
      softWarnings: warnings,
    );
  }
}
