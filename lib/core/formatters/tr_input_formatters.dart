import 'package:flutter/services.dart';

import 'tr_formatters.dart';

/// Kadran kilometresi gibi tam sayı alanlarda yazarken canlı binlik nokta
/// (örn. 1000000 -> 1.000.000) ekleyen TextInputFormatter.
class TrIntegerInputFormatter extends TextInputFormatter {
  TrIntegerInputFormatter({this.maxDigits = 7});

  final int maxDigits;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      return const TextEditingValue();
    }

    // İmlecin solunda kaç rakam olduğunu koruyarak akıcı düzenleme sağla.
    final int selectionEnd = newValue.selection.end.clamp(
      0,
      newValue.text.length,
    );
    int digitsBeforeCursor = 0;
    for (int i = 0; i < selectionEnd; i++) {
      final int code = newValue.text.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        digitsBeforeCursor++;
      }
    }

    String digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      return const TextEditingValue();
    }

    digits = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (digits.length > maxDigits) {
      digits = digits.substring(0, maxDigits);
      if (digitsBeforeCursor > maxDigits) {
        digitsBeforeCursor = maxDigits;
      }
    }

    final int parsed = int.parse(digits);
    final String formatted = TrFormatters.integer(parsed);

    final int newCursorOffset = _cursorOffsetForDigitCount(
      formatted,
      digitsBeforeCursor,
    );

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newCursorOffset),
    );
  }

  int _cursorOffsetForDigitCount(String formatted, int targetDigits) {
    if (targetDigits <= 0) return 0;
    int seenDigits = 0;
    for (int i = 0; i < formatted.length; i++) {
      final int code = formatted.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        seenDigits++;
        if (seenDigits == targetDigits) {
          return i + 1;
        }
      }
    }
    return formatted.length;
  }
}

/// Litre, birim fiyat ve TL tutar alanlarında yazarken tam kısmı binlik noktalarla,
/// ondalık kısmı ise virgülle (örn. 1.000.000,50) biçimlendiren TextInputFormatter.
class TrDecimalInputFormatter extends TextInputFormatter {
  TrDecimalInputFormatter({
    this.maxIntegerDigits = 8,
    this.maxFractionDigits = 2,
  });

  final int maxIntegerDigits;
  final int maxFractionDigits;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final String raw = newValue.text;
    if (raw.isEmpty) {
      return const TextEditingValue();
    }

    final String decimalMark = TrFormatters.decimalSeparator;
    final String groupMark = TrFormatters.groupSeparator;

    // Bazı klavyelerde yalnızca diğer ayraç vardır: metinde henüz ondalık
    // ayraç yokken binlik ayraç tuşuna basılırsa ondalık say.
    String normalized = raw;
    if (!oldValue.text.contains(decimalMark) &&
        !raw.contains(decimalMark) &&
        raw.length == oldValue.text.length + 1) {
      final int cursorIndex = (newValue.selection.end - 1).clamp(
        0,
        raw.length - 1,
      );
      if (raw[cursorIndex] == groupMark) {
        normalized =
            '${raw.substring(0, cursorIndex)}$decimalMark${raw.substring(cursorIndex + 1)}';
      }
    }

    // Sadece rakamları ve ilk ondalık ayracı tut.
    final StringBuffer cleanBuffer = StringBuffer();
    bool decimalSeen = false;
    int logicalCharsBeforeCursor = 0;
    final int rawSelectionEnd = newValue.selection.end.clamp(
      0,
      normalized.length,
    );

    for (int i = 0; i < normalized.length; i++) {
      final String ch = normalized[i];
      final int code = ch.codeUnitAt(0);
      final bool isDigit = code >= 48 && code <= 57;
      if (isDigit) {
        cleanBuffer.write(ch);
        if (i < rawSelectionEnd) logicalCharsBeforeCursor++;
      } else if (ch == decimalMark && !decimalSeen && maxFractionDigits > 0) {
        decimalSeen = true;
        cleanBuffer.write(decimalMark);
        if (i < rawSelectionEnd) logicalCharsBeforeCursor++;
      }
    }

    final String cleaned = cleanBuffer.toString();
    if (cleaned.isEmpty) {
      return const TextEditingValue();
    }

    final List<String> parts = cleaned.split(decimalMark);
    String intDigits = parts[0];
    if (intDigits.isEmpty) {
      intDigits = '0';
    } else {
      final int oldLen = intDigits.length;
      intDigits = intDigits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
      final int strippedZeros = oldLen - intDigits.length;
      if (strippedZeros > 0 && logicalCharsBeforeCursor > 0) {
        logicalCharsBeforeCursor = (logicalCharsBeforeCursor - strippedZeros)
            .clamp(0, cleaned.length);
      }
    }

    if (intDigits.length > maxIntegerDigits) {
      intDigits = intDigits.substring(0, maxIntegerDigits);
    }

    String fracDigits = parts.length > 1 ? parts[1] : '';
    if (fracDigits.length > maxFractionDigits) {
      fracDigits = fracDigits.substring(0, maxFractionDigits);
    }

    final String groupedInt = TrFormatters.integer(int.parse(intDigits));
    final String formatted = decimalSeen
        ? '$groupedInt$decimalMark$fracDigits'
        : groupedInt;

    final int newCursor = _mapCursor(formatted, logicalCharsBeforeCursor);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newCursor),
    );
  }

  int _mapCursor(String formatted, int targetLogicalChars) {
    if (targetLogicalChars <= 0) return 0;
    int seen = 0;
    for (int i = 0; i < formatted.length; i++) {
      final String ch = formatted[i];
      if (ch != TrFormatters.groupSeparator) {
        seen++;
        if (seen == targetLogicalChars) {
          return i + 1;
        }
      }
    }
    return formatted.length;
  }
}

/// Alanı [length] karakterde keser; uzun yapıştırılan metin de sığar.
List<TextInputFormatter> limitTo(int length) => <TextInputFormatter>[
  LengthLimitingTextInputFormatter(length),
];
