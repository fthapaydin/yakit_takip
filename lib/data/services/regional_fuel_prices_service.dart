import 'dart:convert';
import 'package:http/http.dart' as http;

import '../../core/config/app_config.dart';
import '../../core/formatters/tr_formatters.dart';
import '../../domain/entities/fuel_entry.dart';
import '../datasources/local/secure_session_vault.dart';

class TurkishCityOption {
  const TurkishCityOption({
    required this.slug,
    required this.name,
    required this.logisticsOffsetTl,
  });

  final String slug;
  final String name;

  /// Rafineri / liman mesafesine göre ortalama bölgesel nakliye farkı (TL/L)
  final double logisticsOffsetTl;
}

class DistributorPriceQuote {
  const DistributorPriceQuote({
    required this.brandName,
    required this.gasolineTl,
    required this.dieselTl,
    required this.lpgTl,
    this.isUserObserved = false,
  });

  final String brandName;
  final double gasolineTl;
  final double dieselTl;
  final double lpgTl;
  final bool isUserObserved;

  double priceForCode(String fuelCode) {
    return switch (fuelCode) {
      'gasoline' || 'hybrid' => gasolineTl,
      'lpg' || 'lpg_gasoline' => lpgTl,
      _ => dieselTl,
    };
  }
}

class RegionalPriceFeedResult {
  const RegionalPriceFeedResult({
    required this.city,
    required this.sourceDescription,
    required this.isLiveApi,
    required this.quotes,
  });

  final TurkishCityOption city;
  final String sourceDescription;
  final bool isLiveApi;
  final List<DistributorPriceQuote> quotes;
}

