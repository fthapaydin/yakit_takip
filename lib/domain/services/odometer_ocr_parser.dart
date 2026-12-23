import 'dart:math' as math;

class OdometerCandidate {
  const OdometerCandidate({
    required this.kilometer,
    required this.rawSnippet,
    required this.confidenceScore,
  });

  final int kilometer;
  final String rawSnippet;
  final int confidenceScore;

  /// Forma kendiliğinden yazılacak kadar güvenilir mi? Değilse yalnızca
  /// seçenek olarak gösterilir.
  bool get isReliable => confidenceScore >= 40;
}

/// OCR'ın bulduğu tek satır; konumlar piksel cinsindendir.
class OcrLine {
  const OcrLine({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.angle = 0,
    double? length,
    double? thickness,
  }) : length = length ?? right - left,
       thickness = thickness ?? bottom - top;

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  /// Yazı yönü (radyan). Eğik veya yan çekilen fişte sütunları eşlemek için.
  final double angle;

  /// Yazı yönündeki uzunluk ve harf yüksekliği (kutu eğik fişte daha büyüktür).
  final double length;
  final double thickness;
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
  const OcrTextBlockInfo({required this.text, required this.box});

  final String text;
  final OcrNormalizedBox box;
}

class ReceiptMaskPlan {
  const ReceiptMaskPlan({
    required this.focusRegion,
    required this.redactBoxes,
    this.keepBoxes,
  });

  /// Sadece fiş / fatura veya kadranın bulunduğu net kalacak ana pencere (0..1 normalize koordinat)
  final OcrNormalizedBox focusRegion;

  /// Fiş/fatura içinde kredi kartı, VKN/TCKN, adres, POS onay kodu gibi blurlanacak hassas bloklar
  final List<OcrNormalizedBox> redactBoxes;

  /// Verildiyse pencerede yalnızca bu alanlar net kalır, gerisi bulanıktır.
  final List<OcrNormalizedBox>? keepBoxes;
}

/// Fişin para birimi. Kayıtlar ₺ tutulduğundan diğerleri forma yazılmaz.
enum ReceiptCurrency {
  pound('£'),
  dollar(r'$'),
  euro('€');

  const ReceiptCurrency(this.symbol);

  final String symbol;
}

class ReceiptFuelSuggestion {
  const ReceiptFuelSuggestion({
    this.liters,
    this.unitPrice,
    this.totalCost,
    this.stationBrand,
    this.wasTotalComputedByMultiplication = false,
    this.isInconsistent = false,
    this.isInvoice = false,
    this.foreignCurrency,
    this.gallons,
  });

  final double? liters;
  final double? unitPrice;
  final double? totalCost;
  final String? stationBrand;

  /// Fiş bozuk/silik olduğunda Litre × Birim Fiyat çarpımıyla otomatik tamamlandı mı?
  final bool wasTotalComputedByMultiplication;
  final bool isInvoice;

  /// Litre × birim fiyat, fişte yazan tutarı tutmuyor: biri yanlış okunmuş.
  final bool isInconsistent;

  /// ₺ dışında bir para birimi; `null` ise tutarlar ₺'dir.
  final ReceiptCurrency? foreignCurrency;

  /// Fişte galon yazıyorsa okunan değer; [liters] litreye çevrilmiştir.
  final double? gallons;

  bool get hasAny => liters != null || unitPrice != null || totalCost != null;
}

/// Kadran, Termal Akaryakıt Fişi ve E-Arşiv Fatura OCR Motoru:
/// 1) Bozuk/silik fişlerde Litre × Birim Fiyat çarpımıyla toplam tutarı hatasız kurtarır,
/// 2) Fiş/fatura gövdesini odaklayıp dış alanları ve kart/TCKN/VKN satırlarını maskeleme planı çıkarır.
class OdometerOcrParser {
  const OdometerOcrParser._();

  static final RegExp _timePattern = RegExp(r'\b\d{1,2}:\d{2}(?::\d{2})?\b');
  static final RegExp _datePattern = RegExp(
    r'(?<!\d)\d{1,2}([./-])\d{1,2}\1(?:20)?\d{2}(?!\d)',
  );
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

  // Aşağıdaki kalıplar _fold() uygulanmış (büyük harf, Türkçe harfsiz) metinde
  // aranır; İngilizce etiketler önce _toTurkishLabels() ile çevrilir.

