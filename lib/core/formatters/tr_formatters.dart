import '../l10n/l10n.dart';

/// Rakam, para ve tarih biçimlendiriciler; milyonları asla kısaltmaz.
/// Türkçede 1.000.000,00 ₺, İngilizcede ₺1,000,000.00 yazar.
class TrFormatters {
  const TrFormatters._();

  static String get decimalSeparator => L10n.isEnglish ? '.' : ',';
  static String get groupSeparator => L10n.isEnglish ? ',' : '.';

  static const List<String> _englishMonthNames = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static String _monthName(int month) =>
      (L10n.isEnglish ? _englishMonthNames : _monthNames)[month - 1];

  static String _shortMonthName(int month) => L10n.isEnglish
      ? _englishMonthNames[month - 1].substring(0, 3)
      : _shortMonthNames[month - 1];

  static const List<String> _monthNames = <String>[
    'Ocak',
    'Şubat',
    'Mart',
    'Nisan',
    'Mayıs',
    'Haziran',
    'Temmuz',
    'Ağustos',
    'Eylül',
    'Ekim',
    'Kasım',
    'Aralık',
  ];

  static const List<String> _shortMonthNames = <String>[
    'Oca',
    'Şub',
    'Mar',
    'Nis',
    'May',
    'Haz',
    'Tem',
    'Ağu',
    'Eyl',
    'Eki',
    'Kas',
    'Ara',
  ];

  /// Tam sayıyı binlik noktalarla biçimlendirir: 1000000 -> "1.000.000"
  static String integer(int value, {bool showPlusSign = false}) {
    final bool isNegative = value < 0;
    final String digits = value.abs().toString();
    final String grouped = _groupThousands(digits);
    if (isNegative) {
      return '-$grouped';
    }
    if (showPlusSign && value > 0) {
      return '+$grouped';
    }
    return grouped;
  }

  /// Ondalıklı sayıyı binlik nokta ve ondalık virgül ile biçimlendirir:
  /// 1000000.5 -> "1.000.000,50"
  static String decimal(
    double value, {
    int fractionDigits = 2,
    bool showPlusSign = false,
    bool trimTrailingZeros = false,
  }) {
    final bool isNegative = value < 0;
    final double absVal = value.abs();
    final String fixed = absVal.toStringAsFixed(fractionDigits);
    final List<String> parts = fixed.split('.');
    final String intGrouped = _groupThousands(parts[0]);

    String frac = parts.length > 1 ? parts[1] : '';
    if (trimTrailingZeros && frac.isNotEmpty) {
      frac = frac.replaceFirst(RegExp(r'0+$'), '');
    }

    final String formatted = frac.isEmpty
        ? intGrouped
        : '$intGrouped$decimalSeparator$frac';
    if (isNegative) {
      return '-$formatted';
    }
    if (showPlusSign && value > 0.00001) {
      return '+$formatted';
    }
    return formatted;
  }

  /// Kilometre gösterimi: 142850 -> "142.850 km"
  static String km(int value, {bool showPlusSign = false}) {
    return '${integer(value, showPlusSign: showPlusSign)} km';
  }

  /// Yakıt miktarı gösterimi: 48.5 -> "48,50 L"
  /// Elektrikli araçta [unit] "kWh" verilir.
  static String liters(
    double value, {
    bool showPlusSign = false,
    String unit = 'L',
  }) {
    return '${decimal(value, fractionDigits: 2, showPlusSign: showPlusSign)} $unit';
  }

  /// Türk Lirası gösterimi: 1000000 -> "1.000.000,00 ₺"
  static String currency(double value, {bool showPlusSign = false}) {
    return _lira(value, showPlusSign: showPlusSign);
  }

  /// Litre birim fiyatı gösterimi: 46.85 -> "46,85 ₺/L"
  static String unitPrice(double value, {String unit = 'L'}) {
    return '${_lira(value)}/$unit';
  }

  /// Kısa tüketim: "6,45 L/100". Birim satır sonunda bölünmez
  /// (bölünmez boşluk + "/" sonrası word joiner).
  static String per100(double value, {String unit = 'L'}) {
    return '${decimal(value)}\u00A0$unit/\u2060100';
  }

  /// Arama için Türkçe duyarsız anahtar: "İ", "I" ve "ı" aynı sayılır.
  /// (Dart'ta "İ".toLowerCase() iki karakter üretir ve eşleşmez.)
  static String searchKey(String raw) {
    return raw
        .replaceAll('İ', 'i')
        .replaceAll('I', 'i')
        .replaceAll('ı', 'i')
        .toLowerCase()
        .trim();
  }

