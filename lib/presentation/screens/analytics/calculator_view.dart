import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../core/formatters/tr_input_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/services/trip_calculator.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/wide_layout.dart';

/// Hesaplayıcı. Alanlar yalnızca aracın kendi kayıtlarından dolar;
/// kayıt yoksa boş kalır, örnek değer yazılmaz.
class CalculatorView extends StatefulWidget {
  const CalculatorView({super.key, required this.fleet});

  final FleetState fleet;

  @override
  State<CalculatorView> createState() => _CalculatorViewState();
}

class _CalculatorViewState extends State<CalculatorView> {
  TripMode _mode = TripMode.trip;
  int _passengers = 1;
  double _tankPercent = 25;

  final TextEditingController _cons = TextEditingController();
  final TextEditingController _price = TextEditingController();
  final TextEditingController _tank = TextEditingController();
  final TextEditingController _distance = TextEditingController();
  final TextEditingController _budget = TextEditingController();
  final TextEditingController _hike = TextEditingController();
  final TextEditingController _startKm = TextEditingController();
  final TextEditingController _endKm = TextEditingController();
  final TextEditingController _extra = TextEditingController();
  final TextEditingController _revenue = TextEditingController();

  /// Araç verisinin hangi araç için yazıldığı.
  String? _filledFor;

  Vehicle? get _vehicle => widget.fleet.selectedVehicle;
  String get _unit => _vehicle?.fuelType.unitSymbol ?? 'L';

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  @override
  void didUpdateWidget(CalculatorView old) {
    super.didUpdateWidget(old);
    _prefill();
  }

  /// Araç değişince önceki aracın tüketim, fiyat ve deposu silinir.
  void _prefill() {
    final Vehicle? v = _vehicle;
    if (v == null || widget.fleet.isLoading || _filledFor == v.id) return;
    _filledFor = v.id;
    final FleetState f = widget.fleet;
    String dec(double? d) => d == null ? '' : TrFormatters.decimal(d);
    _cons.text = dec(f.summary.averageConsumptionPer100Km);
    _price.text = dec(f.entries.isEmpty ? null : f.entries.last.pricePerLiter);
    _tank.text = dec(v.tankCapacityLiters);
    _startKm.text = f.entries.isEmpty
        ? ''
        : TrFormatters.integer(f.currentVehicleKm);
  }

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _cons,
      _price,
      _tank,
      _distance,
      _budget,
      _hike,
      _startKm,
      _endKm,
      _extra,
      _revenue,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  double _d(TextEditingController c) => TrFormatters.parseDecimal(c.text) ?? 0;
  int _i(TextEditingController c) => TrFormatters.parseInteger(c.text) ?? 0;

  Widget _dec(
    TextEditingController c,
    String label,
    String suffix, {
    int digits = 4,
  }) => TextField(
    controller: c,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [TrDecimalInputFormatter(maxIntegerDigits: digits)],
    onChanged: (_) => setState(() {}),
    decoration: InputDecoration(labelText: label, suffixText: suffix),
  );

  Widget _int(TextEditingController c, String label) => TextField(
    controller: c,
    keyboardType: TextInputType.number,
    inputFormatters: [TrIntegerInputFormatter()],
    onChanged: (_) => setState(() {}),
    decoration: InputDecoration(labelText: label, suffixText: 'km'),
  );

