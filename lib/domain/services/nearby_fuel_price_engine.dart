import 'dart:math' as math;

import '../entities/fuel_entry.dart';

/// V7 — Yakınımdaki İstasyonlar ve il bazlı dağıtıcı fiyatları için saf (platformdan
/// bağımsız) alan mantığı. Uydurma fiyat üretmez: fiyatı bilinmeyen istasyon
/// `PriceSource.unknown` olarak döner ve listede en sona düşer.

enum FuelProduct {
  diesel('diesel', 'Motorin'),
  gasoline('gasoline', 'Benzin'),
  lpg('lpg', 'LPG');

  const FuelProduct(this.code, this.label);
  final String code;
  final String label;

  /// Araç yakıt tipi kodundan pompadaki ürüne eşleme.
  static FuelProduct fromVehicleFuelCode(String code) => switch (code) {
    'gasoline' || 'hybrid' => FuelProduct.gasoline,
    'lpg' || 'lpg_gasoline' => FuelProduct.lpg,
    _ => FuelProduct.diesel,
  };
}

class DistributorPrice {
  const DistributorPrice({
    required this.brand,
    required this.brandKey,
    this.gasoline,
    this.diesel,
    this.lpg,
  });

  final String brand;
  final String brandKey;
  final double? gasoline;
  final double? diesel;
  final double? lpg;

  double? priceFor(FuelProduct p) => switch (p) {
    FuelProduct.gasoline => gasoline,
    FuelProduct.diesel => diesel,
    FuelProduct.lpg => lpg,
  };
}

class ProvincePriceFeed {
  const ProvincePriceFeed({
    required this.provinceSlug,
    required this.available,
    required this.sourceLabel,
    this.asOf,
    this.prices = const <DistributorPrice>[],
  });

  const ProvincePriceFeed.unavailable(this.provinceSlug, this.sourceLabel)
    : available = false,
      asOf = null,
      prices = const <DistributorPrice>[];

  final String provinceSlug;
  final bool available;
  final String sourceLabel;
  final DateTime? asOf;
  final List<DistributorPrice> prices;

  DistributorPrice? forBrand(String? brandKey) {
    if (brandKey == null) return null;
    for (final DistributorPrice p in prices) {
      if (p.brandKey == brandKey) return p;
    }
    return null;
  }
}

class FuelStation {
  const FuelStation({
    required this.id,
    required this.name,
    required this.lat,
    required this.lng,
    required this.distanceKm,
    this.brand,
    this.brandKey,
  });

  final String id;
  final String name;
  final String? brand;
  final String? brandKey;
  final double lat;
  final double lng;
  final double distanceKm;

  factory FuelStation.fromJson(Map<String, Object?> m) {
    final String? brand = m['brand'] as String?;
    return FuelStation(
      id: m['id']! as String,
      name: (m['name'] as String?) ?? brand ?? 'Akaryakıt İstasyonu',
      brand: brand,
      brandKey:
          (m['brandKey'] as String?) ??
          NearbyFuelPriceEngine.normalizeBrandKey(
            brand ?? m['name'] as String?,
          ),
      lat: (m['lat']! as num).toDouble(),
      lng: (m['lng']! as num).toDouble(),
      distanceKm: ((m['distanceKm'] as num?) ?? 0).toDouble(),
    );
  }
}

enum PriceSource {
  /// Kullanıcının bu dağıtıcıdan son 72 saatte aldığı gerçek fiş fiyatı.
  userReceipt('Son fişiniz'),

  /// Dağıtıcının il geneli liste (pompa) fiyatı — istasyonda küçük farklar olabilir.
  distributorList('Dağıtıcı il fiyatı'),

  /// Fiyat bilinmiyor (marka eşleşmedi veya canlı kaynak yok).
  unknown('Fiyat bilgisi yok');

  const PriceSource(this.label);
  final String label;
}

class StationPriceQuote {
  const StationPriceQuote({
    required this.station,
    required this.source,
    this.unitPrice,
    this.observedAt,
  });

  final FuelStation station;
  final PriceSource source;
  final double? unitPrice;
  final DateTime? observedAt;

  bool get hasPrice => unitPrice != null;
}

enum NearbySort { cheapest, nearest }

class NearbyFuelPriceEngine {
  const NearbyFuelPriceEngine._();

  static const Duration receiptFreshness = Duration(hours: 72);

  static const Map<String, String> _trAscii = <String, String>{
    'ç': 'c',
    'ğ': 'g',
    'ı': 'i',
    'i̇': 'i',
    'ö': 'o',
    'ş': 's',
    'ü': 'u',
    'â': 'a',
    'î': 'i',
    'û': 'u',
  };

