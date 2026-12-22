import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/data/services/regional_fuel_prices_service.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/services/nearby_fuel_price_engine.dart';

FuelEntry _receipt({
  required String station,
  required double price,
  required DateTime at,
  String? subType,
}) {
  return FuelEntry(
    id: '$station-$price',
    vehicleId: 'v1',
    ownerId: 'u1',
    odometerKm: 1000,
    liters: 40,
    pricePerLiter: price,
    totalCost: 40 * price,
    isFullTank: true,
    recordedAt: at,
    createdAt: at,
    stationName: station,
    fuelSubType: subType,
  );
}

const FuelStation _shell = FuelStation(
  id: 's1',
  name: 'Shell Kızılay',
  brand: 'Shell',
  brandKey: 'shell',
  lat: 39.92,
  lng: 32.85,
  distanceKm: 0.8,
);
const FuelStation _po = FuelStation(
  id: 's2',
  name: 'PO Çankaya',
  brand: 'Petrol Ofisi',
  brandKey: 'petrolofisi',
  lat: 39.90,
  lng: 32.86,
  distanceKm: 2.4,
);
const FuelStation _opet = FuelStation(
  id: 's3',
  name: 'Opet Ulus',
  brand: 'Opet',
  brandKey: 'opet',
  lat: 39.94,
  lng: 32.85,
  distanceKm: 1.6,
);
const FuelStation _unbranded = FuelStation(
  id: 's4',
  name: 'Akaryakıt İstasyonu',
  lat: 39.93,
  lng: 32.84,
  distanceKm: 0.3,
);

final ProvincePriceFeed _feed = ProvincePriceFeed(
  provinceSlug: 'ankara',
  available: true,
  sourceLabel: 'test',
  asOf: DateTime(2026, 12, 22, 8),
  prices: const <DistributorPrice>[
    DistributorPrice(
      brand: 'Shell',
      brandKey: 'shell',
      diesel: 54.10,
      gasoline: 52.90,
    ),
    DistributorPrice(
      brand: 'Petrol Ofisi',
      brandKey: 'petrolofisi',
      diesel: 53.70,
      gasoline: 52.60,
    ),
    DistributorPrice(brand: 'Opet', brandKey: 'opet', diesel: 53.95),
  ],
);

