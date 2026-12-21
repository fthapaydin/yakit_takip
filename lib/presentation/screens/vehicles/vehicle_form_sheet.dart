import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/vehicle.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/kontak_widgets.dart';

Future<Vehicle?> showAddVehicleSheet(BuildContext context) {
  return showModalBottomSheet<Vehicle>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => const _VehicleFormSheet(),
  );
}

class _VehicleFormSheet extends ConsumerStatefulWidget {
  const _VehicleFormSheet();

  @override
  ConsumerState<_VehicleFormSheet> createState() => _VehicleFormSheetState();
}

class _VehicleFormSheetState extends ConsumerState<_VehicleFormSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _plateCtrl = TextEditingController();
  final TextEditingController _initialKmCtrl = TextEditingController(text: '0');
  final TextEditingController _capacityCtrl = TextEditingController();
  FuelType _fuelType = FuelType.diesel;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _plateCtrl.dispose();
    _initialKmCtrl.dispose();
    _capacityCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final int initialKm = TrFormatters.parseInteger(_initialKmCtrl.text) ?? 0;
    final double? capacity = _capacityCtrl.text.trim().isEmpty
        ? null
        : TrFormatters.parseDecimal(_capacityCtrl.text);

    setState(() => _saving = true);
    try {
      final Vehicle created =
          await ref.read(fleetControllerProvider.notifier).addVehicle(
                name: _nameCtrl.text,
                plate: _plateCtrl.text,
                fuelType: _fuelType,
                initialKm: initialKm,
                tankCapacityLiters: capacity,
              );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Yeni Araç',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: t.ink,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameCtrl,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                validator: (String? v) => (v == null || v.trim().length < 2)
                    ? 'Marka ve model giriniz.'
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Marka / Model',
                  hintText: 'VW Passat 2.0 TDI',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _plateCtrl,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.characters,
                validator: (String? v) => (v == null || v.trim().length < 4)
                    ? 'Geçerli bir plaka giriniz.'
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Plaka',
                  hintText: '34 ABC 123',
                ),
              ),
              const SizedBox(height: 12),
              KontakModeChips<FuelType>(
                selected: _fuelType,
                onChanged: (FuelType next) => setState(() => _fuelType = next),
                options: FuelType.values
                    .map(
                      (FuelType f) =>
                          KontakTabOption<FuelType>(value: f, label: f.label),
                    )
                    .toList(growable: false),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextFormField(
                      controller: _initialKmCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [TrIntegerInputFormatter()],
                      validator: (String? v) =>
                          TrFormatters.parseInteger(v) == null
                              ? 'KM giriniz.'
                              : null,
                      decoration: const InputDecoration(
                        labelText: 'Mevcut KM',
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
                        labelText: 'Depo',
                        hintText: '60,00',
                        suffixText: _fuelType.unitSymbol,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Kaydet'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