  static const Map<String, String> _brandAliases = <String, String>{
    'po': 'petrolofisi',
    'petrolofisi': 'petrolofisi',
    'tp': 'turkiyepetrolleri',
    'turkiyepetrolleri': 'turkiyepetrolleri',
    'total': 'totalenergies',
    'totalenergies': 'totalenergies',
    'totaloil': 'totalenergies',
    'moil': 'moil',
    'bp': 'bp',
    'shell': 'shell',
    'shellturcas': 'shell',
    'opet': 'opet',
    'aytemiz': 'aytemiz',
    'lukoil': 'lukoil',
    'alpet': 'alpet',
    'kadoil': 'kadoil',
    'socar': 'socar',
    'sunpet': 'sunpet',
    'go': 'go',
  };

  static String _toAscii(String raw) {
    final String lowered = raw
        .replaceAll('İ', 'i')
        .replaceAll('I', 'ı')
        .toLowerCase();
    final StringBuffer b = StringBuffer();
    for (final String ch in lowered.split('')) {
      b.write(_trAscii[ch] ?? ch);
    }
    return b.toString().replaceAll('\u0307', '');
  }

  /// "Petrol Ofisi A.Ş." → "petrolofisi" (backend `normalizeBrandKey` ile birebir aynı kural).
  static String? normalizeBrandKey(String? raw) {
    if (raw == null) return null;
    final String compact = _toAscii(raw)
        .replaceAll(
          RegExp(r'\b(a\.?s\.?|as|ltd|sti|petrolculuk|akaryakit|istasyonu?)\b'),
          '',
        )
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (compact.isEmpty) return null;
    final String? direct = _brandAliases[compact];
    if (direct != null) return direct;
    for (final MapEntry<String, String> a in _brandAliases.entries) {
      if (a.key.length >= 4 && compact.startsWith(a.key)) return a.value;
    }
    return compact;
  }

  /// "Şanlıurfa" → "sanliurfa"; "Afyonkarahisar" → "afyon" (CollectAPI slug'ı).
  static String toProvinceSlug(String raw) {
    final String slug = _toAscii(raw)
        .split('(')
        .first
        .replaceAll(RegExp(r'[^a-z]'), '');
    return slug == 'afyonkarahisar' ? 'afyon' : slug;
  }