  static final RegExp _sensitiveLinePattern = RegExp(
    r'KREDI\s*KART|BANKA|ONAY\s*KOD|PROVIZYON|SLIP|TERMINAL|IS\s?YERI\s*NO|'
    r'TEMASSIZ|(?<![A-Z])AID(?![A-Z])|TCKN|VKN|VERGI\s*(?:DAIRESI|NO)|'
    r'(?<![A-Z])V\.\s?D|T\.?C\.?\s*(?:KIMLIK|NO)|MERSIS|ETTN|IMZA|IBAN|'
    // İngilizce fiş
    r'(?<![A-Z])(?:VISA|MASTERCARD|MAESTRO|AMEX|DEBIT|CREDIT|CONTACTLESS|'
    r'MERCHANT|SIGNATURE|TEL|PHONE|AUTH|APPROVAL)(?![A-Z])|'
    r'CARD\s*(?:NO|NUMBER|ENDING)|(?:VAT|TAX)\s*(?:REG|N[O0]|ID)(?![A-Z])|X{4,}|'
    r'\(\d{3}\)\s*\d{3}[ -]?\d{4}|'
    r'\*{3,}|\d{4}\s*\*{2,}|'
    // Kart, TCKN, VKN veya telefon: ayraçsız en az 10 hane
    r'(?<![\dA-Z.,])(?:\d[ -]?){9,18}\d(?![\d.,])',
  );
  static final RegExp _personLinePattern = RegExp(
    r'MUSTERI(?!\s*NUSHA)|SAYIN|ADRES|(?<![A-Z])ALICI(?![A-Z])|'
    r'CUSTOMER(?!\s*COPY)|(?:BILL|SOLD)\s*TO(?![A-Z])|CARDHOLDER',
  );

  static const Map<String, String> _knownBrands = <String, String>{
    'OPET': 'Opet',
    'SHELL': 'Shell',
    'PETROL OFISI': 'Petrol Ofisi',
    'TURKIYE PETROLLERI': 'Türkiye Petrolleri',
    'AYTEMIZ': 'Aytemiz',
    'TOTALENERGIES': 'TotalEnergies',
    'LUKOIL': 'Lukoil',
    'KADOIL': 'Kadoil',
    'ALPET': 'Alpet',
    'BP': 'BP',
    'ESSO': 'Esso',
    'CHEVRON': 'Chevron',
    'EXXON': 'Exxon',
    'TEXACO': 'Texaco',
  };

  /// Okunamayan karakter bitişiğindeki sayı parçası (`1.0?3,25` → `3,25`) alınmaz.
  static const String _numStart = r'(?<![\d.,?#])';
  static const String _numEnd = r'(?![\d?#]|[.,]\d)';
  static const String _number =
      '$_numStart(\\d{1,3}(?:[.,]\\d{3})+[.,]\\d{1,2}|\\d{1,5}[.,]\\d{1,4})$_numEnd';
  static const String _unit = r'(LITRE|LT|KWH|GALON|L|TL|₺)?\.?(?![A-Z])';

  static final RegExp _pumpLine = RegExp(
    '$_number\\s*$_unit\\s*[X*]\\s*$_number\\s*$_unit',
  );
  static final RegExp _amountThenUnit = RegExp(
    '$_number\\s*(?:LITRE|LT|KWH|GALON|L)(?![A-Z])',
  );
  static final RegExp _unitThenAmount = RegExp(
    '(?<![A-Z/])(?:LITRE|LT|KWH|GALON|MIKTAR)(?:\\s*\\([A-Z]+\\))?[\\s:.=]*$_number',
  );
  static final RegExp _priceLabel = RegExp(
    r'FIYAT|B\.\s?FIY|(?:TL|₺)\s?/\s?(?:L|KWH)|'
    r'\d\s?/\s?(?:L|LT|LITRE|GALON|KWH)(?![A-Z])',
  );
  static final RegExp _priceValue = RegExp(
    '$_numStart(\\d{1,3}[.,]\\d{2,4})$_numEnd',
  );
  static final RegExp _moneyValue = RegExp(
    '$_numStart(\\d{1,3}(?:[., ]\\d{3})+[.,]\\d{2}|\\d{1,7}[.,]\\d{2})$_numEnd',
  );
  static final RegExp _discountLabel = RegExp(r'INDIRIM|ISKONTO');
  static final RegExp _notATotal = RegExp(
    r'MATRAH|ARA\s*TOPLAM|HARIC|MAL\s*HIZMET|TENDER|CHANGE|LITRE|GALON|MIKTAR|(?<![A-Z])LT(?![A-Z])',
  );
  static final RegExp _anyLabel = RegExp(
    r'TOPLAM|KDV|TUTAR|ODENECEK|LITRE|GALON|MIKTAR|FIYAT|NAKIT|KREDI|KM|MATRAH|INDIRIM',
  );
  static final RegExp _valueOnly = RegExp(
    r'^[*₺\s-]*\d[\d.,\sOISB]*(?:TL|LT|LITRE|L|KWH|KM|₺)?\.?$',
  );
  static final List<RegExp> _receiptMarkers = <RegExp>[
    RegExp(r'TOPLAM|TUTAR|ODENECEK'),
    RegExp(r'KDV'),
    RegExp(r'(?<![A-Z])FIS(?![A-Z])|FATURA'),
    RegExp(r'NAKIT|KREDI|BANKA'),
    RegExp(r'FIYAT|(?:TL|₺)\s?/\s?L'),
    RegExp(r'\d\s*(?:LT|LITRE|KWH|GALON)(?![A-Z/])'),
    RegExp(r'(?<![A-Z])V\.\s?D|VKN|VERGI'),
    RegExp(r'\d[.,]\d{2}\s*(?:TL|₺)|\*\d[\d.]*,\d{2}|[£$€]\s?\d'),
  ];
  static final RegExp _receiptKm = RegExp(
    r'(?<![A-Z])(?:KM|KILOMETRE|SAYAC|ODO|ODOMETER|MILEAGE)\W{0,4}'
    r'(\d{1,3}(?:[., ]\d{3})+|\d{3,7})(?![\d]|[.,]\d)\s*(MILES|MI(?![A-Z]))?|'
    r'(?<![\d.,])(\d{1,3}(?:[., ]\d{3})+|\d{3,7})\s*(?:KM(?![A-Z/])|(MILES|MI(?![A-Z/])))',
  );

