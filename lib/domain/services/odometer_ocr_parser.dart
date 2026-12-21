class OdometerCandidate {
  const OdometerCandidate({
    required this.kilometer,
    required this.rawSnippet,
    required this.confidenceScore,
  });

  final int kilometer;
  final String rawSnippet;
  final int confidenceScore;
}

class ReceiptFuelSuggestion {
  const ReceiptFuelSuggestion({
    this.liters,
    this.unitPrice,
    this.totalCost,
  });

  final double? liters;
  final double? unitPrice;
  final double? totalCost;

  bool get hasAny =>
      liters != null || unitPrice != null || totalCost != null;
}

/// Kadran veya yakıt fişi/pompa ekranı fotoğrafından OCR ile okunan ham metinleri
/// analiz ederek hem kadran kilometre adaylarını hem de fiş üzerindeki
/// Litre, Birim Fiyat ve Toplam Tutar (TL) değerlerini yakalar.
class OdometerOcrParser {
  const OdometerOcrParser._();

  static final RegExp _timePattern = RegExp(r'\b\d{1,2}:\d{2}\b');
  static final RegExp _tempPattern = RegExp(
    r'[-+]?\d{1,2}(?:[.,]\d)?\s*[°º]?\s*[cCfF]\b',
  );
  static final RegExp _kmKeywordPattern = RegExp(
    r'(odo|total|km|toplam)',
    caseSensitive: false,
  );
  static final RegExp _tripKeywordPattern = RegExp(
    r'(trip|range|menzil|avg|ort|l/100|km/h|mph)',
    caseSensitive: false,
  );

  static List<OdometerCandidate> extractCandidates(
    String recognizedText, {
    int? minimumExpectedKm,
  }) {
    if (recognizedText.trim().isEmpty) {
      return const <OdometerCandidate>[];
    }

    final List<String> lines = recognizedText
        .split(RegExp(r'[\r\n]+'))
        .map((String l) => l.trim())
        .where((String l) => l.isNotEmpty)
        .toList(growable: false);

    final Map<int, OdometerCandidate> bestByKm = <int, OdometerCandidate>{};

    for (final String originalLine in lines) {
      String cleanedLine = originalLine
          .replaceAll(_timePattern, ' ')
          .replaceAll(_tempPattern, ' ');

      final bool hasKmHint = _kmKeywordPattern.hasMatch(originalLine);
      final bool hasTripOrSpeedHint = _tripKeywordPattern.hasMatch(originalLine);

      cleanedLine = cleanedLine.replaceAllMapped(
        RegExp(r'(?<=\d)[oO]|[oO](?=\d)'),
        (_) => '0',
      );

      final Iterable<RegExpMatch> matches = RegExp(
        r'\d[\d\s.,]{1,10}\d|\d{3,7}',
      ).allMatches(cleanedLine);

      for (final RegExpMatch match in matches) {
        final String token = match.group(0)!.trim();

        final bool looksLikeDecimalTrip =
            RegExp(r'^\d{1,4}[.,]\d{1,2}$').hasMatch(token);
        if (looksLikeDecimalTrip) {
          continue;
        }

        final String digitsOnly = token.replaceAll(RegExp(r'[^0-9]'), '');
        if (digitsOnly.length < 2 || digitsOnly.length > 7) {
          continue;
        }

        final int? value = int.tryParse(digitsOnly);
        if (value == null || value <= 0 || value > 9999999) {
          continue;
        }

        int score = 0;
        if (digitsOnly.length >= 5 && digitsOnly.length <= 6) {
          score += 45;
        } else if (digitsOnly.length == 4 || digitsOnly.length == 7) {
          score += 30;
        } else {
          score += 10;
        }

        if (hasKmHint) score += 35;
        if (hasTripOrSpeedHint) score -= 30;

        if (minimumExpectedKm != null && minimumExpectedKm > 0) {
          if (value > minimumExpectedKm) {
            final int delta = value - minimumExpectedKm;
            if (delta <= 3000) {
              score += 60;
            } else if (delta <= 25000) {
              score += 35;
            } else {
              score += 5;
            }
          } else if (value == minimumExpectedKm) {
            score -= 10;
          } else {
            score -= 55;
          }
        }

        final OdometerCandidate candidate = OdometerCandidate(
          kilometer: value,
          rawSnippet: originalLine,
          confidenceScore: score,
        );

        final OdometerCandidate? existing = bestByKm[value];
        if (existing == null ||
            candidate.confidenceScore > existing.confidenceScore) {
          bestByKm[value] = candidate;
        }
      }
    }

    final List<OdometerCandidate> sorted = bestByKm.values.toList()
      ..sort(
        (OdometerCandidate a, OdometerCandidate b) =>
            b.confidenceScore.compareTo(a.confidenceScore),
      );

    return sorted.take(4).toList(growable: false);
  }