  static double haversineKm(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    double rad(double d) => d * math.pi / 180;
    final double dLat = rad(lat2 - lat1);
    final double dLng = rad(lng2 - lng1);
    final double a =
        math.pow(math.sin(dLat / 2), 2).toDouble() +
        math.cos(rad(lat1)) *
            math.cos(rad(lat2)) *
            math.pow(math.sin(dLng / 2), 2).toDouble();
    return 6371 * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static bool isInsideTurkey(double lat, double lng) =>
      lat >= 35.5 && lat <= 42.4 && lng >= 25.4 && lng <= 45.0;

  /// Bir fişin hangi pompa ürününe ait olduğu: çift yakıtta kaydın alt türü
  /// (LPG/Benzin), aksi halde aracın yakıt tipi.
  static FuelProduct? productOfEntry(FuelEntry e, String? vehicleFuelCode) {
    switch (e.fuelSubType) {
      case 'lpg':
        return FuelProduct.lpg;
      case 'gasoline':
        return FuelProduct.gasoline;
      case 'electric':
        return null;
    }
    if (vehicleFuelCode == null || vehicleFuelCode == 'electric') return null;
    return FuelProduct.fromVehicleFuelCode(vehicleFuelCode);
  }

  /// Kullanıcının son 72 saatte seçili ürün için aldığı fişlerden marka bazlı gerçek pompa fiyatı.
  static Map<String, FuelEntry> recentReceiptsByBrand(
    List<FuelEntry> entries, {
    required DateTime now,
    required FuelProduct product,
    String? vehicleFuelCode,
  }) {
    final Map<String, FuelEntry> out = <String, FuelEntry>{};
    for (final FuelEntry e in entries) {
      final Duration age = now.difference(e.recordedAt);
      if (age.isNegative || age > receiptFreshness) continue;
      if (productOfEntry(e, vehicleFuelCode) != product) continue;
      final String? key = normalizeBrandKey(e.stationName);
      if (key == null) continue;
      final FuelEntry? prev = out[key];
      if (prev == null || e.recordedAt.isAfter(prev.recordedAt)) out[key] = e;
    }
    return out;
  }

  /// İstasyonları fiyat kaynağıyla eşleştirip sıralar.
  /// Öncelik: taze kullanıcı fişi (aynı ürün) > dağıtıcı il fiyatı > bilinmiyor.
  static List<StationPriceQuote> rank({
    required List<FuelStation> stations,
    required ProvincePriceFeed feed,
    required FuelProduct product,
    List<FuelEntry> userEntries = const <FuelEntry>[],
    String? userVehicleFuelCode,
    NearbySort sort = NearbySort.cheapest,
    DateTime? now,
  }) {
    final Map<String, FuelEntry> receipts = recentReceiptsByBrand(
      userEntries,
      now: now ?? DateTime.now(),
      product: product,
      vehicleFuelCode: userVehicleFuelCode,
    );

    final List<StationPriceQuote> quotes = stations.map((FuelStation s) {
      final FuelEntry? receipt = s.brandKey == null
          ? null
          : receipts[s.brandKey];
      if (receipt != null) {
        return StationPriceQuote(
          station: s,
          source: PriceSource.userReceipt,
          unitPrice: receipt.pricePerLiter,
          observedAt: receipt.recordedAt,
        );
      }
      final double? listPrice = feed.forBrand(s.brandKey)?.priceFor(product);
      if (feed.available && listPrice != null) {
        return StationPriceQuote(
          station: s,
          source: PriceSource.distributorList,
          unitPrice: listPrice,
          observedAt: feed.asOf,
        );
      }
      return StationPriceQuote(station: s, source: PriceSource.unknown);
    }).toList();

    int byDistance(StationPriceQuote a, StationPriceQuote b) =>
        a.station.distanceKm.compareTo(b.station.distanceKm);

    quotes.sort((StationPriceQuote a, StationPriceQuote b) {
      if (sort == NearbySort.nearest) return byDistance(a, b);
      if (a.hasPrice != b.hasPrice) return a.hasPrice ? -1 : 1;
      if (!a.hasPrice) return byDistance(a, b);
      final int c = a.unitPrice!.compareTo(b.unitPrice!);
      return c != 0 ? c : byDistance(a, b);
    });
    return quotes;
  }

  /// En ucuz fiyatlı istasyon ile en pahalı fiyatlı istasyon arasında bir depo farkı.
  static double fullTankSpread(
    List<StationPriceQuote> quotes,
    double tankLiters,
  ) {
    final List<double> prices = quotes
        .where((StationPriceQuote q) => q.hasPrice)
        .map((StationPriceQuote q) => q.unitPrice!)
        .toList();
    if (prices.length < 2) return 0;
    return (prices.reduce(math.max) - prices.reduce(math.min)) * tankLiters;
  }
}

/// Türkiye'nin 81 ili (görünen ad). Konum izni verilmezse elle seçim için.
const List<String> kTurkishProvinces = <String>[
  'Adana',
  'Adıyaman',
  'Afyonkarahisar',
  'Ağrı',
  'Aksaray',
  'Amasya',
  'Ankara',
  'Antalya',
  'Ardahan',
  'Artvin',
  'Aydın',
  'Balıkesir',
  'Bartın',
  'Batman',
  'Bayburt',
  'Bilecik',
  'Bingöl',
  'Bitlis',
  'Bolu',
  'Burdur',
  'Bursa',
  'Çanakkale',
  'Çankırı',
  'Çorum',
  'Denizli',
  'Diyarbakır',
  'Düzce',
  'Edirne',
  'Elazığ',
  'Erzincan',
  'Erzurum',
  'Eskişehir',
  'Gaziantep',
  'Giresun',
  'Gümüşhane',
  'Hakkari',
  'Hatay',
  'Iğdır',
  'Isparta',
  'İstanbul',
  'İzmir',
  'Kahramanmaraş',
  'Karabük',
  'Karaman',
  'Kars',
  'Kastamonu',
  'Kayseri',
  'Kilis',
  'Kırıkkale',
  'Kırklareli',
  'Kırşehir',
  'Kocaeli',
  'Konya',
  'Kütahya',
  'Malatya',
  'Manisa',
  'Mardin',
  'Mersin',
  'Muğla',
  'Muş',
  'Nevşehir',
  'Niğde',
  'Ordu',
  'Osmaniye',
  'Rize',
  'Sakarya',
  'Samsun',
  'Şanlıurfa',
  'Siirt',
  'Sinop',
  'Şırnak',
  'Sivas',
  'Tekirdağ',
  'Tokat',
  'Trabzon',
  'Tunceli',
  'Uşak',
  'Van',
  'Yalova',
  'Yozgat',
  'Zonguldak',
];

/// V10 — İl seçici sırası: en çok kullanılan büyük iller üstte, sonra alfabetik.
const List<String> kPriorityProvinces = <String>[
  'İstanbul',
  'Ankara',
  'İzmir',
  'Bursa',
  'Antalya',
];

final List<String> kProvincePickerOrder = <String>[
  ...kPriorityProvinces.where(kTurkishProvinces.contains),
  ...kTurkishProvinces.where((String p) => !kPriorityProvinces.contains(p)),
];