  /// Plakayı okunur aralıkla yazar: "34ABC123" -> "34 ABC 123".
  /// Türk plaka düzenine uymayan metin olduğu gibi kalır.
  static String plate(String raw) {
    final RegExpMatch? m = RegExp(r'^(\d{2})\s*([A-Z]{1,3})\s*(\d{2,5})$')
        .firstMatch(raw.trim().toUpperCase());
    if (m == null) return raw.trim();
    return '${m.group(1)} ${m.group(2)} ${m.group(3)}';
  }

  /// 100 km tüketim gösterimi: 6.45 -> "6,45 L/100 km"
  static String consumption(double value, {bool showPlusSign = false}) {
    return '${decimal(value, fractionDigits: 2, showPlusSign: showPlusSign)} L/100 km';
  }

  /// KM başına maliyet gösterimi: 3.02 -> "3,02 ₺/km"
  static String costPerKm(double value, {bool showPlusSign = false}) {
    return '${_lira(value, showPlusSign: showPlusSign)}/km';
  }

  static String _lira(double value, {bool showPlusSign = false}) {
    final String text = decimal(value, showPlusSign: showPlusSign);
    if (!L10n.isEnglish) return '$text ₺';
    return text.startsWith(RegExp('[+-]'))
        ? '${text[0]}₺${text.substring(1)}'
        : '₺$text';
  }

  /// Tarih gösterimi: "21 Aralık 2026 • 09:30"
  static String dateTime(DateTime dt, {bool includeTime = true}) {
    final String day = dt.day.toString().padLeft(2, '0');
    final String month = _monthName(dt.month);
    final String year = dt.year.toString();
    if (!includeTime) {
      return '$day $month $year';
    }
    final String hour = dt.hour.toString().padLeft(2, '0');
    final String minute = dt.minute.toString().padLeft(2, '0');
    return '$day $month $year • $hour:$minute';
  }

  /// Kısa tarih: "21 Ara 2026"
  static String shortDate(DateTime dt) {
    final String day = dt.day.toString().padLeft(2, '0');
    final String month = _shortMonthName(dt.month);
    return '$day $month ${dt.year}';
  }

  /// Ay başlığı: "Aralık 2026"
  static String monthYear(DateTime dt) => '${_monthName(dt.month)} ${dt.year}';

  /// Grafik ekseni: "08 Ara".
  static String dayMonth(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')} ${shortMonth(dt)}';

  /// Üç harfli ay: "Ara"
  static String shortMonth(DateTime dt) => _shortMonthName(dt.month);

  /// Türkiye formatındaki tam sayı metnini ("1.245.680") int değerine çevirir.
  static int? parseInteger(String? raw) {
    if (raw == null) return null;
    final String cleaned = raw
        .replaceAll('km', '')
        .replaceAll('KM', '')
        .replaceAll(groupSeparator, '')
        .replaceAll(' ', '')
        .trim();
    if (cleaned.isEmpty) return null;
    return int.tryParse(cleaned);
  }

  /// Türkiye formatındaki ondalıklı metni ("1.000.000,75" veya "48,50") double'a çevirir.
  static double? parseDecimal(String? raw) {
    if (raw == null) return null;
    String cleaned = raw
        .replaceAll('₺', '')
        .replaceAll('TL', '')
        .replaceAll('L', '')
        .replaceAll(' ', '')
        .trim();
    if (cleaned.isEmpty) return null;

    if (L10n.isEnglish) {
      return double.tryParse(cleaned.replaceAll(',', ''));
    }

    if (cleaned.contains(',')) {
      // Türkiye standardı: noktalar binlik ayraç, virgül ondalık ayraçtır.
      cleaned = cleaned.replaceAll('.', '').replaceAll(',', '.');
    } else if (cleaned.contains('.')) {
      // Sadece nokta varsa: "1.000.000" binlik mi yoksa "46.85" ondalık mı?
      final List<String> dotParts = cleaned.split('.');
      if (dotParts.length > 2) {
        cleaned = cleaned.replaceAll('.', '');
      } else if (dotParts.length == 2) {
        // Virgülsüz tek nokta girildiyse ve sağda 1-2 basamak varsa ondalık kabul et ("46.85"),
        // sağda tam 3 basamak varsa binlik nokta kabul et ("1.000" -> 1000).
        if (dotParts[1].length == 3 && dotParts[0].isNotEmpty) {
          cleaned = cleaned.replaceAll('.', '');
        }
      }
    }
    return double.tryParse(cleaned);
  }

  static String _groupThousands(String digitsOnly) {
    String normalized = digitsOnly.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (normalized.isEmpty) normalized = '0';
    final StringBuffer buffer = StringBuffer();
    final int len = normalized.length;
    for (int i = 0; i < len; i++) {
      buffer.write(normalized[i]);
      final int remaining = len - 1 - i;
      if (remaining > 0 && remaining % 3 == 0) {
        buffer.write(groupSeparator);
      }
    }
    return buffer.toString();
  }
}
