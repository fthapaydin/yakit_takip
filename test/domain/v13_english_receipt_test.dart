import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/domain/services/odometer_ocr_parser.dart';

ReceiptFuelSuggestion read(String text) =>
    OdometerOcrParser.extractReceiptSuggestion(text);

void expectFuel(
  String text, {
  double? liters,
  double? price,
  double? total,
  ReceiptCurrency? currency,
}) {
  final ReceiptFuelSuggestion r = read(text);
  expect(
    (r.liters, r.unitPrice, r.totalCost, r.foreignCurrency),
    (liters, price, total, currency),
    reason: 'litre, birim fiyat, tutar, para birimi',
  );
}

List<int> kms(String text) =>
    OdometerOcrParser.extractCandidates(text)
        .map((OdometerCandidate c) => c.kilometer)
        .toList();

Set<String> hidden(List<String> lines) {
  final List<OcrLine> all = <OcrLine>[
    for (int i = 0; i < lines.length; i++)
      OcrLine(
        text: lines[i],
        left: 100,
        right: 600,
        top: 100 + i * 45,
        bottom: 130 + i * 45,
      ),
  ];
  return OdometerOcrParser.sensitiveLines(all)
      .map((OcrLine l) => l.text)
      .toSet();
}

void main() {
  group('₺ ile İngilizce fiş', () {
    test('binlik virgül, ondalık nokta', () {
      expectFuel(
        'OPET\nDIESEL\n42.500 L X 46.90\nSUBTOTAL 1,661.04\n'
        'VAT 20% 332.21\nTOTAL TL 1,993.25\nCARD 1,993.25',
        liters: 42.5,
        price: 46.9,
        total: 1993.25,
      );
    });

    test('etiketli satırlar ve indirim', () {
      expectFuel(
        'SHELL\nQUANTITY: 35.20 LITRES\nUNIT PRICE: 47.10 TL\n'
        'SUB TOTAL 1,657.92\nDISCOUNT -50.00\nTOTAL VAT 267.99\n'
        'GRAND TOTAL 1,607.92\nODOMETER: 142,650',
        liters: 35.2,
        price: 47.1,
        total: 1607.92,
      );
      expect(kms('TOTAL 1,607.92\nVAT 267.99\nODOMETER: 142,650'), <int>[
        142650,
      ]);
    });

    test('fatura: KDV hariç birim fiyat', () {
      expectFuel(
        'INVOICE NO 14829\nQUANTITY 50.00 L\nUNIT PRICE 39.00 TL\n'
        'VAT (20%) 390.00 TL\nAMOUNT DUE 2,340.00 TL',
        liters: 50,
        price: 46.8,
        total: 2340,
      );
    });
  });

  group('İngiltere', () {
    test('peni ile pompa fiyatı', () {
      expectFuel(
        'SHELL LONDON ROAD\nVAT NO: GB 123 4567 89\nUNLEADED\n'
        '42.50 L @ 146.9p/L\nTOTAL £62.43\nINCL. VAT @20% £10.41\n'
        'VISA ************1923',
        liters: 42.5,
        price: 1.47,
        total: 62.43,
        currency: ReceiptCurrency.pound,
      );
    });

    test('PPL etiketi', () {
      expectFuel(
        'ESSO\nLITRES 30.00\nPPL 151.9\nTOTAL DUE £45.57',
        liters: 30,
        price: 1.52,
        total: 45.57,
        currency: ReceiptCurrency.pound,
      );
    });

    test('para üstü ve alınan nakit tutar sanılmaz', () {
      expectFuel(
        '20.00 L @ £1.50/L\nTOTAL £30.00\nCASH TENDERED £50.00\n'
        'CHANGE DUE £20.00',
        liters: 20,
        price: 1.5,
        total: 30,
        currency: ReceiptCurrency.pound,
      );
    });
  });

  group('ABD', () {
    test('galon litreye çevrilir', () {
      final ReceiptFuelSuggestion r = read(
        'CHEVRON\nPUMP 5 REGULAR\nGALLONS 12.345\nPRICE/GAL \$3.459\n'
        'FUEL TOTAL \$42.70\nTOTAL \$42.70',
      );
      expect(r.gallons, 12.345);
      expect(r.liters, 46.73);
      expect(r.unitPrice, 0.91);
      expect(r.totalCost, 42.7);
      expect(r.foreignCurrency, ReceiptCurrency.dollar);
      expect(r.isInconsistent, isFalse);
      expect(r.stationBrand, 'Chevron');
    });

    test('tek satır ve okunamayan dolar işareti', () {
      final ReceiptFuelSuggestion r = read(
        '10.000 GAL @ 3.50/GAL\nTOTAL 35.00',
      );
      expect(r.liters, 37.85);
      expect(r.totalCost, 35);
      expect(r.foreignCurrency, ReceiptCurrency.dollar);
    });
  });

  test('avro', () {
    expectFuel(
      'TEXACO DUBLIN\n40.00 L x 1.759 EUR/L\nVAT €13.16\nTOTAL €70.36',
      liters: 40,
      price: 1.76,
      total: 70.36,
      currency: ReceiptCurrency.euro,
    );
  });

  group('bozuk fiş', () {
    test('toplam yırtık: hesaplanır ve işaretlenir', () {
      final ReceiptFuelSuggestion r = read('SHELL\n42.50 L @ £1.469/L\nVAT');
      expect(r.totalCost, 62.43);
      expect(r.wasTotalComputedByMultiplication, isTrue);
    });

    test('tutmayan değerler işaretlenir', () {
      expect(read('12.50 L @ £1.469/L\nTOTAL £62.43').isInconsistent, isTrue);
    });

    test('litre lekeli: fiyat ve tutardan bulunur (ML Kit çıktısı)', () {
      expectFuel(
        'SHELL LONDON ROAD\nVAT N0: GB 123 4567 89\nPUMP 4 UNLEADED\n'
        '42. 146.9p/L\nFUEL £62.43\nTOTAL £62.43\nINCL. VAT @20% £10.41',
        liters: 42.5,
        price: 1.47,
        total: 62.43,
        currency: ReceiptCurrency.pound,
      );
    });

    test('okunamayan rakam uydurulmaz', () {
      expect(read('4?.50 L\nTOTAL £6?.43').hasAny, isFalse);
    });

    test('0/O ve 5/S karışması', () {
      expectFuel(
        'DIESEL\n42.S0 L @ £1.469/L\nVAT £10.41\nT0TAL\nTOTAL £62.43',
        liters: 42.5,
        price: 1.47,
        total: 62.43,
        currency: ReceiptCurrency.pound,
      );
    });

    test('yakıt fişi olmayan metin', () {
      expect(read('THANK YOU\nHAVE A NICE DAY').hasAny, isFalse);
      expect(read('').hasAny, isFalse);
    });
  });

  test('Türkçe fişte £ okunan ₺ yabancı para sayılmaz', () {
    expectFuel(
      '42,500 LT X 46,90\nTOPKDV £332,21\nTOPLAM £1.993,25',
      liters: 42.5,
      price: 46.9,
      total: 1993.25,
    );
  });

  group('kilometre', () {
    test('mil kilometreye çevrilir', () {
      expect(kms('TOTAL \$42.70\nTAX \$1.10\nODOMETER 45,210 MI'), <int>[
        72758,
      ]);
    });

    test('mil gösteren kadran', () {
      expect(kms('45210 mi\nTRIP 124.3'), <int>[72758]);
      expect(kms('45210 km\nTRIP 124.3'), <int>[45210]);
    });

    test('tutar ve fiş no kilometre sanılmaz', () {
      expect(
        kms('RECEIPT 004512\nTOTAL £1,062.43\nVAT £177.07\nPUMP 4'),
        isEmpty,
      );
    });
  });

  group('istasyon', () {
    test('TOTAL satırı marka sanılmaz', () {
      expect(read('PUMP 4\nTOTAL\n£62.43').stationBrand, isNull);
      expect(read('TOTAL\nLONDON ROAD\n40.00 L').stationBrand, 'TotalEnergies');
    });
  });

  test('kişisel bilgiler gizlenir, yakıt satırları kalır', () {
    expect(
      hidden(<String>[
        'CUSTOMER COPY',
        'SHELL LONDON ROAD',
        'VAT NO: GB 123 4567 89',
        'TEL 020 7946 0958',
        'VAT N0: GB 123',
        '(555) 123-4567',
        '42.50 L @ 146.9p/L',
        'TOTAL £62.43',
        'VISA DEBIT',
        'XXXX XXXX XXXX 1923',
        'AUTH CODE 884120',
        'BILL TO',
        'JANE SMITH',
        '5 HIGH STREET',
        'THANK YOU',
      ]),
      <String>{
        'VAT NO: GB 123 4567 89',
        'TEL 020 7946 0958',
        'VAT N0: GB 123',
        '(555) 123-4567',
        'VISA DEBIT',
        'XXXX XXXX XXXX 1923',
        'AUTH CODE 884120',
        'BILL TO',
        'JANE SMITH',
        '5 HIGH STREET',
      },
    );
  });
}