  Widget _pair(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Expanded(child: a),
      const SizedBox(width: 10),
      Expanded(child: b),
    ],
  );

  Widget get _consField => _dec(_cons, tr('Tüketim'), '$_unit/100', digits: 3);
  Widget get _priceField => _dec(_price, tr('Birim fiyat'), '₺/$_unit');

  List<Widget> _fields(KontakTokens t) => switch (_mode) {
    TripMode.trip => <Widget>[
      _int(_distance, tr('Mesafe')),
      _pair(_consField, _priceField),
      DropdownButtonFormField<int>(
        initialValue: _passengers,
        decoration: InputDecoration(labelText: tr('Kişi')),
        items: <DropdownMenuItem<int>>[
          for (int i = 1; i <= 8; i++)
            DropdownMenuItem<int>(value: i, child: Text('$i')),
        ],
        onChanged: (int? v) => setState(() => _passengers = v ?? 1),
      ),
    ],
    TripMode.range => <Widget>[
      _dec(_budget, tr('Bütçe'), '₺', digits: 7),
      _pair(_consField, _priceField),
    ],
    TripMode.fill => <Widget>[
      _pair(_dec(_tank, tr('Depo'), _unit), _priceField),
      _tankSlider(t),
    ],
    TripMode.hike => <Widget>[
      _pair(
        _dec(_tank, tr('Depo'), _unit),
        _dec(_hike, tr('Beklenen zam'), '₺/$_unit', digits: 3),
      ),
      _tankSlider(t),
    ],
    TripMode.job => <Widget>[
      _pair(_int(_startKm, tr('Çıkış')), _int(_endKm, tr('Varış'))),
      _pair(_consField, _priceField),
      _pair(
        _dec(_revenue, tr('Gelir'), '₺', digits: 7),
        _dec(_extra, tr('HGS ve diğer'), '₺', digits: 7),
      ),
    ],
  };

  Widget _tankSlider(KontakTokens t) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Text(
        tr('Depoda %{0} var', <Object?>[_tankPercent.round()]),
        style: TextStyle(fontSize: 14.5, color: t.ink),
      ),
      Slider(
        value: _tankPercent,
        max: 95,
        divisions: 19,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        onChanged: (double v) => setState(() => _tankPercent = v),
      ),
    ],
  );

  /// (büyük değer, açıklama) — girdi eksikse null.
  (String, String)? _result() => TripCalculator(
    consumption: _d(_cons),
    price: _d(_price),
    tank: _d(_tank),
    tankPercent: _tankPercent,
    distanceKm: _i(_distance),
    passengers: _passengers,
    budget: _d(_budget),
    hike: _d(_hike),
    startKm: _i(_startKm),
    endKm: _i(_endKm),
    revenue: _d(_revenue),
    extra: _d(_extra),
    unit: _unit,
  ).result(_mode);

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final (String, String)? result = _result();
    final List<Widget> fields = _fields(t);

    return ListView(
      padding:
          const EdgeInsets.fromLTRB(kPageInset, 16, kPageInset, 0) +
          tabListPadding(context),
      children: <Widget>[
        KontakModeChips<TripMode>(
          selected: _mode,
          onChanged: (TripMode m) => setState(() => _mode = m),
          options: <KontakTabOption<TripMode>>[
            KontakTabOption<TripMode>(
              value: TripMode.trip,
              label: tr('Yolculuk'),
            ),
            KontakTabOption<TripMode>(
              value: TripMode.range,
              label: tr('Menzil'),
            ),
            KontakTabOption<TripMode>(value: TripMode.fill, label: tr('Depo')),
            KontakTabOption<TripMode>(
              value: TripMode.hike,
              label: tr('Zam farkı'),
            ),
            KontakTabOption<TripMode>(
              value: TripMode.job,
              label: tr('Sefer kârı'),
            ),
          ],
        ),
        const SizedBox(height: 18),
        for (final Widget f in fields) ...<Widget>[
          f,
          const SizedBox(height: 12),
        ],
        Semantics(
          liveRegion: true,
          child: Container(
            margin: const EdgeInsets.only(top: 6),
            clipBehavior: Clip.antiAlias,
            decoration: heroDecoration(context, radius: kCardRadius),
            child: CustomPaint(
              painter: const DialPainter(),
              child: Container(
                constraints: const BoxConstraints(minHeight: 132),
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (result != null) ...<Widget>[
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          result.$1,
                          style: const TextStyle(
                            color: AppColors.onPetrol,
                            fontSize: 32,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.9,
                            fontFeatures: AppTheme.tabularNums,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      result?.$2 ?? tr('Değerleri yazınca sonuç burada çıkar.'),
                      style: const TextStyle(
                        color: AppColors.onPetrolSub,
                        fontSize: 14,
                        fontFeatures: AppTheme.tabularNums,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