/// Türkiye İl / Bölge Akaryakıt Fiyatları Servisi:
/// 1) Varsa CollectAPI anahtarı (Keychain/Keystore'da şifreli saklanır) veya
/// 2) Backend /api/v1/fuel-prices Proxy uç noktası üzerinden canlı fiyat çeker;
/// 3) Kullanıcının son girdiği gerçek istasyon fiş fiyatlarını listeye ekler;
/// 4) API anahtarı henüz girilmemişse il bazlı dağıtıcı makas referansını sunar.
class RegionalFuelPricesService {
  RegionalFuelPricesService({
    required this.vault,
    required this.config,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  static const String _collectApiKeyVaultKey = 'collect_api_fuel_key';

  final SessionVault vault;
  final AppConfig config;
  final http.Client _http;

  static const List<TurkishCityOption> supportedCities = <TurkishCityOption>[
    TurkishCityOption(
      slug: 'istanbul',
      name: 'İstanbul (Avrupa)',
      logisticsOffsetTl: 0.00,
    ),
    TurkishCityOption(
      slug: 'istanbul-anadolu',
      name: 'İstanbul (Anadolu)',
      logisticsOffsetTl: 0.11,
    ),
    TurkishCityOption(
      slug: 'kocaeli',
      name: 'Kocaeli',
      logisticsOffsetTl: -0.05,
    ),
    TurkishCityOption(
      slug: 'izmir',
      name: 'İzmir',
      logisticsOffsetTl: 0.08,
    ),
    TurkishCityOption(
      slug: 'bursa',
      name: 'Bursa',
      logisticsOffsetTl: 0.34,
    ),
    TurkishCityOption(
      slug: 'ankara',
      name: 'Ankara',
      logisticsOffsetTl: 0.72,
    ),
    TurkishCityOption(
      slug: 'antalya',
      name: 'Antalya',
      logisticsOffsetTl: 0.88,
    ),
    TurkishCityOption(
      slug: 'adana',
      name: 'Adana',
      logisticsOffsetTl: 0.56,
    ),
    TurkishCityOption(
      slug: 'mersin',
      name: 'Mersin',
      logisticsOffsetTl: 0.48,
    ),
    TurkishCityOption(
      slug: 'konya',
      name: 'Konya',
      logisticsOffsetTl: 0.94,
    ),
    TurkishCityOption(
      slug: 'gaziantep',
      name: 'Gaziantep',
      logisticsOffsetTl: 1.05,
    ),
    TurkishCityOption(
      slug: 'kayseri',
      name: 'Kayseri',
      logisticsOffsetTl: 1.02,
    ),
    TurkishCityOption(
      slug: 'samsun',
      name: 'Samsun',
      logisticsOffsetTl: 0.79,
    ),
    TurkishCityOption(
      slug: 'trabzon',
      name: 'Trabzon',
      logisticsOffsetTl: 0.98,
    ),
    TurkishCityOption(
      slug: 'diyarbakir',
      name: 'Diyarbakır',
      logisticsOffsetTl: 1.24,
    ),
    TurkishCityOption(
      slug: 'erzurum',
      name: 'Erzurum',
      logisticsOffsetTl: 1.36,
    ),
  ];

  Future<String?> readSavedCollectApiKey() =>
      vault.read(_collectApiKeyVaultKey);

  Future<void> saveCollectApiKey(String? apiKey) async {
    final String trimmed = (apiKey ?? '').trim();
    if (trimmed.isEmpty) {
      await vault.delete(_collectApiKeyVaultKey);
    } else {
      await vault.write(_collectApiKeyVaultKey, trimmed);
    }
  }

  Future<RegionalPriceFeedResult> fetchPricesForCity({
    required TurkishCityOption city,
    List<FuelEntry> recentUserEntries = const <FuelEntry>[],
  }) async {
    final List<DistributorPriceQuote> userObserved =
        _extractRecentUserStations(recentUserEntries);

    // 1. Önce güvenli kasada CollectAPI anahtarı kayıtlıysa doğrudan canlı çek
    final String? apiKey = await readSavedCollectApiKey();
    if (apiKey != null && apiKey.isNotEmpty) {
      final List<DistributorPriceQuote>? live =
          await _tryFetchCollectApi(city.slug, apiKey);
      if (live != null && live.isNotEmpty) {
        return RegionalPriceFeedResult(
          city: city,
          sourceDescription: 'Canlı CollectAPI Türkiye Pompa Verisi',
          isLiveApi: true,
          quotes: <DistributorPriceQuote>[...userObserved, ...live],
        );
      }
    }

    // 2. Uzak Backend modu aktifse Backend Proxy (/api/v1/fuel-prices) dene
    if (config.mode == DataBackendMode.remoteApi) {
      try {
        final String base = config.apiBaseUrl.endsWith('/')
            ? config.apiBaseUrl.substring(0, config.apiBaseUrl.length - 1)
            : config.apiBaseUrl;
        final http.Response res = await _http
            .get(Uri.parse('$base/fuel-prices?city=${city.slug}'))
            .timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          final Map<String, Object?> body =
              jsonDecode(res.body) as Map<String, Object?>;
          final List<Object?>? prices = body['prices'] as List<Object?>?;
          if (prices != null && prices.isNotEmpty) {
            final List<DistributorPriceQuote> parsed = prices
                .whereType<Map<String, Object?>>()
                .map(
                  (Map<String, Object?> m) => DistributorPriceQuote(
                    brandName: (m['brand'] as String?) ?? 'İstasyon',
                    gasolineTl: ((m['gasoline'] as num?) ?? 46.4).toDouble(),
                    dieselTl: ((m['diesel'] as num?) ?? 46.8).toDouble(),
                    lpgTl: ((m['lpg'] as num?) ?? 25.4).toDouble(),
                  ),
                )
                .toList(growable: false);
            return RegionalPriceFeedResult(
              city: city,
              sourceDescription: body['source'] == 'collectapi_live'
                  ? 'Merkezi Sunucu Canlı API Verisi'
                  : 'Sunucu Dağıtıcı Referans Bülteni',
              isLiveApi: body['source'] == 'collectapi_live',
              quotes: <DistributorPriceQuote>[...userObserved, ...parsed],
            );
          }
        }
      } catch (_) {
        // Çevrimdışı referans listesine geç
      }
    }

    // 3. Çevrimdışı İl & Dağıtıcı Karşılaştırma Referansı
    final double d = city.logisticsOffsetTl;
    final List<DistributorPriceQuote> reference = <DistributorPriceQuote>[
      DistributorPriceQuote(
        brandName: 'Türkiye Petrolleri (TP)',
        gasolineTl: 46.12 + d,
        dieselTl: 46.48 + d,
        lpgTl: 25.10 + (d * 0.6),
      ),
      DistributorPriceQuote(
        brandName: 'Aytemiz',
        gasolineTl: 46.19 + d,
        dieselTl: 46.54 + d,
        lpgTl: 25.18 + (d * 0.6),
      ),
      DistributorPriceQuote(
        brandName: 'Lukoil',
        gasolineTl: 46.24 + d,
        dieselTl: 46.61 + d,
        lpgTl: 25.25 + (d * 0.6),
      ),
      DistributorPriceQuote(
        brandName: 'TotalEnergies',
        gasolineTl: 46.34 + d,
        dieselTl: 46.72 + d,
        lpgTl: 25.38 + (d * 0.6),
      ),
      DistributorPriceQuote(
        brandName: 'Petrol Ofisi',
        gasolineTl: 46.41 + d,
        dieselTl: 46.81 + d,
        lpgTl: 25.46 + (d * 0.6),
      ),
      DistributorPriceQuote(
        brandName: 'Opet',
        gasolineTl: 46.45 + d,
        dieselTl: 46.86 + d,
        lpgTl: 25.54 + (d * 0.6),
      ),
      DistributorPriceQuote(
        brandName: 'Shell',
        gasolineTl: 46.51 + d,
        dieselTl: 46.93 + d,
        lpgTl: 25.62 + (d * 0.6),
      ),
    ];

    return RegionalPriceFeedResult(
      city: city,
      sourceDescription:
          'Bölgesel Dağıtıcı Referans Bülteni (Canlı API için anahtar ekleyebilirsiniz)',
      isLiveApi: false,
      quotes: <DistributorPriceQuote>[...userObserved, ...reference],
    );
  }

  Future<List<DistributorPriceQuote>?> _tryFetchCollectApi(
    String citySlug,
    String apiKey,
  ) async {
    try {
      final Map<String, String> headers = <String, String>{
        'content-type': 'application/json',
        'authorization': 'apikey $apiKey',
      };

      final http.Response dieselRes = await _http
          .get(
            Uri.parse(
              'https://api.collectapi.com/gasPrice/turkeyDiesel?city=$citySlug',
            ),
            headers: headers,
          )
          .timeout(const Duration(seconds: 10));

      if (dieselRes.statusCode != 200) return null;
      final Object? decoded = jsonDecode(dieselRes.body);
      if (decoded is! Map<String, Object?>) return null;
      final List<Object?>? list = decoded['result'] as List<Object?>?;
      if (list == null || list.isEmpty) return null;

      final List<DistributorPriceQuote> out = <DistributorPriceQuote>[];
      for (final Object? item in list) {
        if (item is! Map<String, Object?>) continue;
        final String brand =
            (item['marka'] ?? item['brand'] ?? item['name'] ?? 'İstasyon')
                .toString();
        final double? diesel = TrFormatters.parseDecimal(
          (item['dizel'] ?? item['diesel'] ?? item['katkili'])?.toString(),
        );
        final double? gas = TrFormatters.parseDecimal(
          (item['benzin'] ?? item['gasoline'])?.toString(),
        );
        final double? lpg = TrFormatters.parseDecimal(
          (item['lpg'] ?? item['otogaz'])?.toString(),
        );
        if (diesel == null && gas == null && lpg == null) continue;
        final double dVal = diesel ?? gas ?? 46.5;
        out.add(
          DistributorPriceQuote(
            brandName: brand,
            gasolineTl: gas ?? (dVal - 0.35),
            dieselTl: dVal,
            lpgTl: lpg ?? (dVal * 0.55),
          ),
        );
      }
      return out.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
  }

  List<DistributorPriceQuote> _extractRecentUserStations(
    List<FuelEntry> entries,
  ) {
    final Map<String, FuelEntry> latestByStation = <String, FuelEntry>{};
    for (final FuelEntry e in entries) {
      final String? st = e.stationName?.trim();
      if (st == null || st.isEmpty) continue;
      final FuelEntry? prev = latestByStation[st];
      if (prev == null || e.recordedAt.isAfter(prev.recordedAt)) {
        latestByStation[st] = e;
      }
    }

    return latestByStation.entries
        .map(
          (MapEntry<String, FuelEntry> kv) => DistributorPriceQuote(
            brandName: '${kv.key} (Son Fişiniz)',
            gasolineTl: kv.value.pricePerLiter,
            dieselTl: kv.value.pricePerLiter,
            lpgTl: kv.value.pricePerLiter,
            isUserObserved: true,
          ),
        )
        .toList(growable: false);
  }
}
