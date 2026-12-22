import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_config.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/services/device_location_service.dart';
import '../../../data/services/regional_fuel_prices_service.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/services/nearby_fuel_price_engine.dart';
import '../../providers/auth_provider.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/kontak_widgets.dart';

final Provider<DeviceLocationService> deviceLocationServiceProvider =
    Provider<DeviceLocationService>((Ref ref) => const DeviceLocationService());

/// Sekmeler arası geçişte seçili il korunur (her açılışta İstanbul'a dönmez).
class LastProvinceNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? value) => state = value;
}

final NotifierProvider<LastProvinceNotifier, String?> lastProvinceProvider =
    NotifierProvider<LastProvinceNotifier, String?>(LastProvinceNotifier.new);

/// V7 — "Fiyatlar" sekmesi: Yakınımdaki İstasyonlar + il bazlı dağıtıcı fiyatları.
class NearbyPricesView extends ConsumerStatefulWidget {
  const NearbyPricesView({
    super.key,
    required this.fleet,
    required this.vehicle,
  });

  final FleetState fleet;
  final Vehicle? vehicle;

  @override
  ConsumerState<NearbyPricesView> createState() => _NearbyPricesViewState();
}

class _NearbyPricesViewState extends ConsumerState<NearbyPricesView> {
  late FuelProduct _product;
  String? _province;
  double _radiusKm = 5;
  NearbySort _sort = NearbySort.cheapest;

  DeviceLocation? _location;
  ProvincePriceFeed? _feed;
  NearbyStationsResult? _stations;
  bool _loadingFeed = false;
  bool _loadingStations = false;
  String? _stationError;
  LocationUnavailableException? _locationError;

  /// Hızlı il/konum değişiminde geç gelen eski yanıtı atmak için.
  int _feedRequest = 0;
  int _stationRequest = 0;

  @override
  void initState() {
    super.initState();
    _product = FuelProduct.fromVehicleFuelCode(
      widget.vehicle?.fuelType.code ?? 'diesel',
    );
    _province = ref.read(lastProvinceProvider);
    if (_province != null) Future<void>.microtask(_loadFeed);
  }

