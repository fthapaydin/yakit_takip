import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/domain/services/odometer_ocr_parser.dart';

ReceiptFuelSuggestion read(String text) =>
    OdometerOcrParser.extractReceiptSuggestion(text);

void expectFuel(
  ReceiptFuelSuggestion r, {
  double? liters,
  double? price,
  double? total,
}) {
  expect(
    (r.liters, r.unitPrice, r.totalCost),
    (liters, price, total),
    reason: 'litre, birim fiyat, tutar',
  );
}

List<int> kms(String text, {int? min}) => OdometerOcrParser.extractCandidates(
  text,
  minimumExpectedKm: min,
).map((OdometerCandidate c) => c.kilometer).toList();

const String cleanReceipt = '''
OPET PETROLCÜLÜK A.Ş.
MASLAK V.D. 6460028512
TARİH: 22.12.26 SAAT: 08:15
FİŞ NO: 004512
PLAKA: 34 ABC 123
MOTORİN
42,500 LT X 46,90
MOTORİN %20 *1.993,25
TOPKDV *332,21
TOPLAM *1.993,25
KREDİ KARTI *1.993,25
Z NO: 001823
''';

void main() {
  group('düzgün fiş', () {
    test('pompa satırı ve toplam', () {
      final ReceiptFuelSuggestion r = read(cleanReceipt);
      expectFuel(r, liters: 42.5, price: 46.9, total: 1993.25);
      expect(r.stationBrand, 'Opet');
      expect(r.wasTotalComputedByMultiplication, isFalse);
    });

    test('birim etiketi sayıdan önce', () {
      expectFuel(
        read('SHELL\nLİTRE: 35,20\nBİRİM FİYAT: 47,10\nTOPLAM: 1.657,92'),
        liters: 35.2,
        price: 47.1,
        total: 1657.92,
      );
    });

    test('etiketsiz çarpımda üç haneli kesir litredir', () {
      expectFuel(
        read('46,90 X 42,500\nTOPLAM 1.993,25'),
        liters: 42.5,
        price: 46.9,
        total: 1993.25,
      );
    });

    test('bin litreyi aşan dolum', () {
      expectFuel(
        read('1.250,50 LT X 46,00\nTOPLAM 57.523,00'),
        liters: 1250.5,
        price: 46,
        total: 57523,
      );
    });

    test('× işareti ve nokta ondalık', () {
      expectFuel(
        read('30.00 LT × 50.00\nTOPLAM 1500.00'),
        liters: 30,
        price: 50,
        total: 1500,
      );
    });

    test('elektrikli araç şarj fişi', () {
      expectFuel(
        read('ZES\n32,40 kWh X 9,50\nTOPLAM 307,80'),
        liters: 32.4,
        price: 9.5,
        total: 307.8,
      );
    });
  });

  group('tutar yanlış satırdan alınmaz', () {
    for (final String vatLine in <String>[
      'TOPLAM KDV *332,21',
      'KDV TUTARI 332,21',
      'TOPKDV *332,21',
      'KDV %20 TUTAR 332,21',
    ]) {
      test(vatLine, () {
        // Birim fiyat okunmadı: yanlış tutar yanlış fiyata da yol açar
        expectFuel(
          read('42,500 LT\nTOPLAM *1.993,25\n$vatLine'),
          liters: 42.5,
          price: 46.9,
          total: 1993.25,
        );
      });
    }

    test('toplam litre satırı tutar sanılmaz', () {
      expectFuel(
        read('TOPLAM LİTRE 42,50\nBİRİM FİYAT 46,90'),
        liters: 42.5,
        price: 46.9,
        total: 1993.25,
      );
    });

    test('indirimli fişte ödenen tutar korunur', () {
      final ReceiptFuelSuggestion r = read(
        '42,500 LT X 46,90\nARA TOPLAM 1.993,25\nİNDİRİM -50,00\nTOPLAM 1.943,25',
      );
      expectFuel(r, liters: 42.5, price: 46.9, total: 1943.25);
      expect(r.wasTotalComputedByMultiplication, isFalse);
    });
  });

  group('bozuk fiş', () {
    test('tutar okunamadı, hesaplanır', () {
      final ReceiptFuelSuggestion r = read(
        'OPET\n42,500 LT X 46,90\nTOPLAM *1.#?3,2',
      );
      expectFuel(r, liters: 42.5, price: 46.9, total: 1993.25);
      expect(r.wasTotalComputedByMultiplication, isTrue);
    });

    test('birim fiyat silik, tutardan bulunur', () {
      expectFuel(
        read('42,500 LT X ##,##\nTOPLAM *1.993,25'),
        liters: 42.5,
        price: 46.9,
        total: 1993.25,
      );
    });

    test('litre silik, tutardan bulunur', () {
      expectFuel(
        read('BİRİM FİYAT 46,90\nTOPLAM *1.993,25'),
        liters: 42.5,
        price: 46.9,
        total: 1993.25,
      );
    });

    test('termal baskıda O/0, l/1, S/5, B/8 karışması', () {
      expectFuel(
        read('4O,SO LT X 4B,OO\nTOPLAM *l.944,OO'),
        liters: 40.5,
        price: 48,
        total: 1944,
      );
    });

    test('üç değer birbirini tutmuyorsa kullanıcı uyarılır', () {
      final ReceiptFuelSuggestion r = read(
        '12,500 LT X 46,90\nTOPLAM *1.993,25',
      );
      expect(r.isInconsistent, isTrue);
      expect(read(cleanReceipt).isInconsistent, isFalse);
    });

    test('etiket ve değer ayrı satırlara düşmüş', () {
      expectFuel(
        read('42,500 LT X 46,90\nTOPLAM\n*1.993,25'),
        liters: 42.5,
        price: 46.9,
        total: 1993.25,
      );
    });

    test('yalnız tutar okunursa diğerleri uydurulmaz', () {
      expectFuel(read('TOPLAM *1.993,25'), total: 1993.25);
    });
  });

  group('fiş olmayan görsel', () {
    for (final String text in <String>[
      '',
      '   \n\n',
      'MERHABA DÜNYA',
      '####??**\n\\\\//',
      'Wi-Fi şifresi: abc12345',
      'EV MENÜSÜ\nMERCİMEK 45,00\nKEBAP 180,00',
      '9' * 5000,
    ]) {
      test('"${text.length > 24 ? text.substring(0, 24) : text}"', () {
        expect(read(text).hasAny, isFalse);
      });
    }

    test('saçma değerler elenir', () {
      final ReceiptFuelSuggestion r = read('9999,99 LT X 9999,99\nTOPLAM 1,00');
      expect(r.liters, isNull);
      expect(r.unitPrice, isNull);
    });
  });

  group('fişten km', () {
    test('tutar, fiş no, tarih ve vergi no km sanılmaz', () {
      expect(kms(cleanReceipt, min: 140000), isEmpty);
      expect(kms(cleanReceipt), isEmpty);
    });

    test('fişte yazan km alınır', () {
      expect(kms('$cleanReceipt\nKM: 142.650', min: 140000), <int>[142650]);
    });

    test('kadran fotoğrafı eskisi gibi okunur', () {
      expect(
        kms('08:15 21°C\n142650 km\nTRIP 124.3', min: 142000).first,
        142650,
      );
    });

    test('kadrandaki kısa tarih km sanılmaz', () {
      expect(kms('22.12.26\n142650', min: 142000), <int>[142650]);
    });
  });

  group('cihazda gerçek ML Kit çıktısı', () {
    test('ayraçtan sonra boşluk, bölünmüş TOPLAM', () {
      expectFuel(
        read(
          '42,500 LT X 46, 90\nMOTORİN %20 *1.993, 25\nTOPKDV *332, 21\n'
          'TOP LAM *1.993, 25\nKREDİ KARTI *1.993, 25',
        ),
        liters: 42.5,
        price: 46.9,
        total: 1993.25,
      );
    });

    test('bulanık fişte 0 yerine e', () {
      expectFuel(
        read('42, 500 LT X 46,9e\nTOPKDV *332, 21\nTOPLAM "1.993, 25'),
        liters: 42.5,
        price: 46.9,
        total: 1993.25,
      );
    });

    test('e-fatura', () {
      expectFuel(
        read(
          'E-ARŞİV FATURA\nMİKTAR 50,00 LT\nBİRİM FİYAT 39,00 TL\n'
          'KDV (%20) 390,0O TL\nÖDENECEK TUTAR 2.340, 00 TL',
        ),
        liters: 50,
        price: 46.8,
        total: 2340,
      );
    });
  });

  // Düz fişteki konumları verilen açıyla döndürür
  OcrLine line(String text, double x, double y, double width, double angle) {
    const double h = 30;
    final double c = math.cos(angle);
    final double s = math.sin(angle);
    final double cx = (x + width / 2) * c - (y + h / 2) * s;
    final double cy = (x + width / 2) * s + (y + h / 2) * c;
    final double halfW = (width * c.abs() + h * s.abs()) / 2;
    final double halfH = (width * s.abs() + h * c.abs()) / 2;
    return OcrLine(
      text: text,
      left: cx - halfW,
      right: cx + halfW,
      top: cy - halfH,
      bottom: cy + halfH,
      angle: angle,
      length: width,
      thickness: h,
    );
  }

  group('sütunlu fiş', () {
    for (final int degrees in <int>[0, 5, -9, 90, 180, 270]) {
      test('$degrees derece dönük', () {
        final double a = degrees * math.pi / 180;
        // Etiketler solda, değerler sağda; OCR önce sol sütunu verir
        expect(
          OdometerOcrParser.joinRows(<OcrLine>[
            line('MOTORİN', 100, 200, 140, a),
            line('TOPKDV', 100, 240, 120, a),
            line('TOPLAM', 100, 280, 130, a),
            line('42,500 LT X 46,90', 100, 160, 330, a),
            line('*1.993,25', 600, 200, 160, a),
            line('*332,21', 630, 240, 130, a),
            line('*1.993,25', 600, 280, 160, a),
          ]),
          '42,500 LT X 46,90\nMOTORİN *1.993,25\nTOPKDV *332,21\nTOPLAM *1.993,25',
        );
      });
    }

    test('boş liste', () {
      expect(OdometerOcrParser.joinRows(<OcrLine>[]), '');
    });
  });

  group('kişisel bilgi gizleme', () {
    List<String> hidden(List<String> lines, {double angle = 0}) {
      final List<OcrLine> all = <OcrLine>[
        for (int i = 0; i < lines.length; i++)
          line(lines[i], 100, 100 + i * 45, 400, angle),
      ];
      final Set<OcrLine> found = OdometerOcrParser.sensitiveLines(all);
      return <String>[
        for (final OcrLine l in all)
          if (found.contains(l)) l.text,
      ];
    }

    for (final String text in <String>[
      '5400 1234 5678 1923',
      '5400 **** **** 1923',
      'MASLAK V.D. 6460028512',
      'T.C. Kimlik No: 12345678901',
      '12345678901',
      'TEL 0212 555 44 33',
      'Kredi Kartı',
      'Temassız işlem',
    ]) {
      test('gizlenir: $text', () => expect(hidden(<String>[text]), [text]));
    }

    for (final String text in <String>[
      '42,500 LT X 46,90',
      'TOPLAM *1.993,25',
      'TARİH: 22.12.2026 08:15',
      'KM: 142.650',
      'OPET PETROLCÜLÜK A.Ş.',
    ]) {
      test('görünür kalır: $text', () => expect(hidden([text]), isEmpty));
    }

    for (final double angle in <double>[0, math.pi / 2]) {
      test('SAYIN altındaki ad ve adres gizlenir ($angle)', () {
        expect(
          hidden(<String>[
            'OPET',
            'SAYIN',
            'AYŞE YILMAZ',
            'ÇINAR SOK. 5',
            'MİKTAR 50,00 LT',
          ], angle: angle),
          <String>['SAYIN', 'AYŞE YILMAZ', 'ÇINAR SOK. 5'],
        );
      });
    }

    test('ad etiketle aynı satırdaysa yakıt satırı gizlenmez', () {
      expect(hidden(<String>['SAYIN AYŞE YILMAZ', '42,500 LT X 46,90']), [
        'SAYIN AYŞE YILMAZ',
      ]);
    });

    test('etiketin sağındaki ayrı numara da gizlenir', () {
      final OcrLine label = line('ONAY KODU', 100, 100, 150, 0);
      final OcrLine code = line('884120', 500, 100, 100, 0);
      expect(OdometerOcrParser.sensitiveLines(<OcrLine>[code, label]), {
        label,
        code,
      });
    });
  });
}
