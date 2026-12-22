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

class OcrNormalizedBox {
  const OcrNormalizedBox({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final double left;
  final double top;
  final double right;
  final double bottom;

  double get width => (right - left).clamp(0.0, 1.0);
  double get height => (bottom - top).clamp(0.0, 1.0);
}

class OcrTextBlockInfo {
  const OcrTextBlockInfo({
    required this.text,
    required this.box,
  });

  final String text;
  final OcrNormalizedBox box;
}

class ReceiptMaskPlan {
  const ReceiptMaskPlan({
    required this.focusRegion,
    required this.redactBoxes,
  });

  /// Sadece fiş / fatura veya kadranın bulunduğu net kalacak ana pencere (0..1 normalize koordinat)
  final OcrNormalizedBox focusRegion;

  /// Fiş/fatura içinde kredi kartı, VKN/TCKN, adres, POS onay kodu gibi blurlanacak hassas bloklar
  final List<OcrNormalizedBox> redactBoxes;
}

class ReceiptFuelSuggestion {
  const ReceiptFuelSuggestion({
    this.liters,
    this.unitPrice,
    this.totalCost,
    this.stationBrand,
    this.wasTotalComputedByMultiplication = false,
    this.isInvoice = false,
  });

  final double? liters;
  final double? unitPrice;
  final double? totalCost;
  final String? stationBrand;

  /// Fiş bozuk/silik olduğunda Litre × Birim Fiyat çarpımıyla otomatik tamamlandı mı?
  final bool wasTotalComputedByMultiplication;
  final bool isInvoice;

  bool get hasAny =>
      liters != null || unitPrice != null || totalCost != null;
}

/// Kadran, Termal Akaryakıt Fişi ve E-Arşiv Fatura OCR Motoru:
/// 1) Bozuk/silik fişlerde Litre × Birim Fiyat çarpımıyla toplam tutarı hatasız kurtarır,
/// 2) Fiş/fatura gövdesini odaklayıp dış alanları ve kart/TCKN/VKN satırlarını maskeleme planı çıkarır.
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

  static final RegExp _sensitiveLinePattern = RegExp(
    r'(kred[iİ]\s*kart|banka|onay\s*kod|prov[iİ]zyon|sl[iİ]p|term[iİ]nal|'
    r'i[sş]yer[iİ]\s*no|temassiz|aid\s*:|tckn|vkn|verg[iİ]\s*da[iİ]res[iİ]|'
    r'mers[iİ]s|ettn|m[üu][sş]ter[iİ]|sayin|adres|imza|\*{3,}|\b\d{4}\s*\*{2,})',
    caseSensitive: false,
  );

  static const Map<String, String> _knownBrands = <String, String>{
    'OPET': 'Opet',
    'SHELL': 'Shell',
    'PETROL OFISI': 'Petrol Ofisi',
    'PETROL OFİSİ': 'Petrol Ofisi',
    'TURKIYE PETROLLERI': 'Türkiye Petrolleri',
    'TÜRKİYE PETROLLERİ': 'Türkiye Petrolleri',
    'AYTEMIZ': 'Aytemiz',
    'AYTEMİZ': 'Aytemiz',
    'TOTALENERGIES': 'TotalEnergies',
    'TOTAL ': 'TotalEnergies',
    'LUKOIL': 'Lukoil',
    'KADOIL': 'Kadoil',
    'ALPET': 'Alpet',
    'BP ': 'BP',
  };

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

  /// Termal fiş veya e-Arşiv faturadan Litre, Birim Fiyat, Toplam Tutar ve İstasyon çıkarır.
  /// Fişin toplam satırı yırtık, silik veya bozuksa `Litre × Birim Fiyat` çarpımıyla
  /// kesin tutarı otomatik hesaplar.
  static ReceiptFuelSuggestion extractReceiptSuggestion(String recognizedText) {
    if (recognizedText.trim().isEmpty) {
      return const ReceiptFuelSuggestion();
    }

    final String fullUpper = recognizedText.toUpperCase();
    final bool isInvoice = fullUpper.contains('E-ARŞİV') ||
        fullUpper.contains('E-ARSIV') ||
        fullUpper.contains('E-FATURA') ||
        fullUpper.contains('FATURA NO');

    String? detectedBrand;
    for (final MapEntry<String, String> entry in _knownBrands.entries) {
      if (fullUpper.contains(entry.key)) {
        detectedBrand = entry.value;
        break;
      }
    }

    double? liters;
    double? unitPrice;
    double? rawTotalCost;

    final List<String> lines = recognizedText
        .split(RegExp(r'[\r\n]+'))
        .map((String l) => l.trim())
        .where((String l) => l.isNotEmpty)
        .toList(growable: false);

    for (final String line in lines) {
      // OCR'da rakam komşuluğundaki O/o -> 0 ve l/I -> 1 düzeltmesi (bozuk termal baskı için)
      final String repaired = line
          .replaceAllMapped(RegExp(r'(?<=\d)[oO]|[oO](?=\d)'), (_) => '0')
          .replaceAllMapped(RegExp(r'(?<=\d)[lI]|[lI](?=[.,]\d)'), (_) => '1');
      final String upper = repaired.toUpperCase();

      // 1. Pompa çarpım satırı kalıbı: "42,500 LT X 46,90" veya "46,90 TL X 42,50 LT"
      final RegExpMatch? multMatch = RegExp(
        r'(\d{1,4}[.,]\d{1,4})\s*(LT|LİTRE|LITRE|L|TL|₺)?\s*[xX\*]\s*(\d{1,4}[.,]\d{2,4})\s*(LT|LİTRE|LITRE|L|TL|₺)?',
        caseSensitive: false,
      ).firstMatch(repaired);
      if (multMatch != null) {
        final double? a = _parseLooseDecimal(multMatch.group(1)!);
        final String u1 = (multMatch.group(2) ?? '').toUpperCase();
        final double? b = _parseLooseDecimal(multMatch.group(3)!);
        final String u2 = (multMatch.group(4) ?? '').toUpperCase();
        if (a != null && b != null && a >= 0.5 && b >= 0.5) {
          final bool firstIsPrice =
              (u1 == 'TL' || u1 == '₺') || (u2.startsWith('L'));
          if (firstIsPrice) {
            unitPrice ??= a;
            liters ??= b;
          } else {
            liters ??= a;
            unitPrice ??= b;
          }
        }
      }

      // 2. Litre / Miktar satırı ("42,500 LT", "MİKTAR: 45,20", "35.00 LİTRE")
      if (liters == null) {
        final RegExpMatch? literUnitMatch = RegExp(
          r'(\d{1,4}[.,]\d{1,3})\s*(?:LT|LİTRE|LITRE|L)\b',
          caseSensitive: false,
        ).firstMatch(repaired);
        if (literUnitMatch != null &&
            !upper.contains('TL/L') &&
            !upper.contains('₺/L')) {
          final double? v = _parseLooseDecimal(literUnitMatch.group(1)!);
          if (v != null && v >= 0.5 && v <= 1500) {
            liters = v;
          }
        } else if (upper.contains('MİKTAR') || upper.contains('MIKTAR')) {
          final RegExpMatch? m =
              RegExp(r'(\d{1,4}[.,]\d{1,3})').firstMatch(repaired);
          if (m != null) {
            final double? v = _parseLooseDecimal(m.group(1)!);
            if (v != null && v >= 0.5 && v <= 1500) {
              liters = v;
            }
          }
        }
      }

      // 3. Birim Fiyat satırı ("BİRİM FİYAT: 46,85", "46,850 TL/LT", "FİYATI 47,10")
      if (unitPrice == null &&
          (upper.contains('FIYAT') ||
              upper.contains('FİYAT') ||
              upper.contains('B.FIY') ||
              upper.contains('TL/L') ||
              upper.contains('₺/L'))) {
        final RegExpMatch? m =
            RegExp(r'(\d{1,3}[.,]\d{2,4})').firstMatch(repaired);
        if (m != null) {
          final double? val = _parseLooseDecimal(m.group(1)!);
          if (val != null && val >= 5 && val <= 400) {
            unitPrice = val;
          }
        }
      }

      // 4. Toplam Tutar / Ödenecek Tutar satırı (Fatura ve Fiş)
      if ((upper.contains('GENEL TOPLAM') ||
              upper.contains('ÖDENECEK') ||
              upper.contains('ODENECEK') ||
              upper.contains('TOPLAM') ||
              upper.contains('TUTAR')) &&
          !upper.contains('KDV TOPLAM') &&
          !upper.contains('ARA TOPLAM') &&
          !upper.contains('MATRAH')) {
        final RegExpMatch? m = RegExp(
          r'\*?(\d{1,3}(?:[.\s]\d{3})*[.,]\d{2}|\d{2,7}[.,]\d{2})',
        ).firstMatch(repaired);
        if (m != null) {
          final double? val = _parseLooseDecimal(m.group(1)!);
          if (val != null && val >= 20) {
            // Faturada birden fazla toplam satırı varsa en son/genel olanı tercih et
            rawTotalCost = val;
          }
        }
      }
    }

    // E-Arşiv faturada KDV hariç birim fiyat okunduysa (%20 KDV kontrolü)
    if (isInvoice &&
        liters != null &&
        unitPrice != null &&
        rawTotalCost != null) {
      final double netProduct = liters * unitPrice;
      final double grossWithVat20 = netProduct * 1.20;
      if ((grossWithVat20 - rawTotalCost).abs() <= 2.0 &&
          (netProduct - rawTotalCost).abs() > 5.0) {
        unitPrice = double.parse((unitPrice * 1.20).toStringAsFixed(2));
      }
    }

    // BOZUK / SİLİK FİŞ KURTARMA KURALI:
    // Litre ve Birim Fiyat biliniyorsa Toplam Tutar her zaman Litre × Birim Fiyat çarpımıyla doğrulanır/hesaplanır!
    double? finalTotal = rawTotalCost;
    bool computedByMult = false;

    if (liters != null && unitPrice != null && liters > 0 && unitPrice > 0) {
      final double multiplied =
          double.parse((liters * unitPrice).toStringAsFixed(2));
      if (finalTotal == null || (finalTotal - multiplied).abs() > 1.0) {
        finalTotal = multiplied;
        computedByMult = true;
      }
    } else if (liters != null &&
        finalTotal != null &&
        unitPrice == null &&
        liters > 0) {
      unitPrice = double.parse((finalTotal / liters).toStringAsFixed(2));
    } else if (unitPrice != null &&
        finalTotal != null &&
        liters == null &&
        unitPrice > 0) {
      liters = double.parse((finalTotal / unitPrice).toStringAsFixed(2));
    }

    return ReceiptFuelSuggestion(
      liters: liters != null ? double.parse(liters.toStringAsFixed(2)) : null,
      unitPrice:
          unitPrice != null ? double.parse(unitPrice.toStringAsFixed(2)) : null,
      totalCost: finalTotal,
      stationBrand: detectedBrand,
      wasTotalComputedByMultiplication: computedByMult,
      isInvoice: isInvoice,
    );
  }

  /// OCR metin bloklarından sadece fiş/fatura/kadran bölgesini net bırakacak
  /// ve dış alanlar ile kart/TCKN/VKN bloklarını blurlayacak gizlilik planını üretir.
  static ReceiptMaskPlan buildPrivacyMaskPlan(List<OcrTextBlockInfo> blocks) {
    if (blocks.isEmpty) {
      // OCR bloğu bulunamadıysa merkezdeki %78'lik fiş/kadran penceresini koru, kenarları maskele
      return const ReceiptMaskPlan(
        focusRegion: OcrNormalizedBox(
          left: 0.08,
          top: 0.10,
          right: 0.92,
          bottom: 0.90,
        ),
        redactBoxes: <OcrNormalizedBox>[],
      );
    }

    double minL = 1.0;
    double minT = 1.0;
    double maxR = 0.0;
    double maxB = 0.0;
    final List<OcrNormalizedBox> redactions = <OcrNormalizedBox>[];

    for (final OcrTextBlockInfo b in blocks) {
      if (b.box.left < minL) minL = b.box.left;
      if (b.box.top < minT) minT = b.box.top;
      if (b.box.right > maxR) maxR = b.box.right;
      if (b.box.bottom > maxB) maxB = b.box.bottom;

      if (_sensitiveLinePattern.hasMatch(b.text)) {
        redactions.add(
          OcrNormalizedBox(
            left: (b.box.left - 0.015).clamp(0.0, 1.0),
            top: (b.box.top - 0.008).clamp(0.0, 1.0),
            right: (b.box.right + 0.015).clamp(0.0, 1.0),
            bottom: (b.box.bottom + 0.008).clamp(0.0, 1.0),
          ),
        );
      }
    }

    // Fiş kağıdı kenar payı (%4 yatay, %3.5 dikey)
    final OcrNormalizedBox focus = OcrNormalizedBox(
      left: (minL - 0.045).clamp(0.0, 0.95),
      top: (minT - 0.035).clamp(0.0, 0.95),
      right: (maxR + 0.045).clamp(0.05, 1.0),
      bottom: (maxB + 0.035).clamp(0.05, 1.0),
    );

    return ReceiptMaskPlan(
      focusRegion: focus,
      redactBoxes: redactions,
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
