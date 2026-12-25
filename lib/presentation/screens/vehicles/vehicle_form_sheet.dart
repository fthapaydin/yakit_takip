import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/validators/input_limits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../core/formatters/tr_input_formatters.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/vehicle.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/kontak_widgets.dart';

Future<Vehicle?> showAddVehicleSheet(BuildContext context) =>
    showVehicleFormSheet(context);

/// V10 — [existing] verilirse düzenleme modunda açılır.
Future<Vehicle?> showVehicleFormSheet(
  BuildContext context, {
  Vehicle? existing,
}) {
  return showKontakSheet<Vehicle>(
    context,
    (_) => _VehicleFormSheet(existing: existing),
  );
}

class _VehicleFormSheet extends ConsumerStatefulWidget {
  const _VehicleFormSheet({this.existing});

  final Vehicle? existing;

  @override
  ConsumerState<_VehicleFormSheet> createState() => _VehicleFormSheetState();
}

class _VehicleFormSheetState extends ConsumerState<_VehicleFormSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _plateCtrl;
  late final TextEditingController _initialKmCtrl;
  late final TextEditingController _capacityCtrl;
  late final TextEditingController _budgetCtrl;
  late VehicleKind _kind;
  late FuelType _fuelType;

  /// Kullanıcı yakıtı kendisi seçtiyse araç türü onu değiştirmez.
  bool _fuelPicked = false;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final Vehicle? v = widget.existing;
    _nameCtrl = TextEditingController(text: v?.name ?? '');
    _plateCtrl = TextEditingController(text: v?.plate ?? '');
    _initialKmCtrl = TextEditingController(
      text: v == null ? '' : TrFormatters.integer(v.initialKm),
    );
    _capacityCtrl = TextEditingController(
      text: v?.tankCapacityLiters == null
          ? ''
          : TrFormatters.decimal(v!.tankCapacityLiters!),
    );
    _budgetCtrl = TextEditingController(
      text: v?.monthlyBudget == null
          ? ''
          : TrFormatters.decimal(v!.monthlyBudget!),
    );
    _kind = v?.kind ?? VehicleKind.car;
    _fuelType = v?.fuelType ?? FuelType.diesel;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _plateCtrl.dispose();
    _initialKmCtrl.dispose();
    _capacityCtrl.dispose();
    _budgetCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final int initialKm = TrFormatters.parseInteger(_initialKmCtrl.text) ?? 0;
    final double? capacity = _capacityCtrl.text.trim().isEmpty
        ? null
        : TrFormatters.parseDecimal(_capacityCtrl.text);
    final double? budget = TrFormatters.parseDecimal(_budgetCtrl.text);

    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final FleetController fleet = ref.read(fleetControllerProvider.notifier);
      final Vehicle? existing = widget.existing;
      if (existing != null) {
        await fleet.updateVehicle(
          vehicleId: existing.id,
          name: _nameCtrl.text,
          plate: _plateCtrl.text,
          kind: _kind,
          fuelType: _fuelType,
          initialKm: initialKm,
          tankCapacityLiters: capacity,
          monthlyBudget: budget,
        );
        if (!mounted) return;
        Navigator.of(context).pop(existing);
        return;
      }
      final Vehicle created = await fleet.addVehicle(
        name: _nameCtrl.text,
        plate: _plateCtrl.text,
        kind: _kind,
        fuelType: _fuelType,
        initialKm: initialKm,
        tankCapacityLiters: capacity,
        monthlyBudget: budget,
      );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = tr('Kaydedilemedi, tekrar deneyin.'));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: SheetBody(
        title: _isEdit ? tr('Aracı düzenle') : tr('Araç ekle'),
        error: _error,
        submitLabel: _isEdit ? tr('Güncelle') : tr('Kaydet'),
        busy: _saving,
        onSubmit: _save,
        children: <Widget>[
          KontakTrackTabs<VehicleKind>(
            selected: _kind,
            onChanged: (VehicleKind next) => setState(() {
              _kind = next;
              if (_isEdit || _fuelPicked) return;
              _fuelType = next == VehicleKind.motorcycle
                  ? FuelType.gasoline
                  : FuelType.diesel;
            }),
            options: <KontakTabOption<VehicleKind>>[
              for (final VehicleKind k in VehicleKind.values)
                KontakTabOption<VehicleKind>(value: k, label: k.label),
            ],
          ),
          TextFormField(
            controller: _plateCtrl,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.characters,
            maxLength: InputLimits.plate,
            // Plaka yalnızca Latin harf, rakam ve boşluk içerir (dosya adı
            // ve PDF'de güvenli; "34/AB" gibi yol karakterleri engellenir)
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 ]')),
            ],
            validator: (String? v) => (v == null || v.trim().length < 4)
                ? tr('Geçerli bir plaka girin.')
                : null,
            decoration: InputDecoration(
              labelText: tr('Plaka'),
              counterText: '',
            ),
          ),
          TextFormField(
            controller: _nameCtrl,
            inputFormatters: limitTo(InputLimits.vehicleName),
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            validator: (String? v) => (v == null || v.trim().length < 2)
                ? tr('Marka ve model girin.')
                : null,
            decoration: InputDecoration(labelText: tr('Marka, model')),
          ),
          KontakModeChips<FuelType>(
            selected: _fuelType,
            onChanged: (FuelType next) => setState(() {
              _fuelType = next;
              _fuelPicked = true;
            }),
            options: <KontakTabOption<FuelType>>[
              for (final FuelType f in FuelType.values)
                KontakTabOption<FuelType>(value: f, label: f.label),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: TextFormField(
                  controller: _initialKmCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [TrIntegerInputFormatter()],
                  validator: (String? v) => TrFormatters.parseInteger(v) == null
                      ? tr('Km girin.')
                      : null,
                  // Düzenlemede bu alan aracın güncel sayacı değil,
                  // takibe başlandığı km'dir; etiket bunu açıkça söyler.
                  decoration: InputDecoration(
                    labelText: _isEdit ? tr('Başlangıç km') : tr('Sayaç'),
                    suffixText: 'km',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _capacityCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    TrDecimalInputFormatter(maxIntegerDigits: 4),
                  ],
                  decoration: InputDecoration(
                    labelText: _fuelType == FuelType.electric
                        ? tr('Batarya')
                        : tr('Depo'),
                    suffixText: _fuelType.unitSymbol,
                  ),
                ),
              ),
            ],
          ),
          TextFormField(
            controller: _budgetCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [TrDecimalInputFormatter(maxIntegerDigits: 8)],
            decoration: InputDecoration(
              labelText: tr('Aylık bütçe (isteğe bağlı)'),
              suffixText: '₺',
            ),
          ),
        ],
      ),
    );
  }
}
