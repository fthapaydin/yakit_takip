import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/data/datasources/local/app_database.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/data/repositories/hybrid_auth_repository.dart';
import 'package:yakit_takip/data/repositories/hybrid_fleet_repository.dart';
import 'package:yakit_takip/data/services/secure_receipt_image_processor.dart';
import 'package:yakit_takip/domain/entities/app_user.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/fleet_overview.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/odometer_ocr_parser.dart';

void main() {
  sqfliteFfiInit();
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

  group('V6 Tek Sorgulu Çoklu Araç & Filo Takip Motoru (getFleetOverview)', () {
    test(
      'Birden fazla aracın son kadranını, aradaki mesafesini, L/100 tüketimini, giderlerini ve uyarılarını tek sorguda toplar',
      () async {
        final AppDatabase db = AppDatabase(
          factory: databaseFactoryFfi,
          customPath: inMemoryDatabasePath,
        );
        final InMemorySessionVault vault = InMemorySessionVault();
        const AppConfig cfg = AppConfig(mode: DataBackendMode.localSecure);

        final HybridAuthRepository authRepo = HybridAuthRepository(
          database: db,
          sessionVault: vault,
          config: cfg,
          pbkdf2Iterations: 1000,
        );
        final HybridFleetRepository fleetRepo = HybridFleetRepository(
          database: db,
          sessionVault: vault,
          config: cfg,
        );

        final AuthRegistrationOutcome auth = await authRepo.register(
          fullName: 'Filo Yöneticisi',
          email: 'filo@kontak.app',
          password: 'Kntk#9482Guvenli!',
        );

        final Driver driver1 = await fleetRepo.createDriver(
          ownerId: auth.user.id,
          fullName: 'Mehmet Kaptan',
        );

        // 1. Araç: Ford Transit
        final Vehicle v1 = await fleetRepo.createVehicle(
          ownerId: auth.user.id,
          name: 'Ford Transit 350L',
          plate: '34 FLO 101',
          fuelType: FuelType.diesel,
          initialKm: 80000,
        );

        // 2. Araç: Renault Megane
        final Vehicle v2 = await fleetRepo.createVehicle(
          ownerId: auth.user.id,
          name: 'Renault Megane 1.5 BlueDCi',
          plate: '06 FLO 202',
          fuelType: FuelType.diesel,
          initialKm: 45000,
        );

        // 3. Araç: Yeni eklenmiş henüz kayıtsız araç
        final Vehicle v3 = await fleetRepo.createVehicle(
          ownerId: auth.user.id,
          name: 'Fiat Doblo Cargo',
          plate: '35 FLO 303',
          fuelType: FuelType.diesel,
          initialKm: 12000,
        );

        // Transit yakıt kayıtları (80.000 -> 80.800 (+800 km, 72 L) -> 81.500 (+700 km, 63 L))
        await fleetRepo.addFuelEntry(
          ownerId: auth.user.id,
          vehicleId: v1.id,
          driverId: driver1.id,
          odometerKm: 80000,
          liters: 60.0,
          pricePerLiter: 45.0,
          totalCost: 2700.0,
          isFullTank: true,
          recordedAt: DateTime(2026, 12, 1, 8, 0),
        );
        await fleetRepo.addFuelEntry(
          ownerId: auth.user.id,
          vehicleId: v1.id,
          driverId: driver1.id,
          odometerKm: 80800,
          liters: 72.0,
          pricePerLiter: 46.0,
          totalCost: 3312.0,
          isFullTank: true,
          recordedAt: DateTime(2026, 12, 10, 8, 0),
        );
        await fleetRepo.addFuelEntry(
          ownerId: auth.user.id,
          vehicleId: v1.id,
          driverId: driver1.id,
          odometerKm: 81500,
          liters: 63.0,
          pricePerLiter: 47.0,
          totalCost: 2961.0,
          isFullTank: true,
          recordedAt: DateTime(2026, 12, 18, 8, 0),
        );

        // Transit bakım gideri + gecikmiş hatırlatıcı
        await fleetRepo.addExpense(
          ownerId: auth.user.id,
          vehicleId: v1.id,
          category: ExpenseCategory.maintenance,
          title: 'Periyodik Bakım',
          amount: 4500.0,
          recordedAt: DateTime(2026, 12, 12),
        );
        await fleetRepo.addReminder(
          ownerId: auth.user.id,
          vehicleId: v1.id,
          type: ReminderType.periodicService,
          title: 'Yağ Değişimi',
          targetKm: 81000, // 81.500 >= 81.000 olduğu için gecikmiş uyarı!
        );

        // Megane yakıt kayıtları (45.000 -> 46.000 (+1.000 km, 52 L))
        await fleetRepo.addFuelEntry(
          ownerId: auth.user.id,
          vehicleId: v2.id,
          odometerKm: 45000,
          liters: 45.0,
          pricePerLiter: 46.0,
          totalCost: 2070.0,
          isFullTank: true,
          recordedAt: DateTime(2026, 12, 5, 9, 0),
        );
        await fleetRepo.addFuelEntry(
          ownerId: auth.user.id,
          vehicleId: v2.id,
          odometerKm: 46000,
          liters: 52.0,
          pricePerLiter: 47.0,
          totalCost: 2444.0,
          isFullTank: true,
          recordedAt: DateTime(2026, 12, 20, 9, 0),
        );

        final FleetOverviewSummary overview =
            await fleetRepo.getFleetOverview(auth.user.id);

        expect(overview.vehicleCount, 3);
        expect(overview.totalEntries, 5);
        // Transit 1.500 km + Megane 1.000 km + Doblo 0 km = 2.500 km filo mesafesi
        expect(overview.totalFleetDistanceKm, 2500);
        expect(overview.vehiclesWithAlertsCount, 1);

        final VehicleFleetMetric m1 = overview.metricForVehicle(v1.id)!;
        expect(m1.latestOdometerKm, 81500);
        expect(m1.lastDistanceDeltaKm, 700);
        expect(m1.totalDistanceKm, 1500);
        // Başlangıç sonrası tüketilen: (72 + 63) = 135 L / 1500 km = 9.0 L/100 km
        expect(m1.averageConsumptionPer100Km, closeTo(9.0, 0.01));
        expect(m1.lastDriverName, 'Mehmet Kaptan');
        expect(m1.hasOverdueAlert, isTrue);
        expect(m1.grandTotalCost, closeTo(2700 + 3312 + 2961 + 4500, 0.01));

        final VehicleFleetMetric m2 = overview.metricForVehicle(v2.id)!;
        expect(m2.latestOdometerKm, 46000);
        expect(m2.lastDistanceDeltaKm, 1000);
        expect(m2.averageConsumptionPer100Km, closeTo(5.2, 0.01));
        expect(m2.hasOverdueAlert, isFalse);

        final VehicleFleetMetric m3 = overview.metricForVehicle(v3.id)!;
        expect(m3.entryCount, 0);
        expect(m3.latestOdometerKm, 12000);
        expect(m3.averageConsumptionPer100Km, isNull);

        await db.close();
      },
    );
  });
}
