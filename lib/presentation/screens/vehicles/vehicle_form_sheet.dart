import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/vehicle.dart';
import '../../providers/fleet_provider.dart';

Future<Vehicle?> showAddVehicleSheet(BuildContext context) {
  return showModalBottomSheet<Vehicle>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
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
              const Text(
                'Yeni Araç Tanımla',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Şahsi aracınızı veya takip etmek istediğiniz şirket aracını ekleyin.',
                style: TextStyle(fontSize: 13, color: AppColors.inkSecondary),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameCtrl,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                validator: (String? v) => (v == null || v.trim().length < 2)
                    ? 'Araç marka/model adını giriniz.'
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Araç Marka / Model',
                  hintText: 'Örn. VW Passat 2.0 TDI',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _plateCtrl,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.characters,
                validator: (String? v) => (v == null || v.trim().length < 4)
                    ? 'Geçerli bir plaka giriniz.'
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Plaka',
                  hintText: 'Örn. 34 ABC 123',
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Yakıt Türü',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkSecondary,
                ),
              ),
              const SizedBox(height: 6),
              SegmentedButton<FuelType>(
                segments: FuelType.values
                    .map(
                      (FuelType t) => ButtonSegment<FuelType>(
                        value: t,
                        label: Text(t.label),
                      ),
                    )
                    .toList(growable: false),
                selected: <FuelType>{_fuelType},
                onSelectionChanged: (Set<FuelType> next) {
                  setState(() => _fuelType = next.first);
                },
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
                              ? 'Geçerli KM giriniz.'
                              : null,
                      decoration: const InputDecoration(
                        labelText: 'Mevcut KM',
                        suffixText: 'km',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _capacityCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        TrDecimalInputFormatter(maxIntegerDigits: 4),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Depo (Opsiyonel)',
                        hintText: '60,00',
                        suffixText: 'L',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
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
                    : const Text('Aracı Kaydet'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