  static const double _litersPerUsGallon = 3.785411784;
  static const double _litersPerImperialGallon = 4.54609;
  static const double _kmPerMile = 1.609344;
  static final RegExp _milesSuffix = RegExp(
    r'^\s*mi(?:les)?(?![a-z/])',
    caseSensitive: false,
  );

  static final RegExp _turkishReceipt = RegExp(
    r'KDV|TOPLAM|TUTAR|ODENECEK|FIYAT|(?<![A-Z])(?:TL|TRY|FIS)(?![A-Z])',
  );

  /// İngilizce fişteki etiketlerin karşılıkları. Sıra önemlidir: uzun kalıplar
  /// önce gelir ("SUBTOTAL", "TOTAL"den önce).
  static final List<(RegExp, String)> _englishLabels = <(RegExp, String)>[
    for (final (String, String) e in <(String, String)>[
      (r'SUB[\s-]*TOTAL', 'ARA TOPLAM'),
      (r'CHANGE\s*DUE', 'CHANGE'),
      (r'GRAND\s*TOTAL', 'GENEL TOPLAM'),
      (r'(?:TOTAL|AMOUNT|BALANCE)\s*(?:DUE|PAYABLE|TO\s*PAY)', 'ODENECEK'),
      (r'(?:FUEL\s*)?TOTAL\s*(?:PRICE|COST|SALE)', 'TOPLAM'),
      (r'(?:FUEL\s*)?SALE\s*(?:TOTAL|AMOUNT)|FUEL\s*SALE', 'TOPLAM'),
      (r'TOTAL', 'TOPLAM'),
      (r'INC(?:L|LUDING|LUSIVE)?\.?\s*(?:OF\s*)?(?:VAT|TAX)', 'KDV DAHIL'),
      (r'EX(?:C|CL|CLUDING|CLUSIVE)?\.?\s*(?:VAT|TAX)', 'KDV HARIC'),
      (r'VAT|TAX|GST', 'KDV'),
      (r'INCLUDED|INCL', 'DAHIL'),
      (r'NET', 'MATRAH'),
      (r'DISCOUNT|SAVINGS?|COUPON|REBATE', 'INDIRIM'),
      (r'UNIT\s*PRICE|PRICE|PPL|PPG', 'BIRIM FIYAT'),
      (r'QUANTITY|QTY|VOLUME', 'MIKTAR'),
      (r'LIT(?:ER|RE)S?|LTRS?', 'LITRE'),
      (r'GALLONS?|GALS?', 'GALON'),
      (r'AMOUNT', 'TUTAR'),
      (r'INVOICE', 'FATURA'),
      (r'RECEIPT', 'FIS'),
      (r'CASH', 'NAKIT'),
    ])
      (RegExp('(?<![A-Z])(?:${e.$1})(?![A-Z])'), e.$2),
  ];

  static String _toTurkishLabels(String folded) {
    String out = folded;
    for (final (RegExp pattern, String label) in _englishLabels) {
      out = out.replaceAll(pattern, label);
    }
    return out;
  }

  /// Türkçe fişte ₺ işareti sık sık £ veya € okunur; o yüzden Türkçe etiket
  /// görülen fiş her zaman ₺ sayılır.
  static ReceiptCurrency? _findForeignCurrency(String folded) {
    if (_turkishReceipt.hasMatch(folded) || folded.contains('₺')) return null;
    bool has(String pattern) => RegExp(pattern).hasMatch(folded);
    if (has(r'£|(?<![A-Z])GBP(?![A-Z])')) return ReceiptCurrency.pound;
    if (has(r'€|(?<![A-Z])EUR(?![A-Z])')) return ReceiptCurrency.euro;
    if (has(r'\$|(?<![A-Z])USD(?![A-Z])')) return ReceiptCurrency.dollar;
    // İşaret okunamadıysa: litre başına peni ve GB vergi no İngiltere'dir,
    // galon ABD'dir
    if (has(r'\d\s?P\s?/\s?L|(?<![A-Z])PPL(?![A-Z])|VAT.*(?<![A-Z])GB\s?\d')) {
      return ReceiptCurrency.pound;
    }
    if (has(r'(?<![A-Z])GAL(?:LON)?S?(?![A-Z])')) return ReceiptCurrency.dollar;
    return null;
  }