  /// Yakıt fişi veya akaryakıt pompa ekranı fotoğrafından Litre, Birim Fiyat ve
  /// Toplam TL tutarlarını yakalar (Örn: "42,50 LT", "46,90 TL/LT", "TOPLAM *1.993,25").
  static ReceiptFuelSuggestion extractReceiptSuggestion(String recognizedText) {
    if (recognizedText.trim().isEmpty) {
      return const ReceiptFuelSuggestion();
    }

    double? liters;
    double? unitPrice;
    double? totalCost;

    final List<String> lines = recognizedText
        .split(RegExp(r'[\r\n]+'))
        .map((String l) => l.trim())
        .where((String l) => l.isNotEmpty)
        .toList(growable: false);

    for (final String line in lines) {
      final String upper = line.toUpperCase();

      // Litre yakalama: "42,50 LT" veya "MIKTAR: 38.40 L"
      final RegExpMatch? literMatch = RegExp(
        r'(\d{1,4}[.,]\d{1,2})\s*(?:LT|LİTRE|LITRE|L)\b',
        caseSensitive: false,
      ).firstMatch(line);
      if (literMatch != null && liters == null) {
        liters = _parseLooseDecimal(literMatch.group(1)!);
      }

      // Birim fiyat yakalama: "BIRIM FIYAT 46,85" veya "46,85 TL/L"
      if (unitPrice == null &&
          (upper.contains('FIYAT') ||
              upper.contains('FİYAT') ||
              upper.contains('TL/L') ||
              upper.contains('₺/L'))) {
        final RegExpMatch? m =
            RegExp(r'(\d{1,3}[.,]\d{2})').firstMatch(line);
        if (m != null) {
          final double? val = _parseLooseDecimal(m.group(1)!);
          if (val != null && val >= 5 && val <= 400) {
            unitPrice = val;
          }
        }
      }

      // Toplam tutar yakalama: "TOPLAM *2.145,50" veya "TUTAR 1950,00 TL"
      if (totalCost == null &&
          (upper.contains('TOPLAM') || upper.contains('TUTAR'))) {
        final RegExpMatch? m = RegExp(
          r'\*?(\d{1,3}(?:[.\s]\d{3})*[.,]\d{2}|\d{2,6}[.,]\d{2})',
        ).firstMatch(line);
        if (m != null) {
          final double? val = _parseLooseDecimal(m.group(1)!);
          if (val != null && val >= 20) {
            totalCost = val;
          }
        }
      }
    }

    return ReceiptFuelSuggestion(
      liters: liters,
      unitPrice: unitPrice,
      totalCost: totalCost,
    );
  }

  static double? _parseLooseDecimal(String raw) {
    String s = raw.replaceAll(' ', '').trim();
    if (s.contains(',') && s.contains('.')) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else if (s.contains(',')) {
      s = s.replaceAll(',', '.');
    }
    return double.tryParse(s);
  }
}