  @override
  void didUpdateWidget(covariant NearbyPricesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.vehicle?.id != widget.vehicle?.id) {
      setState(() {
        _product = FuelProduct.fromVehicleFuelCode(
          widget.vehicle?.fuelType.code ?? 'diesel',
        );
      });
    }
  }

  Future<void> _useMyLocation() async {
    setState(() {
      _locationError = null;
      _stationError = null;
      _loadingStations = true;
    });
    try {
      final DeviceLocation loc = await ref
          .read(deviceLocationServiceProvider)
          .currentLocation();
      if (!mounted) return;
      final String? detected = _matchProvince(loc.provinceName);
      setState(() {
        _location = loc;
        if (detected != null) _province = detected;
      });
      if (detected != null) {
        ref.read(lastProvinceProvider.notifier).set(detected);
      }
      await Future.wait(<Future<void>>[_loadStations(), _loadFeed()]);
    } on LocationUnavailableException catch (e) {
      if (!mounted) return;
      setState(() {
        _locationError = e;
        _loadingStations = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _locationError = const LocationUnavailableException(
          'Konum alınamadı. Lütfen tekrar deneyiniz veya ili elle seçiniz.',
        );
        _loadingStations = false;
      });
    }
  }

  String? _matchProvince(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final String slug = NearbyFuelPriceEngine.toProvinceSlug(raw);
    for (final String p in kTurkishProvinces) {
      if (NearbyFuelPriceEngine.toProvinceSlug(p) == slug) return p;
    }
    return null;
  }

  Future<void> _loadStations() async {
    final DeviceLocation? loc = _location;
    if (loc == null) return;
    final int req = ++_stationRequest;
    setState(() {
      _loadingStations = true;
      _stationError = null;
    });
    try {
      final NearbyStationsResult res = await ref
          .read(regionalFuelPricesServiceProvider)
          .fetchNearbyStations(lat: loc.lat, lng: loc.lng, radiusKm: _radiusKm);
      if (!mounted || req != _stationRequest) return;
      setState(() => _stations = res);
    } on FuelDataUnavailableException catch (e) {
      if (!mounted || req != _stationRequest) return;
      setState(() => _stationError = e.message);
    } catch (_) {
      if (!mounted || req != _stationRequest) return;
      setState(() => _stationError = 'İstasyonlar yüklenemedi.');
    } finally {
      if (mounted && req == _stationRequest) {
        setState(() => _loadingStations = false);
      }
    }
  }

  Future<void> _loadFeed() async {
    final String? province = _province;
    if (province == null) return;
    final int req = ++_feedRequest;
    setState(() => _loadingFeed = true);
    try {
      final ProvincePriceFeed feed = await ref
          .read(regionalFuelPricesServiceProvider)
          .fetchProvincePrices(province);
      if (!mounted || req != _feedRequest) return;
      setState(() => _feed = feed);
    } catch (_) {
      if (!mounted || req != _feedRequest) return;
      setState(() {
        _feed = ProvincePriceFeed.unavailable(
          NearbyFuelPriceEngine.toProvinceSlug(province),
          'Fiyatlar yüklenemedi.',
        );
      });
    } finally {
      if (mounted && req == _feedRequest) setState(() => _loadingFeed = false);
    }
  }

  Future<void> _openApiKeyDialog() async {
    final RegionalFuelPricesService svc = ref.read(
      regionalFuelPricesServiceProvider,
    );
    final bool hasKey = await svc.hasSavedCollectApiKey();
    if (!mounted) return;
    final bool? changed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) =>
          _ApiKeyDialog(hasKey: hasKey, service: svc),
    );
    if (changed == true && mounted) await _loadFeed();
  }

  Future<void> _openDirections(FuelStation s) async {
    final Uri uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${s.lat},${s.lng}',
    );
    final bool ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Harita uygulaması açılamadı.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final bool isRemote =
        ref.watch(appConfigProvider).mode == DataBackendMode.remoteApi;
    final double tankCap = widget.vehicle?.tankCapacityLiters ?? 50.0;
    final ProvincePriceFeed feed =
        _feed ??
        ProvincePriceFeed.unavailable(
          '',
          'İl seçildiğinde dağıtıcı fiyatları gösterilir.',
        );

    final List<StationPriceQuote> quotes = _stations == null
        ? const <StationPriceQuote>[]
        : NearbyFuelPriceEngine.rank(
            stations: _stations!.stations,
            feed: feed,
            product: _product,
            userEntries: widget.fleet.entries,
            userVehicleFuelCode: widget.vehicle?.fuelType.code,
            sort: _sort,
          );
    final double spread = NearbyFuelPriceEngine.fullTankSpread(quotes, tankCap);

    final List<DistributorPrice> provinceList =
        feed.prices
            .where((DistributorPrice p) => p.priceFor(_product) != null)
            .toList()
          ..sort(
            (DistributorPrice a, DistributorPrice b) =>
                a.priceFor(_product)!.compareTo(b.priceFor(_product)!),
          );

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 88),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Yakınımdaki İstasyonlar',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: t.ink,
                        ),
                      ),
                    ),
                    if (!isRemote)
                      IconButton(
                        tooltip: 'Canlı fiyat anahtarı',
                        onPressed: _openApiKeyDialog,
                        icon: Icon(
                          Icons.vpn_key_outlined,
                          size: 19,
                          color: feed.available ? t.positive : t.subInk,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _loadingStations ? null : _useMyLocation,
                  icon: const Icon(Icons.my_location, size: 18),
                  label: Text(
                    _location == null ? 'Konumumu Kullan' : 'Konumu Yenile',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  key: ValueKey<String?>(_province),
                  initialValue: _province,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'İl',
                    prefixIcon: Icon(Icons.location_city_outlined, size: 19),
                  ),
                  items: kProvincePickerOrder
                      .map(
                        (String p) =>
                            DropdownMenuItem<String>(value: p, child: Text(p)),
                      )
                      .toList(growable: false),
                  onChanged: (String? next) {
                    if (next == null) return;
                    setState(() => _province = next);
                    ref.read(lastProvinceProvider.notifier).set(next);
                    _loadFeed();
                  },
                ),
                const SizedBox(height: 10),
                KontakTrackTabs<FuelProduct>(
                  selected: _product,
                  onChanged: (FuelProduct p) => setState(() => _product = p),
                  options: FuelProduct.values
                      .map(
                        (FuelProduct p) => KontakTabOption<FuelProduct>(
                          value: p,
                          label: p.label,
                        ),
                      )
                      .toList(growable: false),
                ),
                if (_location != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: KontakModeChips<double>(
                          selected: _radiusKm,
                          onChanged: (double r) {
                            setState(() => _radiusKm = r);
                            _loadStations();
                          },
                          options: const <KontakTabOption<double>>[
                            KontakTabOption<double>(value: 3, label: '3 km'),
                            KontakTabOption<double>(value: 5, label: '5 km'),
                            KontakTabOption<double>(value: 10, label: '10 km'),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      KontakModeChips<NearbySort>(
                        selected: _sort,
                        onChanged: (NearbySort s) => setState(() => _sort = s),
                        options: const <KontakTabOption<NearbySort>>[
                          KontakTabOption<NearbySort>(
                            value: NearbySort.cheapest,
                            label: 'Ucuz',
                          ),
                          KontakTabOption<NearbySort>(
                            value: NearbySort.nearest,
                            label: 'Yakın',
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        _SourceBanner(
          feed: feed,
          loading: _loadingFeed,
          hasProvince: _province != null,
        ),
        if (_locationError != null) ...<Widget>[
          const SizedBox(height: 8),
          _InfoBox(
            icon: Icons.location_off_outlined,
            text: _locationError!.message,
            color: t.danger,
            background: t.dangerBg,
            actionLabel: _locationError!.canOpenSettings ? 'Ayarları Aç' : null,
            onAction: () =>
                ref.read(deviceLocationServiceProvider).openSettings(),
          ),
        ],
        if (_stationError != null) ...<Widget>[
          const SizedBox(height: 8),
          _InfoBox(
            icon: Icons.cloud_off_outlined,
            text: _stationError!,
            color: t.danger,
            background: t.dangerBg,
            actionLabel: 'Tekrar Dene',
            onAction: _loadStations,
          ),
        ],
        const SizedBox(height: 10),
        if (_loadingStations)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_location == null && _locationError == null)
          const KontakEmptyState(
            icon: Icons.local_gas_station_outlined,
            title: 'Çevrendeki istasyonları gör',
            subtitle:
                'Konumunu kullanarak yakındaki istasyonları, mesafeyi ve '
                'bilinen fiyatları listeleyelim. Konumun cihazında kalır; '
                'dış servise yalnızca ~1 km hassasiyetle gönderilir.',
          )
        else if (_stations != null && quotes.isEmpty)
          KontakEmptyState(
            icon: Icons.search_off,
            title: 'Bu yarıçapta istasyon bulunamadı',
            subtitle: 'Arama yarıçapını genişletmeyi deneyin.',
            actionLabel: _radiusKm < 10 ? '10 km içinde ara' : null,
            onAction: _radiusKm < 10
                ? () {
                    setState(() => _radiusKm = 10);
                    _loadStations();
                  }
                : null,
          )
        else ...<Widget>[
          if (spread > 0.01)
            _InfoBox(
              icon: Icons.savings_outlined,
              text:
                  'En ucuz ile en pahalı istasyon arasında 1 depo '
                  '(${TrFormatters.liters(tankCap)}) farkı: '
                  '${TrFormatters.currency(spread)}',
              color: t.positive,
              background: t.positiveBg,
            ),
          if (spread > 0.01) const SizedBox(height: 8),
          for (int i = 0; i < quotes.length; i++)
            _StationTile(
              quote: quotes[i],
              rank: i + 1,
              isBest:
                  _sort == NearbySort.cheapest && i == 0 && quotes[i].hasPrice,
              tankCap: tankCap,
              onDirections: () => _openDirections(quotes[i].station),
            ),
          if (_stations != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 12),
              child: Text(
                'İstasyon konumları: ${_stations!.attribution}. '
                'Dağıtıcı il fiyatı istasyondaki pompa fiyatından küçük '
                'farklılık gösterebilir.',
                style: TextStyle(fontSize: 11, color: t.hintInk),
              ),
            ),
        ],
        if (provinceList.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            '$_province — Dağıtıcı Fiyatları (${_product.label})',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: t.subInk,
            ),
          ),
          const SizedBox(height: 6),
          for (final DistributorPrice p in provinceList)
            Card(
              child: ListTile(
                dense: true,
                title: Text(
                  p.brand,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'Depo: ${TrFormatters.currency(p.priceFor(_product)! * tankCap)}',
                  style: const TextStyle(fontFeatures: AppTheme.tabularNums),
                ),
                trailing: Text(
                  TrFormatters.unitPrice(p.priceFor(_product)!),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontFeatures: AppTheme.tabularNums,
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _SourceBanner extends StatelessWidget {
  const _SourceBanner({
    required this.feed,
    required this.loading,
    required this.hasProvince,
  });

  final ProvincePriceFeed feed;
  final bool loading;
  final bool hasProvince;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final String text = loading
        ? 'Fiyatlar yükleniyor…'
        : !hasProvince
        ? 'Fiyat kaynağı: il seçin veya konumunuzu kullanın.'
        : feed.available
        ? '${feed.sourceLabel}'
              '${feed.asOf != null ? ' • ${TrFormatters.dateTime(feed.asOf!.toLocal())}' : ''}'
        : feed.sourceLabel;
    return Row(
      children: <Widget>[
        Icon(
          feed.available ? Icons.check_circle_outline : Icons.info_outline,
          size: 15,
          color: feed.available ? t.positive : t.hintInk,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 11.5, color: t.subInk)),
        ),
      ],
    );
  }
}

class _InfoBox extends StatelessWidget {
  const _InfoBox({
    required this.icon,
    required this.text,
    required this.color,
    required this.background,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final Color color;
  final Color background;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

class _StationTile extends StatelessWidget {
  const _StationTile({
    required this.quote,
    required this.rank,
    required this.isBest,
    required this.tankCap,
    required this.onDirections,
  });

  final StationPriceQuote quote;
  final int rank;
  final bool isBest;
  final double tankCap;
  final VoidCallback onDirections;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final FuelStation s = quote.station;
    final String distance = s.distanceKm < 1
        ? '${(s.distanceKm * 1000).round()} m'
        : '${TrFormatters.decimal(s.distanceKm, fractionDigits: 1)} km';
    final String sourceText =
        quote.source == PriceSource.userReceipt && quote.observedAt != null
        ? '${quote.source.label} • ${TrFormatters.shortDate(quote.observedAt!)}'
        : quote.source.label;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onDirections,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: <Widget>[
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isBest ? t.positive : t.muted,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    '$rank',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      color: isBest ? Colors.white : t.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        s.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: t.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${s.brand ?? 'Marka bilinmiyor'} • $distance',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: t.subInk),
                      ),
                      Text(
                        sourceText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: quote.source == PriceSource.unknown
                              ? t.hintInk
                              : quote.source == PriceSource.userReceipt
                              ? t.accent
                              : t.positive,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text(
                      quote.hasPrice
                          ? TrFormatters.unitPrice(quote.unitPrice!)
                          : '—',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: isBest ? t.positive : t.ink,
                        fontFeatures: AppTheme.tabularNums,
                      ),
                    ),
                    Icon(Icons.directions_outlined, size: 18, color: t.subInk),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Anahtar asla düz metin olarak geri gösterilmez; yalnızca "kayıtlı" durumu ve silme sunulur.
class _ApiKeyDialog extends StatefulWidget {
  const _ApiKeyDialog({required this.hasKey, required this.service});

  final bool hasKey;
  final RegionalFuelPricesService service;

  @override
  State<_ApiKeyDialog> createState() => _ApiKeyDialogState();
}

class _ApiKeyDialogState extends State<_ApiKeyDialog> {
  final TextEditingController _ctrl = TextEditingController();
  bool _obscure = true;
  bool _busy = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save(String? value) async {
    setState(() => _busy = true);
    try {
      await widget.service.saveCollectApiKey(value);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Anahtar kaydedilemedi.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Canlı Fiyat Anahtarı'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            widget.hasKey
                ? 'Cihazınızda şifreli kayıtlı bir CollectAPI anahtarı var. '
                      'Değiştirmek için yenisini girin.'
                : 'İl bazlı canlı dağıtıcı fiyatları için CollectAPI anahtarınızı '
                      'girin. Anahtar Keychain/Keystore içinde şifreli saklanır. '
                      'Filo kullanımında anahtarı sunucuda tutmanız önerilir.',
            style: const TextStyle(fontSize: 12.5),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _ctrl,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: widget.hasKey ? 'Yeni anahtar' : 'API anahtarı',
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Göster' : 'Gizle',
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
        ],
      ),
      actions: <Widget>[
        if (widget.hasKey)
          TextButton(
            onPressed: _busy ? null : () => _save(null),
            child: const Text('Anahtarı Sil'),
          ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _busy || _ctrl.text.trim().isEmpty
              ? null
              : () => _save(_ctrl.text),
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}