  /// "£62.43" ve "42.50 L @ 146.9p/L" yazımlarını ortak biçime getirir.
  static String _normalizeForeign(String line) => line
      .replaceAll(RegExp(r'[£$€]|(?<![A-Z])(?:GBP|EUR|USD)(?![A-Z])'), ' ')
      .replaceAll('@', ' X ')
      .replaceAllMapped(
        // Pompa fiyatı tek ondalıklı penidir: 146.9
        RegExp(r'(?<![\d.,])(\d{2,3}[.,]\d)\s?P?(?![\dA-Z.,])'),
        (Match m) => '${m[1]}0',
      )
      .replaceAll(RegExp(r'(?<=\d)\s?P(?![A-Z])'), '')
      .replaceAll(RegExp(' {2,}'), ' ');

  /// Büyük harfe çevirir ve Türkçe harfleri sadeleştirir. OCR `ı/i/İ/I`
  /// ayrımını sık karıştırdığı için aramalar bu biçimde yapılır.
  static String _fold(String s) => s
      .toUpperCase()
      .replaceAll('İ', 'I')
      .replaceAll('Ş', 'S')
      .replaceAll('Ğ', 'G')
      .replaceAll('Ü', 'U')
      .replaceAll('Ö', 'O')
      .replaceAll('Ç', 'C')
      .replaceAll('×', 'X')
      .replaceAll(RegExp(r'\bTOP\s+LAM\b'), 'TOPLAM');

  static List<String> _lines(String text) => text
      .split(RegExp(r'[\r\n]+'))
      .map((String l) => l.trim())
      .where((String l) => l.isNotEmpty)
      .toList(growable: false);

  /// Termal baskıda karışan karakterleri yalnızca sayı içinde düzeltir.
  static String _repairDigits(String line) {
    return line
        // OCR ayraçtan sonra sık sık boşluk bırakır: "1.993, 25"
        .replaceAllMapped(
          RegExp(
            r'(?<=\d)\s?([.,])\s(?=[\deOoIlSB]{2,3}(?![\p{L}\d]|[.,]\d(?!\d)))',
            unicode: true,
          ),
          (Match m) => m[1]!,
        )
        // "42,50l" sondaki l litredir, 1 değil
        .replaceAllMapped(
          RegExp(r'(\d[.,]\d{2,3})\s*[lL](?![\p{L}\d])', unicode: true),
          (Match m) => '${m[1]} LT',
        )
        .replaceAllMapped(RegExp(r'(?<=\d)[oO]|[oO](?=\d)'), (_) => '0')
        .replaceAllMapped(
          RegExp(
            r'(?<![\p{L}\d])[\deOoIlSB.,]*[.,][\deOoIlSB]{1,4}(?=LT|TL|[^\p{L}\d]|$)',
            unicode: true,
          ),
          (Match m) {
            final String token = m[0]!;
            if (!token.contains(RegExp(r'\d'))) return token;
            return token
                .replaceAll(RegExp('[Ooe]'), '0')
                .replaceAll(RegExp('[Il]'), '1')
                .replaceAll('S', '5')
                .replaceAll('B', '8');
          },
        );
  }

  /// OCR "TOPLAM" ile tutarını ayrı satırlara düşürürse yeniden eşler.
  /// Etiket ve değer sayıları tutmuyorsa hangisinin kime ait olduğu
  /// bilinemez; o durumda dokunulmaz.
  static List<String> _pairSplitLabels(List<String> lines) {
    final List<String> out = <String>[];
    int i = 0;
    bool isLabel(String l) =>
        _anyLabel.hasMatch(l) && !l.contains(RegExp(r'\d'));
    while (i < lines.length) {
      int labels = i;
      while (labels < lines.length && isLabel(lines[labels])) {
        labels++;
      }
      int values = labels;
      while (values < lines.length && _valueOnly.hasMatch(lines[values])) {
        values++;
      }
      final int count = labels - i;
      if (count > 0 && values - labels == count) {
        for (int k = 0; k < count; k++) {
          out.add('${lines[i + k]} ${lines[labels + k]}');
        }
        i = values;
      } else {
        out.add(lines[i]);
        i++;
      }
    }
    return out;
  }

  /// Fişte etiket solda, değer sağdadır ve OCR bunları ayrı bloklar olarak
  /// verir. Aynı hizadaki parçaları tek satırda birleştirir.
  static String joinRows(List<OcrLine> lines) =>
      _groupRows(lines)
          .map((List<OcrLine> row) => row.map((OcrLine l) => l.text).join(' '))
          .join('\n');

