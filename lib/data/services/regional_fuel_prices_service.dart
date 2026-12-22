import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/config/app_config.dart';
import '../../core/formatters/tr_formatters.dart';
import '../../domain/services/nearby_fuel_price_engine.dart';
import '../datasources/local/secure_session_vault.dart';

class NearbyStationsResult {
  const NearbyStationsResult({
    required this.stations,
    required this.attribution,
  });

  final List<FuelStation> stations;
  final String attribution;
}

class FuelDataUnavailableException implements Exception {
  const FuelDataUnavailableException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// V7 — İl bazlı dağıtıcı fiyatları + yakın istasyonlar.
///
/// Fiyat kaynağı önceliği (hiçbiri yoksa `available: false`, ASLA sabit/uydurma fiyat):
///   1) Uzak Backend modu → `GET /fuel-prices?city=` (CollectAPI anahtarı sunucuda, 6 sa önbellek)
///   2) Yerel modda kullanıcının Keychain/Keystore'a kaydettiği CollectAPI anahtarı
///
/// İstasyon kaynağı: Backend modu → `GET /stations/nearby`; yerel mod → OpenStreetMap
/// Overpass API (ücretsiz, ODbL). Gizlilik: koordinat ~1 km ızgaraya yuvarlanarak gönderilir.
class RegionalFuelPricesService {
  RegionalFuelPricesService({
    required this.vault,
    required this.config,
    http.Client? httpClient,
    this.overpassUrl = 'https://overpass-api.de/api/interpreter',
  }) : _http = httpClient ?? http.Client();

  static const String _collectApiKeyVaultKey = 'collect_api_fuel_key';
  static const String osmAttribution = '© OpenStreetMap katkıcıları (ODbL)';

  final SessionVault vault;
  final AppConfig config;
  final String overpassUrl;
  final http.Client _http;

  String get _apiBase => config.apiBaseUrl.endsWith('/')
      ? config.apiBaseUrl.substring(0, config.apiBaseUrl.length - 1)
      : config.apiBaseUrl;

  Future<bool> hasSavedCollectApiKey() async =>
      ((await vault.read(_collectApiKeyVaultKey)) ?? '').isNotEmpty;

  Future<void> saveCollectApiKey(String? apiKey) async {
    final String trimmed = (apiKey ?? '').trim();
    if (trimmed.isEmpty) {
      await vault.delete(_collectApiKeyVaultKey);
    } else {
      await vault.write(_collectApiKeyVaultKey, trimmed);
    }
  }

  Future<ProvincePriceFeed> fetchProvincePrices(String provinceName) async {
    final String slug = NearbyFuelPriceEngine.toProvinceSlug(provinceName);

    if (config.mode == DataBackendMode.remoteApi) {
      try {
        final http.Response res = await _http
            .get(
              Uri.parse('$_apiBase/fuel-prices')
                  .replace(queryParameters: <String, String>{'city': slug}),
            )
            .timeout(const Duration(seconds: 10));
        if (res.statusCode == 200) {
          final Map<String, Object?> body =
              jsonDecode(res.body) as Map<String, Object?>;
          if (body['available'] == true) {
            return ProvincePriceFeed(
              provinceSlug: slug,
              available: true,
              sourceLabel: 'Canlı dağıtıcı fiyatı (sunucu)',
              asOf: DateTime.tryParse((body['asOf'] as String?) ?? ''),
              prices: ((body['prices'] as List<Object?>?) ?? const <Object?>[])
                  .whereType<Map<String, Object?>>()
                  .map(_priceFromBackend)
                  .toList(growable: false),
            );
          }
        }
      } catch (_) {
        // Aşağıdaki kaynağa düş
      }
    }

    final String? apiKey = await vault.read(_collectApiKeyVaultKey);
    if (apiKey != null && apiKey.isNotEmpty) {
      final List<DistributorPrice> live = await _fetchCollectApi(slug, apiKey);
      if (live.isNotEmpty) {
        return ProvincePriceFeed(
          provinceSlug: slug,
          available: true,
          sourceLabel: 'Canlı dağıtıcı fiyatı (CollectAPI)',
          asOf: DateTime.now(),
          prices: live,
        );
      }
      return ProvincePriceFeed.unavailable(
        slug,
        'Canlı fiyat servisine şu an ulaşılamadı.',
      );
    }

    return ProvincePriceFeed.unavailable(
      slug,
      'Canlı fiyat kaynağı bağlı değil. Yalnızca son fişlerinizdeki fiyatlar gösterilir.',
    );
  }