void main() {
  final DateTime now = DateTime(2026, 12, 22, 12);

  group('V7 Marka/il normalizasyonu (backend ile birebir)', () {
    test('dağıtıcı adları ortak anahtara iner', () {
      expect(
        NearbyFuelPriceEngine.normalizeBrandKey('Petrol Ofisi A.Ş.'),
        'petrolofisi',
      );
      expect(NearbyFuelPriceEngine.normalizeBrandKey('PO'), 'petrolofisi');
      expect(
        NearbyFuelPriceEngine.normalizeBrandKey('Türkiye Petrolleri'),
        'turkiyepetrolleri',
      );
      expect(
        NearbyFuelPriceEngine.normalizeBrandKey('Shell & Turcas'),
        'shell',
      );
      expect(NearbyFuelPriceEngine.normalizeBrandKey('  '), isNull);
    });

    test('il adları CollectAPI slug\'ına çevrilir ve 81 il tanımlıdır', () {
      expect(NearbyFuelPriceEngine.toProvinceSlug('Şanlıurfa'), 'sanliurfa');
      expect(NearbyFuelPriceEngine.toProvinceSlug('İstanbul'), 'istanbul');
      expect(NearbyFuelPriceEngine.toProvinceSlug('Iğdır'), 'igdir');
      expect(NearbyFuelPriceEngine.toProvinceSlug('Afyonkarahisar'), 'afyon');
      expect(kTurkishProvinces.length, 81);
      expect(
        kTurkishProvinces
            .map(NearbyFuelPriceEngine.toProvinceSlug)
            .toSet()
            .length,
        81,
      );
    });

    test('mesafe ve Türkiye sınırı', () {
      final double d = NearbyFuelPriceEngine.haversineKm(
        41.0082,
        28.9784,
        39.9334,
        32.8597,
      );
      expect(d, closeTo(350, 10)); // İstanbul–Ankara kuş uçuşu ~350 km
      expect(NearbyFuelPriceEngine.isInsideTurkey(39.9, 32.8), isTrue);
      expect(NearbyFuelPriceEngine.isInsideTurkey(48.85, 2.35), isFalse);
    });
  });

  group('V7 Yakınımdaki istasyon sıralaması', () {
    test(
      'en ucuz önce; fiyatı bilinmeyen en sona; aynı fiyatta yakın olan önce',
      () {
        final List<StationPriceQuote> q = NearbyFuelPriceEngine.rank(
          stations: const <FuelStation>[_shell, _po, _opet, _unbranded],
          feed: _feed,
          product: FuelProduct.diesel,
          now: now,
        );
        expect(q.map((StationPriceQuote e) => e.station.id), <String>[
          's2',
          's3',
          's1',
          's4',
        ]);
        expect(q.first.source, PriceSource.distributorList);
        expect(q.last.source, PriceSource.unknown);
        expect(q.last.unitPrice, isNull);
      },
    );

    test('taze kullanıcı fişi dağıtıcı fiyatını geçersiz kılar, 72 saatten eskisi kılmaz', () {
      final List<StationPriceQuote> q = NearbyFuelPriceEngine.rank(
        stations: const <FuelStation>[_shell, _po],
        feed: _feed,
        product: FuelProduct.diesel,
        userVehicleFuelCode: 'diesel',
        userEntries: <FuelEntry>[
          _receipt(
            station: 'Shell Kızılay',
            price: 53.10,
            at: now.subtract(const Duration(hours: 5)),
          ),
          _receipt(
            station: 'Petrol Ofisi',
            price: 50.00,
            at: now.subtract(const Duration(days: 5)),
          ),
        ],
        now: now,
      );
      expect(q.first.station.id, 's1');
      expect(q.first.source, PriceSource.userReceipt);
      expect(q.first.unitPrice, 53.10);
      expect(
        q[1].source,
        PriceSource.distributorList,
        reason: '5 günlük fiş bayattır',
      );
    });

    test('çift yakıtta benzin fişi LPG fiyatı olarak gösterilmez', () {
      final List<StationPriceQuote> q = NearbyFuelPriceEngine.rank(
        stations: const <FuelStation>[_shell],
        feed: const ProvincePriceFeed.unavailable('ankara', 'yok'),
        product: FuelProduct.lpg,
        userVehicleFuelCode: 'lpg_gasoline',
        userEntries: <FuelEntry>[
          _receipt(station: 'Shell', price: 52.9, at: now, subType: 'gasoline'),
        ],
        now: now,
      );
      expect(q.single.source, PriceSource.unknown);
    });

    test('canlı kaynak yoksa uydurma fiyat yok; En Yakın sıralaması mesafeye göredir', () {
      final List<StationPriceQuote> q = NearbyFuelPriceEngine.rank(
        stations: const <FuelStation>[_shell, _po, _opet, _unbranded],
        feed: const ProvincePriceFeed.unavailable('ankara', 'yok'),
        product: FuelProduct.diesel,
        sort: NearbySort.nearest,
        now: now,
      );
      expect(q.every((StationPriceQuote e) => e.unitPrice == null), isTrue);
      expect(q.map((StationPriceQuote e) => e.station.id), <String>[
        's4',
        's1',
        's3',
        's2',
      ]);
      expect(NearbyFuelPriceEngine.fullTankSpread(q, 50), 0);
    });

    test('bir depo fiyat farkı', () {
      final List<StationPriceQuote> q = NearbyFuelPriceEngine.rank(
        stations: const <FuelStation>[_shell, _po],
        feed: _feed,
        product: FuelProduct.diesel,
        now: now,
      );
      expect(
        NearbyFuelPriceEngine.fullTankSpread(q, 50),
        closeTo((54.10 - 53.70) * 50, 0.001),
      );
    });
  });

  group('V7 Veri servisi (sahte HTTP)', () {
    test('Overpass yanıtı ayrıştırılır, kesin konum yerine ~1 km ızgara gönderilir', () async {
      String? sentBody;
      final MockClient client = MockClient((http.Request req) async {
        sentBody = req.body;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode(<String, Object?>{
              'elements': <Object?>[
                <String, Object?>{
                  'type': 'node',
                  'id': 1,
                  'lat': 39.9212,
                  'lon': 32.8541,
                  'tags': <String, Object?>{
                    'amenity': 'fuel',
                    'brand': 'Petrol Ofisi',
                    'name': 'PO Kızılay',
                  },
                },
                <String, Object?>{
                  'type': 'way',
                  'id': 2,
                  'center': <String, Object?>{'lat': 39.95, 'lon': 32.90},
                  'tags': <String, Object?>{
                    'amenity': 'fuel',
                    'brand': 'Shell',
                  },
                },
              ],
            }),
          ),
          200,
        );
      });
      final RegionalFuelPricesService svc = RegionalFuelPricesService(
        vault: InMemorySessionVault(),
        config: const AppConfig(),
        httpClient: client,
      );
      final NearbyStationsResult r = await svc.fetchNearbyStations(
        lat: 39.92345,
        lng: 32.85678,
        radiusKm: 5,
      );

      expect(r.stations.length, 2);
      expect(r.stations.first.brandKey, 'petrolofisi');
      expect(r.stations.first.distanceKm, lessThan(r.stations.last.distanceKm));
      expect(r.attribution, contains('OpenStreetMap'));
      final String decoded = Uri.decodeQueryComponent(sentBody!);
      expect(decoded, contains('39.92,32.86'));
      expect(decoded, isNot(contains('39.92345')));
    });

    test('Türkiye dışı konum reddedilir', () async {
      final RegionalFuelPricesService svc = RegionalFuelPricesService(
        vault: InMemorySessionVault(),
        config: const AppConfig(),
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );
      expect(
        () => svc.fetchNearbyStations(lat: 48.85, lng: 2.35),
        throwsA(isA<FuelDataUnavailableException>()),
      );
    });

    test('CollectAPI anahtarı varsa 3 ürün marka bazında birleşir', () async {
      final InMemorySessionVault vault = InMemorySessionVault();
      final MockClient client = MockClient((http.Request req) async {
        final String path = req.url.path;
        final List<Map<String, Object?>> result =
            path.endsWith('turkeyGasoline')
            ? <Map<String, Object?>>[
                <String, Object?>{'marka': 'Opet', 'benzin': '52,10'},
              ]
            : path.endsWith('turkeyDiesel')
            ? <Map<String, Object?>>[
                <String, Object?>{'marka': 'Opet', 'dizel': 53.4},
              ]
            : <Map<String, Object?>>[
                <String, Object?>{'marka': 'Opet', 'lpg': '26,05'},
              ];
        expect(req.headers['authorization'], 'apikey KEY');
        return http.Response.bytes(
          utf8.encode(jsonEncode(<String, Object?>{'result': result})),
          200,
        );
      });
      final RegionalFuelPricesService svc = RegionalFuelPricesService(
        vault: vault,
        config: const AppConfig(),
        httpClient: client,
      );
      await svc.saveCollectApiKey('KEY');
      expect(await svc.hasSavedCollectApiKey(), isTrue);

      final ProvincePriceFeed feed = await svc.fetchProvincePrices('Ankara');
      expect(feed.available, isTrue);
      final DistributorPrice opet = feed.forBrand('opet')!;
      expect(
        <double?>[opet.gasoline, opet.diesel, opet.lpg],
        <double?>[52.10, 53.4, 26.05],
      );
    });
  });

  group('V7 Güvenlik sertleştirmesi', () {
    test(
      'uzak sunucu adresi HTTPS olmalı (yalnızca yerel/emülatör için HTTP)',
      () {
        expect(
          AppConfig.validateApiBaseUrl('https://api.ornek.com/api/v1'),
          isNull,
        );
        expect(
          AppConfig.validateApiBaseUrl('http://10.0.2.2:4000/api/v1'),
          isNull,
        );
        expect(
          AppConfig.validateApiBaseUrl('http://api.ornek.com/api/v1'),
          isNotNull,
        );
        expect(AppConfig.validateApiBaseUrl('api.ornek.com'), isNotNull);
        expect(AppConfig.validateApiBaseUrl(''), isNotNull);
      },
    );
  });
}