  /// Yukarıdan aşağıya satırlar; her satır soldan sağa sıralı.
  static List<List<OcrLine>> _groupRows(List<OcrLine> lines) {
    if (lines.isEmpty) return <List<OcrLine>>[];
    // Yönü en uzun satırlar en doğru verir; açılar ilkine göre ölçülür ki
    // ters fişte +180/-180 birbirine karışmasın
    final List<OcrLine> byLength = <OcrLine>[...lines]
      ..sort((OcrLine a, OcrLine b) => b.length.compareTo(a.length));
    final double reference = byLength.first.angle;
    final List<double> offsets = byLength.take(7).map((OcrLine l) {
      final double d = l.angle - reference;
      return math.atan2(math.sin(d), math.cos(d));
    }).toList()..sort();
    final double angle = reference + offsets[offsets.length ~/ 2];
    final double c = math.cos(angle);
    final double s = math.sin(angle);

    // Fişi düz duruyormuş gibi döndürülmüş konumlar
    double along(OcrLine l) =>
        (l.left + l.right) / 2 * c + (l.top + l.bottom) / 2 * s;
    double across(OcrLine l) =>
        (l.top + l.bottom) / 2 * c - (l.left + l.right) / 2 * s;

    final List<OcrLine> sorted = <OcrLine>[...lines]
      ..sort((OcrLine a, OcrLine b) => across(a).compareTo(across(b)));
    final List<List<OcrLine>> rows = <List<OcrLine>>[];
    for (final OcrLine l in sorted) {
      if (rows.isNotEmpty) {
        final OcrLine first = rows.last.first;
        final bool sameHeight =
            (across(l) - across(first)).abs() <=
            0.5 * math.min(l.thickness, first.thickness);
        final bool overlaps = rows.last.any(
          (OcrLine o) =>
              (along(l) - along(o)).abs() < (l.length + o.length) / 2 - 2,
        );
        if (sameHeight && !overlaps) {
          rows.last.add(l);
          continue;
        }
      }
      rows.add(<OcrLine>[l]);
    }
    for (final List<OcrLine> row in rows) {
      row.sort((OcrLine a, OcrLine b) => along(a).compareTo(along(b)));
    }
    return rows;
  }

  static bool _looksLikeReceipt(String folded) {
    final String text = _toTurkishLabels(folded);
    return _receiptMarkers.where((RegExp r) => r.hasMatch(text)).length >= 2;
  }

  static int _toKm(String digits, {required bool miles}) {
    final int value = int.parse(digits.replaceAll(RegExp(r'\D'), ''));
    return miles ? (value * _kmPerMile).round() : value;
  }