  DistributorPrice _priceFromBackend(Map<String, Object?> m) {
    final String brand = (m['brand'] as String?) ?? 'İstasyon';
    return DistributorPrice(
      brand: brand,
      brandKey:
          (m['brandKey'] as String?) ??
          NearbyFuelPriceEngine.normalizeBrandKey(brand) ??
          brand,
      gasoline: (m['gasoline'] as num?)?.toDouble(),
      diesel: (m['diesel'] as num?)?.toDouble(),
      lpg: (m['lpg'] as num?)?.toDouble(),
    );
  }

  Future<List<DistributorPrice>> _fetchCollectApi(
    String slug,
    String apiKey,
  ) async {
    final Map<String, String> headers = <String, String>{
      'content-type': 'application/json',
      'authorization': 'apikey $apiKey',
    };
    Future<List<Map<String, Object?>>> get(String product) async {
      try {
        final http.Response res = await _http
            .get(
              Uri.https(
                'api.collectapi.com',
                '/gasPrice/$product',
                <String, String>{'city': slug},
              ),
              headers: headers,
            )
            .timeout(const Duration(seconds: 10));
        if (res.statusCode != 200) return const <Map<String, Object?>>[];
        final Object? decoded = jsonDecode(res.body);
        if (decoded is! Map<String, Object?>) {
          return const <Map<String, Object?>>[];
        }
        return ((decoded['result'] as List<Object?>?) ?? const <Object?>[])
            .whereType<Map<String, Object?>>()
            .toList(growable: false);
      } catch (_) {
        return const <Map<String, Object?>>[];
      }
    }

    final List<List<Map<String, Object?>>> r = await Future.wait(
      <Future<List<Map<String, Object?>>>>[
        get('turkeyGasoline'),
        get('turkeyDiesel'),
        get('turkeyLpg'),
      ],
    );

    final Map<String, Map<String, Object?>> merged =
        <String, Map<String, Object?>>{};
    void put(Map<String, Object?> row, String field, Object? raw) {
      final String brand = (row['marka'] ?? row['brand'] ?? row['name'] ?? '')
          .toString()
          .trim();
      final String? key = NearbyFuelPriceEngine.normalizeBrandKey(brand);
      final double? v = raw is num
          ? raw.toDouble()
          : TrFormatters.parseDecimal(raw?.toString());
      if (key == null || v == null || v <= 0 || v >= 1000) return;
      final Map<String, Object?> m = merged.putIfAbsent(
        key,
        () => <String, Object?>{'brand': brand},
      );
      m.putIfAbsent(field, () => v);
    }

    for (final Map<String, Object?> row in r[0]) {
      put(row, 'gasoline', row['benzin'] ?? row['gasoline']);
    }
    for (final Map<String, Object?> row in r[1]) {
      put(row, 'diesel', row['dizel'] ?? row['diesel'] ?? row['motorin']);
    }
    for (final Map<String, Object?> row in r[2]) {
      put(row, 'lpg', row['lpg'] ?? row['otogaz']);
    }

    return merged.entries
        .map(
          (MapEntry<String, Map<String, Object?>> e) => DistributorPrice(
            brand: e.value['brand']! as String,
            brandKey: e.key,
            gasoline: e.value['gasoline'] as double?,
            diesel: e.value['diesel'] as double?,
            lpg: e.value['lpg'] as double?,
          ),
        )
        .toList(growable: false);
  }

