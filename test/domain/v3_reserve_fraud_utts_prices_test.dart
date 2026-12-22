import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/domain/services/nearby_fuel_price_engine.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/data/services/regional_fuel_prices_service.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/services/fuel_analysis_engine.dart';

void main() {
  group('V3 Özgün Algoritmalar ve Güvenlik Testleri', () {
    test(
        'Yakıt Işığı Yandı -> Yakıt Işığı Yandı (Yedek Depo) algoritması depoyu hiç fullemeden tüketimi kesin hesaplar',
        () {
      // Kullanıcı depoyu hiç fullemiyor:
      // 1. Işık yandı (100.000 km): 20,00 L koydu
      // 2. Arada ışık yanmadan (100.200 km): 12,00 L ekledi (toplam yakılacak: 32,00 L)
      // 3. Tekrar ışık yandı (100.500 km -> 500 km yapıldı!): Bu sırada pompada ister 10 L ister 40 L alsın,
      //    iki ışık arası tam 32,00 L yakılmıştır -> 32 / 500 * 100 = 6,40 L/100 km!
      final List<FuelEntry> entries = <FuelEntry>[
        FuelEntry(
          id: 'e1',
          vehicleId: 'v1',
          ownerId: 'u1',
          odometerKm: 100000,
          liters: 20.0,
          pricePerLiter: 46.0,
          totalCost: 920.0,
          isFullTank: false,
          isReserveLightOn: true,
          recordedAt: DateTime(2026, 12, 1, 9),
          createdAt: DateTime(2026, 12, 1, 9),
        ),
        FuelEntry(
          id: 'e2',
          vehicleId: 'v1',
          ownerId: 'u1',
          odometerKm: 100200,
          liters: 12.0,
          pricePerLiter: 46.0,
          totalCost: 552.0,
          isFullTank: false,
          isReserveLightOn: false,
          recordedAt: DateTime(2026, 12, 5, 9),
          createdAt: DateTime(2026, 12, 5, 9),
        ),
        FuelEntry(
          id: 'e3',
          vehicleId: 'v1',
          ownerId: 'u1',
          odometerKm: 100500,
          liters: 15.0,
          pricePerLiter: 47.0,
          totalCost: 705.0,
          isFullTank: false,
          isReserveLightOn: true,
          recordedAt: DateTime(2026, 12, 10, 9),
          createdAt: DateTime(2026, 12, 10, 9),
        ),
      ];

      final List<AnalyzedFuelEntry> analyzed =
          FuelAnalysisEngine.analyzeEntries(entries);
      final AnalyzedFuelEntry checkpoint = analyzed.last;
      expect(checkpoint.isReserveToReserveCalc, isTrue);
      expect(checkpoint.consumptionPer100Km, closeTo(6.40, 0.01));
    });

    test(
        'Suistimal & Anomali Dedektörü: Eski fotoğrafı, depo aşımını ve tüketim sıçramasını yakalar; UTTS %20 KDV ayrıştırır',
        () {
      final List<FuelEntry> entries = <FuelEntry>[
        FuelEntry(
          id: 'a1',
          vehicleId: 'v1',
          ownerId: 'u1',
          odometerKm: 50000,
          liters: 40.0,
          pricePerLiter: 45.0,
          totalCost: 1800.0,
          isFullTank: true,
          isUttsVerified: true,
          drivingCondition: DrivingCondition.highway,
          recordedAt: DateTime(2026, 11, 1),
          createdAt: DateTime(2026, 11, 1),
        ),
        FuelEntry(
          id: 'a2',
          vehicleId: 'v1',
          ownerId: 'u1',
          odometerKm: 50650, // 650 km -> ~6.15 L/100km
          liters: 40.0,
          pricePerLiter: 45.0,
          totalCost: 1800.0,
          isFullTank: true,
          isUttsVerified: true,
          drivingCondition: DrivingCondition.highway,
          recordedAt: DateTime(2026, 11, 10),
          createdAt: DateTime(2026, 11, 10),
        ),
        FuelEntry(
          id: 'a3',
          vehicleId: 'v1',
          ownerId: 'u1',
          odometerKm: 51250, // 600 km -> 6.50 L/100km
          liters: 39.0,
          pricePerLiter: 46.0,
          totalCost: 1794.0,
          isFullTank: true,
          drivingCondition: DrivingCondition.city,
          recordedAt: DateTime(2026, 11, 20),
          createdAt: DateTime(2026, 11, 20),
        ),
        // Şüpheli kayıt: 10 gün eski fotoğraf + 55L depoya 64L yakıt + 500 km'de 12.8 L/100km sıçrama!
        FuelEntry(
          id: 'a4',
          vehicleId: 'v1',
          ownerId: 'u1',
          odometerKm: 51750,
          liters: 64.0,
          pricePerLiter: 46.0,
          totalCost: 2944.0,
          isFullTank: true,
          imageCapturedAt: DateTime(2026, 11, 20),
          recordedAt: DateTime(2026, 11, 30),
          createdAt: DateTime(2026, 11, 30),
        ),
      ];

      final List<AnalyzedFuelEntry> analyzed =
          FuelAnalysisEngine.analyzeEntries(
        entries,
        vehicleTankCapacityLiters: 55.0,
      );

      final List<String> codes =
          analyzed.last.anomalies.map((FuelAnomalyFlag f) => f.code).toList();
      expect(codes, contains('stale_photo'));
      expect(codes, contains('tank_overflow'));
      expect(codes, contains('consumption_spike'));

      final VehicleFuelSummary summary = FuelAnalysisEngine.summarize(
        entries,
        vehicleTankCapacityLiters: 55.0,
      );
      // İlk 2 kayıt UTTS onaylı: 1800 + 1800 = 3600 TL -> Matrah 3000 TL, %20 KDV 600 TL
      expect(summary.uttsVerifiedCost, closeTo(3600.0, 0.01));
      expect(summary.uttsNetTaxBase, closeTo(3000.0, 0.01));
      expect(summary.uttsDeductibleVat, closeTo(600.0, 0.01));
      expect(summary.anomalyCount, greaterThanOrEqualTo(3));
    });

    test('Bölgesel Yakıt Fiyat Servisi canlı kaynak yoksa uydurma fiyat üretmez (V7)',
        () async {
      final RegionalFuelPricesService svc = RegionalFuelPricesService(
        vault: InMemorySessionVault(),
        config: const AppConfig(),
      );
      final ProvincePriceFeed feed = await svc.fetchProvincePrices('Ankara');
      expect(feed.available, isFalse);
      expect(feed.prices, isEmpty);
      expect(feed.provinceSlug, 'ankara');
    });
  });
}
