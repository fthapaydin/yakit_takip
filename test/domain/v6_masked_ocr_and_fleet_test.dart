import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:yakit_takip/data/services/secure_receipt_image_processor.dart';
import 'package:yakit_takip/domain/services/odometer_ocr_parser.dart';

void main() {
  group('V6 Bozuk Fiş & E-Arşiv Fatura OCR Kurtarma Matematiği', () {
    test(
      'Bozuk/silik termal fişte toplam satırı okunamasa veya hatalı olsa bile Litre × Birim Fiyat çarpımıyla kesin tutarı hesaplar',
      () {
        const String damagedThermalReceipt = '''
OPET PETROLCÜLÜK A.Ş.
TARİH: 22.12.2026  SAAT: 08:15
MOTORİN ULTRAFORCE
42,500 LT X 46,90
TOPLAM : *1.0?3,25
KREDİ KARTI : 5400 **** **** 1923
ONAY KODU : 884120
''';

        final ReceiptFuelSuggestion res =
            OdometerOcrParser.extractReceiptSuggestion(damagedThermalReceipt);

        expect(res.stationBrand, 'Opet');
        expect(res.liters, 42.50);
        expect(res.unitPrice, 46.90);
        // 42.50 * 46.90 = 1993.25 ₺ (bozuk *1.0?3,25 yerine çarpım sonucu!)
        expect(res.totalCost, 1993.25);
        expect(res.wasTotalComputedByMultiplication, isTrue);
      },
    );

    test(
      'E-Arşiv faturada KDV hariç birim fiyat ve %20 KDV yer aldığında pompa birim fiyatını ve toplamı tutarlı çıkarır',
      () {
        const String eArchiveInvoice = '''
SHELL & TURCAS PETROL A.Ş.
E-ARŞİV FATURA
FATURA NO: GIB2026000014829
SAYIN: PROTEK LOJİSTİK A.Ş.
VKN: 7320918273
MİKTAR: 50,00 LT
BİRİM FİYAT: 39,00 TL
KDV (%20): 390,00 TL
ÖDENECEK TUTAR: 2.340,00 TL
''';

        final ReceiptFuelSuggestion res =
            OdometerOcrParser.extractReceiptSuggestion(eArchiveInvoice);

        expect(res.isInvoice, isTrue);
        expect(res.stationBrand, 'Shell');
        expect(res.liters, 50.0);
        expect(res.unitPrice, 46.80); // 39.00 * 1.20 KDV dahil
        expect(res.totalCost, 2340.00);
      },
    );

    test(
      'Fiyat TL X Litre LT ters sıralı pompa satırında ve O->0 termal karakter bozulmasında doğru çarpar',
      () {
        const String reversedDamagedReceipt = '''
PETROL OFİSİ
47,1O TL X 3O,00 LT
TOPLAM: ###
''';

        final ReceiptFuelSuggestion res =
            OdometerOcrParser.extractReceiptSuggestion(reversedDamagedReceipt);

        expect(res.stationBrand, 'Petrol Ofisi');
        expect(res.unitPrice, 47.10);
        expect(res.liters, 30.00);
        expect(res.totalCost, 1413.00);
        expect(res.wasTotalComputedByMultiplication, isTrue);
      },
    );
  });

  group('V6 Fiş Odaklama, Dış Alan Blurlama ve PII Maskeleme', () {
    test(
      'buildPrivacyMaskPlan sadece fiş gövdesini odaklar ve Kredi Kartı / VKN / Adres bloklarını blurlama listesine alır',
      () {
        const List<OcrTextBlockInfo> blocks = <OcrTextBlockInfo>[
          OcrTextBlockInfo(
            text: 'OPET İSTASYON',
            box: OcrNormalizedBox(left: 0.22, top: 0.18, right: 0.78, bottom: 0.24),
          ),
          OcrTextBlockInfo(
            text: '40,00 LT X 46,50 = 1.860,00',
            box: OcrNormalizedBox(left: 0.22, top: 0.36, right: 0.78, bottom: 0.44),
          ),
          OcrTextBlockInfo(
            text: 'KREDİ KARTI 4543 **** **** 9012 ONAY KODU 129384',
            box: OcrNormalizedBox(left: 0.22, top: 0.62, right: 0.78, bottom: 0.70),
          ),
          OcrTextBlockInfo(
            text: 'VKN: 1234567890 VERGİ DAİRESİ: MASLAK',
            box: OcrNormalizedBox(left: 0.22, top: 0.73, right: 0.78, bottom: 0.80),
          ),
        ];

        final ReceiptMaskPlan plan =
            OdometerOcrParser.buildPrivacyMaskPlan(blocks);

        // Sadece fiş alanı (kenar boşluklarıyla birlikte) odaklanır, dış masa/araç içi dışarıda kalır
        expect(plan.focusRegion.left, closeTo(0.175, 0.01));
        expect(plan.focusRegion.right, closeTo(0.825, 0.01));
        expect(plan.redactBoxes.length, 2);
      },
    );

    test(
      'SecureReceiptImageProcessor dış alanı karartıp blurlar, fiş gövdesini korur ve kart/VKN satırlarını maskeler',
      () {
        // Tamamen beyaz (245,245,245) sentetik 400x600 fotoğraf oluştur
        final img.Image canvas = img.Image(width: 400, height: 600);
        img.fill(canvas, color: img.ColorRgb8(245, 245, 245));

        final Uint8List rawPng = Uint8List.fromList(img.encodePng(canvas));

        const ReceiptMaskPlan plan = ReceiptMaskPlan(
          focusRegion: OcrNormalizedBox(
            left: 0.25,
            top: 0.20,
            right: 0.75,
            bottom: 0.80,
          ),
          redactBoxes: <OcrNormalizedBox>[
            OcrNormalizedBox(
              left: 0.30,
              top: 0.60,
              right: 0.70,
              bottom: 0.70,
            ),
          ],
        );

        final MaskedImageOutput out = SecureReceiptImageProcessor.processSync(
          sourceBytes: rawPng,
          plan: plan,
        );

        expect(out.redactedBlockCount, 1);
        expect(out.jpegBytes.isNotEmpty, isTrue);

        final img.Image? decoded = img.decodeJpg(out.jpegBytes);
        expect(decoded, isNotNull);

        // 1) Fiş dışı sol üst köşe (x: 20, y: 20) %54 karartılmış olmalı (< 140 parlaklık)
        final img.Pixel outsidePixel = decoded!.getPixel(20, 20);
        expect(outsidePixel.r, lessThan(140));

        // 2) Fiş içi temiz yakıt satırı bölgesi (x: 200, y: 200) net ve açık kalmalı (> 220 parlaklık)
        final img.Pixel receiptBodyPixel = decoded.getPixel(200, 200);
        expect(receiptBodyPixel.r, greaterThan(220));

        // 3) Fiş içi kredi kartı / VKN maskeli bölge (x: 200, y: 390) koyu blurlu maskelenmiş olmalı (< 120 parlaklık)
        final img.Pixel redactedPiiPixel = decoded.getPixel(200, 390);
        expect(redactedPiiPixel.r, lessThan(120));
      },
    );
  });
}
