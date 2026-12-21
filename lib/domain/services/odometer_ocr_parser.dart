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

/// Kadran fotoğrafından OCR ile okunan ham metin satırlarını analiz ederek
/// saat (09:42), sıcaklık (21.5°C) ve trip (348.2) değerlerini eler,
/// aracın önceki kilometresine en uygun gerçek kadran adaylarını sıralar.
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
      // Saat ve sıcaklık ifadelerini satırdan temizle
      String cleanedLine = originalLine
          .replaceAll(_timePattern, ' ')
          .replaceAll(_tempPattern, ' ');

      final bool hasKmHint = _kmKeywordPattern.hasMatch(originalLine);
      final bool hasTripOrSpeedHint = _tripKeywordPattern.hasMatch(originalLine);

      // Dijital 7-segment ekranlarda sık karışan O->0 düzeltmesini yalnızca
      // rakam komşuluğunda uygula (örn. "142O50" -> "142050")
      cleanedLine = cleanedLine.replaceAllMapped(
        RegExp(r'(?<=\d)[oO]|[oO](?=\d)'),
        (_) => '0',
      );

      // Sayı gruplarını yakala: "142.850", "142 850", "142850", "342.4"
      final Iterable<RegExpMatch> matches = RegExp(
        r'\d[\d\s.,]{1,10}\d|\d{3,7}',
      ).allMatches(cleanedLine);

      for (final RegExpMatch match in matches) {
        final String token = match.group(0)!.trim();

        // Ondalık trip sayacı kontrolü: tek nokta/virgül sonrası 1 basamak varsa (örn. "412.6")
        final bool looksLikeDecimalTrip =
            RegExp(r'^\d{1,4}[.,]\d$').hasMatch(token);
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

        // Yıl gibi görünen tekil sayılar (örn. 2026) veya hız limitleri için puanlama
        int score = 0;

        // Basamak sayısı: gerçek araç kadranları çoğunlukla 4-7 basamaklıdır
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
              score += 60; // Önceki kaydın hemen üzerindeki makul yeni kadran!
            } else if (delta <= 25000) {
              score += 35;
            } else {
              score += 5;
            }
          } else if (value == minimumExpectedKm) {
            score -= 10;
          } else {
            // Önceki kilometreden küçük değer (muhtemelen Trip A/B veya menzil)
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
}