  Future<NearbyStationsResult> fetchNearbyStations({
    required double lat,
    required double lng,
    double radiusKm = 5,
  }) async {
    if (!NearbyFuelPriceEngine.isInsideTurkey(lat, lng)) {
      throw const FuelDataUnavailableException(
        'Yakın istasyon araması yalnızca Türkiye içinde kullanılabilir.',
      );
    }
    // Gizlilik: kesin konum dış servise gönderilmez (~1,1 km ızgara)
    final double gLat = (lat * 100).roundToDouble() / 100;
    final double gLng = (lng * 100).roundToDouble() / 100;

    if (config.mode == DataBackendMode.remoteApi) {
      try {
        final http.Response res = await _http
            .get(
              Uri.parse('$_apiBase/stations/nearby').replace(
                queryParameters: <String, String>{
                  'lat': gLat.toStringAsFixed(2),
                  'lng': gLng.toStringAsFixed(2),
                  'radiusKm': radiusKm.toStringAsFixed(0),
                },
              ),
            )
            .timeout(const Duration(seconds: 20));
        if (res.statusCode == 200) {
          final Map<String, Object?> body =
              jsonDecode(res.body) as Map<String, Object?>;
          return NearbyStationsResult(
            stations: _withDistance(
              ((body['stations'] as List<Object?>?) ?? const <Object?>[])
                  .whereType<Map<String, Object?>>()
                  .map(FuelStation.fromJson),
              lat,
              lng,
              radiusKm,
            ),
            attribution: (body['attribution'] as String?) ?? osmAttribution,
          );
        }
      } catch (_) {
        // Doğrudan Overpass'a düş
      }
    }

    final int radiusM = (radiusKm * 1000).round();
    final String query =
        '[out:json][timeout:15];('
        'node["amenity"="fuel"](around:$radiusM,$gLat,$gLng);'
        'way["amenity"="fuel"](around:$radiusM,$gLat,$gLng);'
        ');out center tags 80;';
    final http.Response res;
    try {
      res = await _http
          .post(
            Uri.parse(overpassUrl),
            headers: <String, String>{
              'content-type': 'application/x-www-form-urlencoded',
              'user-agent': 'KontakFuelTracker/1.0 (mobile)',
            },
            body: 'data=${Uri.encodeQueryComponent(query)}',
          )
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      throw const FuelDataUnavailableException(
        'İstasyon verisine ulaşılamadı. İnternet bağlantınızı kontrol ediniz.',
      );
    }
    if (res.statusCode != 200) {
      throw const FuelDataUnavailableException(
        'İstasyon servisi şu an yoğun. Lütfen biraz sonra tekrar deneyiniz.',
      );
    }
    final Map<String, Object?> body =
        jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, Object?>;
    final Iterable<FuelStation> parsed =
        ((body['elements'] as List<Object?>?) ?? const <Object?>[])
            .whereType<Map<String, Object?>>()
            .map(_stationFromOverpass)
            .whereType<FuelStation>();
    return NearbyStationsResult(
      stations: _withDistance(parsed, lat, lng, radiusKm),
      attribution: osmAttribution,
    );
  }

  FuelStation? _stationFromOverpass(Map<String, Object?> el) {
    final Map<String, Object?> center =
        (el['center'] as Map<String, Object?>?) ?? el;
    final num? la = center['lat'] as num?;
    final num? lo = center['lon'] as num?;
    if (la == null || lo == null) return null;
    final Map<String, Object?> tags =
        (el['tags'] as Map<String, Object?>?) ?? const <String, Object?>{};
    final String? brand = (tags['brand'] ?? tags['operator']) as String?;
    final String? name = tags['name'] as String?;
    return FuelStation(
      id: 'osm-${el['type']}-${el['id']}',
      name: name ?? brand ?? 'Akaryakıt İstasyonu',
      brand: brand,
      brandKey: NearbyFuelPriceEngine.normalizeBrandKey(brand ?? name),
      lat: la.toDouble(),
      lng: lo.toDouble(),
      distanceKm: 0,
    );
  }

  /// Mesafe kullanıcının gerçek konumuna göre cihazda hesaplanır.
  List<FuelStation> _withDistance(
    Iterable<FuelStation> stations,
    double lat,
    double lng,
    double radiusKm,
  ) {
    final List<FuelStation> out =
        stations
            .map(
              (FuelStation s) => FuelStation(
                id: s.id,
                name: s.name,
                brand: s.brand,
                brandKey: s.brandKey,
                lat: s.lat,
                lng: s.lng,
                distanceKm: NearbyFuelPriceEngine.haversineKm(
                  lat,
                  lng,
                  s.lat,
                  s.lng,
                ),
              ),
            )
            .where((FuelStation s) => s.distanceKm <= radiusKm)
            .toList()
          ..sort(
            (FuelStation a, FuelStation b) =>
                a.distanceKm.compareTo(b.distanceKm),
          );
    return out;
  }
}