  static List<OdometerCandidate> extractCandidates(
    String recognizedText, {
    int? minimumExpectedKm,
  }) {
    if (recognizedText.trim().isEmpty) {
      return const <OdometerCandidate>[];
    }

    // Fişteki tutar, fiş no ve vergi no kilometre sanılmasın: fişte yalnızca
    // açıkça km olarak yazılmış değer alınır.
    if (_looksLikeReceipt(_fold(recognizedText))) {
      final Set<int> found = <int>{
        for (final String line in _pairSplitLabels(
          _lines(recognizedText)
              .map((String l) => _toTurkishLabels(_fold(l)))
              .toList(),
        ))
          for (final RegExpMatch m in _receiptKm.allMatches(line))
            _toKm((m[1] ?? m[3])!, miles: (m[2] ?? m[4]) != null),
      };
      return <OdometerCandidate>[
        for (final int km in found)
          if (km > 0)
            OdometerCandidate(
              kilometer: km,
              rawSnippet: 'KM $km',
              confidenceScore: km >= (minimumExpectedKm ?? 0) ? 90 : 10,
            ),
      ]..sort(
        (OdometerCandidate a, OdometerCandidate b) =>
            b.confidenceScore.compareTo(a.confidenceScore),
      );
    }

    final List<String> lines = _lines(recognizedText);

    final Map<int, OdometerCandidate> bestByKm = <int, OdometerCandidate>{};

    for (final String originalLine in lines) {
      String cleanedLine = originalLine
          .replaceAll(_timePattern, ' ')
          .replaceAll(_datePattern, ' ')
          .replaceAll(_tempPattern, ' ');

      final bool hasKmHint = _kmKeywordPattern.hasMatch(originalLine);
      final bool hasTripOrSpeedHint = _tripKeywordPattern.hasMatch(
        originalLine,
      );

      cleanedLine = cleanedLine.replaceAllMapped(
        RegExp(r'(?<=\d)[oO]|[oO](?=\d)'),
        (_) => '0',
      );

      final Iterable<RegExpMatch> matches = RegExp(
        // para veya ondalık | binlik ayraçlı km (ondalığı olabilir) | düz sayı
        r'\d{1,3}(?:[ .,]\d{3})+[.,]\d{2}(?!\d)|\d{1,4}[.,]\d{1,2}(?!\d)|'
        r'\d{1,3}(?:[ .,]\d{3})+(?!\d)|\d+',
      ).allMatches(cleanedLine);

      for (final RegExpMatch match in matches) {
        final String token = match.group(0)!.trim();

        final bool looksLikeDecimalTrip = RegExp(r'[.,]\d{1,2}$')
            .hasMatch(token);
        if (looksLikeDecimalTrip) {
          continue;
        }

        final String digitsOnly = token.replaceAll(RegExp(r'[^0-9]'), '');
        if (digitsOnly.length < 2 || digitsOnly.length > 7) {
          continue;
        }

        final int? parsed = int.tryParse(digitsOnly);
        final bool inMiles = _milesSuffix.hasMatch(
          cleanedLine.substring(match.end),
        );
        final int? value = parsed != null && inMiles
            ? (parsed * _kmPerMile).round()
            : parsed;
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

  static double? _inRange(double? v, double min, double max) =>
      v != null && v >= min && v <= max ? v : null;
  static double? _asLiters(double? v) => _inRange(v, 0.5, 1500);
  static double _round2(double v) => double.parse(v.toStringAsFixed(2));

  static int _decimals(String raw) =>
      raw.length - 1 - raw.lastIndexOf(RegExp('[.,]'));

  /// Tutar satırının önceliği: ödenecek > genel toplam > toplam > tutar.
  static int _totalRank(String line) {
    if (_notATotal.hasMatch(line) || _discountLabel.hasMatch(line)) return 0;
    if (line.contains('KDV') && !line.contains('DAHIL')) return 0;
    if (line.contains('ODENECEK')) return 4;
    if (line.contains(RegExp(r'GENEL\s*TOPLAM'))) return 3;
    if (line.contains('TOPLAM')) return 2;
    if (line.contains('TUTAR')) return 1;
    return 0;
  }

  static String? _findBrand(List<String> folded) {
    for (final MapEntry<String, String> e in _knownBrands.entries) {
      final RegExp word = RegExp('(?<![A-Z])${e.key}(?![A-Z])');
      if (folded.any(word.hasMatch)) return e.value;
    }
    // "TOTAL" İngilizce fişte tutar, kadranda toplam km demektir; istasyon adı
    // yalnızca en üstte ve altında değer yokken yazar
    final RegExp total = RegExp(r'(?<![A-Z])TOTAL(?![A-Z])');
    for (int i = 0; i < folded.length && i < 3; i++) {
      if (total.hasMatch(folded[i]) &&
          !folded[i].contains(RegExp(r'\d')) &&
          (i + 1 == folded.length || !_moneyValue.hasMatch(folded[i + 1]))) {
        return 'TotalEnergies';
      }
    }
    return null;
  }

  /// Fiş veya e-faturadan litre, birim fiyat, tutar ve istasyonu çıkarır.
  /// İkisi okunabildiyse üçüncüsü hesaplanır; okunamayan değer uydurulmaz.
  static ReceiptFuelSuggestion extractReceiptSuggestion(String recognizedText) {
    // Tarayıcıdaki okuyucu "@" işaretini "©" görüyor
    final List<String> folded = _lines(
      recognizedText.replaceAll(RegExp('[©®]'), '@'),
    ).map((String l) => _fold(_repairDigits(l))).toList();
    if (folded.isEmpty) return const ReceiptFuelSuggestion();
    final ReceiptCurrency? currency = _findForeignCurrency(folded.join('\n'));
    final bool foreign = currency != null;
    final List<String> lines = _pairSplitLabels(
      folded.map((String l) {
        final String line = _toTurkishLabels(l);
        return foreign || line.contains('@') ? _normalizeForeign(line) : line;
      }).toList(),
    );
    double? asPrice(double? v) => _inRange(v, foreign ? 0.3 : 1, 500);

    final bool isInvoice = lines.any(
      (String l) => l.contains(RegExp(r'E-\s?ARSIV|E-\s?FATURA|FATURA\s*NO')),
    );

    double? liters;
    double? unitPrice;
    double? total;
    int totalRank = 0;
    double discount = 0;
    bool inGallons = false;

    for (final String line in lines) {
      // Pompa satırı: "42,500 LT X 46,90" veya "46,90 TL X 42,50 LT"
      final RegExpMatch? pump = _pumpLine.firstMatch(line);
      if (pump != null && liters == null && unitPrice == null) {
        final double? a = _parseLooseDecimal(pump[1]!);
        final double? b = _parseLooseDecimal(pump[3]!);
        final String ua = pump[2] ?? '';
        final String ub = pump[4] ?? '';
        bool isMoney(String u) => u == 'TL' || u == '₺';
        bool isVolume(String u) => u.isNotEmpty && !isMoney(u);
        // Birim yoksa üç haneli kesir litredir (pompa 42,500 yazar)
        final bool priceFirst =
            isMoney(ua) ||
            isVolume(ub) ||
            (!isVolume(ua) &&
                !isMoney(ub) &&
                _decimals(pump[1]!) == 2 &&
                _decimals(pump[3]!) == 3);
        final double? l = _asLiters(priceFirst ? b : a);
        final double? p = asPrice(priceFirst ? a : b);
        if (l != null && p != null) {
          liters = l;
          unitPrice = p;
          inGallons = ua == 'GALON' || ub == 'GALON';
        }
      }

      final bool isPriceLine = _priceLabel.hasMatch(line);
      if (liters == null && !isPriceLine) {
        final RegExpMatch? m =
            _amountThenUnit.firstMatch(line) ??
            _unitThenAmount.firstMatch(line);
        if (m != null) {
          liters = _asLiters(_parseLooseDecimal(m[1]!));
          inGallons = m[0]!.contains('GALON');
        }
      }
      if (unitPrice == null && isPriceLine) {
        final RegExpMatch? m = _priceValue.firstMatch(line);
        if (m != null) unitPrice = asPrice(_parseLooseDecimal(m[1]!));
      }

      final Iterable<RegExpMatch> money = _moneyValue.allMatches(line);
      if (money.isEmpty) continue;
      final double? amount = _parseLooseDecimal(money.last[1]!);
      if (amount == null) continue;
      if (_discountLabel.hasMatch(line)) {
        discount += amount;
        continue;
      }
      final int rank = _totalRank(line);
      if (rank > 0 &&
          rank >= totalRank &&
          _inRange(amount, foreign ? 1 : 20, 10000000) != null) {
        total = amount;
        totalRank = rank;
      }
    }

    // İngiltere'de pompa fiyatı penidir: 146.9 -> £1.469
    if (currency == ReceiptCurrency.pound &&
        unitPrice != null &&
        unitPrice > 20) {
      unitPrice = unitPrice / 100;
    }

    // Faturada birim fiyat KDV hariç yazar; pompa fiyatına çevir (%20)
    if (isInvoice && liters != null && unitPrice != null && total != null) {
      final double net = liters * unitPrice;
      if ((net * 1.20 - total).abs() <= 2.0 && (net - total).abs() > 5.0) {
        unitPrice = _round2(unitPrice * 1.20);
      }
    }

    final double tolerance = foreign ? 0.3 : 1.0;
    bool computed = false;
    bool inconsistent = false;
    if (liters != null && unitPrice != null) {
      final double product = _round2(liters * unitPrice);
      if (total == null) {
        total = product;
        computed = true;
      } else if ((total - product).abs() > tolerance &&
          (total + discount - product).abs() > tolerance) {
        // Hangisinin yanlış okunduğu bilinemez: fişte yazan tutar korunur,
        // kullanıcı uyarılır.
        inconsistent = true;
      }
    } else if (liters != null && total != null) {
      unitPrice = asPrice((total + discount) / liters);
      inconsistent = unitPrice == null;
    } else if (unitPrice != null && total != null) {
      liters = _asLiters(_round2((total + discount) / unitPrice));
      inconsistent = liters == null;
    }

    final double? gallons = inGallons ? liters : null;
    if (inGallons && liters != null) {
      final double size = currency == ReceiptCurrency.pound
          ? _litersPerImperialGallon
          : _litersPerUsGallon;
      liters *= size;
      if (unitPrice != null) unitPrice /= size;
    }

    return ReceiptFuelSuggestion(
      foreignCurrency: currency,
      gallons: gallons,
      liters: liters == null ? null : _round2(liters),
      unitPrice: unitPrice == null ? null : _round2(unitPrice),
      totalCost: total,
      stationBrand: _findBrand(folded),
      wasTotalComputedByMultiplication: computed,
      isInconsistent: inconsistent,
      isInvoice: isInvoice,
    );
  }

  static bool _isSensitive(String text) {
    final String folded = _fold(text);
    return _sensitiveLinePattern.hasMatch(folded) ||
        _personLinePattern.hasMatch(folded);
  }

  /// Gizlenecek satırlar. Numara etiketin sağında, ad ve adres ise etiketin
  /// altında durur ve kendi başına tanınamaz; konumlarından bulunur.
  static Set<OcrLine> sensitiveLines(List<OcrLine> lines) {
    final Set<OcrLine> hidden = <OcrLine>{};
    int personRows = 0;
    for (final List<OcrLine> row in _groupRows(lines)) {
      final String folded = _fold(
        row.map((OcrLine l) => _repairDigits(l.text)).join(' '),
      );
      final String labels = _toTurkishLabels(folded);
      if (_personLinePattern.hasMatch(folded)) {
        hidden.addAll(row);
        personRows = 2;
        continue;
      }
      // Tutar veya yakıt satırına gelindiyse kişi bölümü bitmiştir
      if (_anyLabel.hasMatch(labels) || _moneyValue.hasMatch(folded)) {
        personRows = 0;
      }
      if (personRows > 0) {
        hidden.addAll(row);
        personRows--;
        continue;
      }
      final int first = row.indexWhere((OcrLine l) => _isSensitive(l.text));
      if (first >= 0) hidden.addAll(row.skip(first));
    }
    return hidden;
  }

  static final RegExp _harmlessLine = RegExp(
    r'TOPLAM|KDV|TUTAR|ODENECEK|LITRE|MIKTAR|FIYAT|INDIRIM|MATRAH|'
    r'MOTORIN|BENZIN|KURSUNSUZ|DIZEL|DIESEL|UNLEADED|REGULAR|OTOGAZ|FATURA|'
    r'(?<![A-Z])(?:FIS|PLAKA|TARIH|SAAT|KM|LT|LPG|ODOMETER|MILEAGE)(?![A-Z])',
  );
  static final RegExp _twoNumberGroups = RegExp(r'\d{4}\D.*\d{4}\W*$');

  /// Net kalabilecek satırlar. Okuyucu kart satırını atlayabiliyor veya bozuk
  /// okuyor ("5400 Kkkk ok 1923"); bu yüzden tersten gidilir: zararsız olduğu
  /// anlaşılmayan hiçbir yer net bırakılmaz (spec 19).
  static List<OcrLine> harmlessLines(List<OcrLine> lines) {
    final Set<OcrLine> hidden = sensitiveLines(lines);
    final String folded = _fold(joinRows(lines));
    final bool receipt =
        _looksLikeReceipt(folded) || _moneyValue.hasMatch(folded);
    return <OcrLine>[
      for (final OcrLine l in lines)
        if (!hidden.contains(l) &&
            _isHarmless(_fold(_repairDigits(l.text)), receipt: receipt))
          l,
    ];
  }

  static bool _isHarmless(String folded, {required bool receipt}) {
    if (_sensitiveLinePattern.hasMatch(folded) ||
        _twoNumberGroups.hasMatch(folded)) {
      return false;
    }
    // Kadran: üzerindeki sayılar yeter
    if (!receipt) return folded.contains(RegExp(r'\d'));
    final String labels = _toTurkishLabels(folded);
    return _harmlessLine.hasMatch(labels) ||
        _moneyValue.hasMatch(folded) ||
        _pumpLine.hasMatch(labels) ||
        _datePattern.hasMatch(folded) ||
        _timePattern.hasMatch(folded) ||
        _knownBrands.keys.any(
          (String b) => RegExp('(?<![A-Z])$b(?![A-Z])').hasMatch(folded),
        );
  }

  /// [l] satırının kapladığı alan. Eğik satırın kutusu komşu satırlara da
  /// taşar; bu yüzden yazı yönünü izleyen dar dilimlere bölünür.
  static List<OcrNormalizedBox> lineBoxes(
    OcrLine l, {
    required int width,
    required int height,
  }) {
    final double slope = math.tan(l.angle);
    final double span = l.right - l.left;
    final double rise = span * slope.abs();
    final double tall = l.bottom - l.top;
    final int parts = rise < 2 || rise >= tall ? 1 : (rise / 2).ceil();
    final double textHeight = parts == 1 ? tall : tall - rise;
    final double pad = textHeight * 0.12;
    OcrNormalizedBox box(double x1, double y1, double x2, double y2) =>
        OcrNormalizedBox(
          left: (x1 / width).clamp(0.0, 1.0),
          top: (y1 / height).clamp(0.0, 1.0),
          right: (x2 / width).clamp(0.0, 1.0),
          bottom: (y2 / height).clamp(0.0, 1.0),
        );
    final double step = span / parts;
    return <OcrNormalizedBox>[
      for (int i = 0; i < parts; i++)
        () {
          final double offset = parts == 1
              ? 0
              : rise * ((slope > 0 ? i : parts - 1 - i) + 0.5) / parts;
          return box(
            l.left + step * i - (i == 0 ? pad : 0),
            l.top + offset - pad,
            l.left + step * (i + 1) + (i == parts - 1 ? pad : 0),
            l.top + offset + textHeight + pad,
          );
        }(),
    ];
  }

  /// Telefon ve web'in ortak gizleme planı. Zararsız satır yoksa null: neyin
  /// gizleneceği bilinmediğinden fotoğraf saklanmaz.
  static ReceiptMaskPlan? privacyMaskFor(
    List<OcrLine> lines, {
    required int width,
    required int height,
  }) {
    if (width <= 0 || height <= 0) return null;
    final List<OcrNormalizedBox> keep = <OcrNormalizedBox>[
      for (final OcrLine l in harmlessLines(lines))
        ...lineBoxes(l, width: width, height: height),
    ];
    if (keep.isEmpty) return null;
    final Set<OcrLine> sensitive = sensitiveLines(lines);
    final List<OcrTextBlockInfo> blocks = <OcrTextBlockInfo>[];
    final Set<OcrTextBlockInfo> hidden = <OcrTextBlockInfo>{};
    for (final OcrLine l in lines) {
      final OcrTextBlockInfo info = OcrTextBlockInfo(
        text: l.text,
        box: OcrNormalizedBox(
          left: (l.left / width).clamp(0.0, 1.0),
          top: (l.top / height).clamp(0.0, 1.0),
          right: (l.right / width).clamp(0.0, 1.0),
          bottom: (l.bottom / height).clamp(0.0, 1.0),
        ),
      );
      blocks.add(info);
      if (sensitive.contains(l)) hidden.add(info);
    }
    return buildPrivacyMaskPlan(blocks, hidden: hidden, keepBoxes: keep);
  }

  /// OCR metin bloklarından sadece fiş/fatura/kadran bölgesini net bırakacak
  /// ve dış alanlar ile kart/TCKN/VKN bloklarını blurlayacak gizlilik planını üretir.
  /// [hidden], içeriğinden bağımsız gizlenecek bloklardır.
  static ReceiptMaskPlan buildPrivacyMaskPlan(
    List<OcrTextBlockInfo> blocks, {
    Set<OcrTextBlockInfo> hidden = const <OcrTextBlockInfo>{},
    List<OcrNormalizedBox>? keepBoxes,
  }) {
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

      if (hidden.contains(b) || _isSensitive(b.text)) {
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
      keepBoxes: keepBoxes,
    );
  }

  /// Birden fazla ayraç varsa sonuncusu ondalıktır: "1.993,25", "1.993.25".
  static double? _parseLooseDecimal(String raw) {
    final String s = raw.replaceAll(' ', '');
    final int last = s.lastIndexOf(RegExp('[.,]'));
    if (last < 0) return double.tryParse(s);
    final String whole = s.substring(0, last).replaceAll(RegExp('[.,]'), '');
    return double.tryParse('$whole.${s.substring(last + 1)}');
  }
}
