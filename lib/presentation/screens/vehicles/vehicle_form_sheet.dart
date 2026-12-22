import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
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
  return showModalBottomSheet<Vehicle>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _VehicleFormSheet(existing: existing),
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
  late FuelType _fuelType;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final Vehicle? v = widget.existing;
    _nameCtrl = TextEditingController(text: v?.name ?? '');
    _plateCtrl = TextEditingController(text: v?.plate ?? '');
    _initialKmCtrl = TextEditingController(
      text: TrFormatters.integer(v?.initialKm ?? 0),
    );
    _capacityCtrl = TextEditingController(
      text: v?.tankCapacityLiters == null
          ? ''
          : TrFormatters.decimal(v!.tankCapacityLiters!),
    );
    _fuelType = v?.fuelType ?? FuelType.diesel;
  }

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

    if (_saving) return;
    setState(() => _saving = true);
    try {
      final FleetController fleet = ref.read(fleetControllerProvider.notifier);
      final Vehicle? existing = widget.existing;
      if (existing != null) {
        await fleet.updateVehicle(
          vehicleId: existing.id,
          name: _nameCtrl.text,
          plate: _plateCtrl.text,
          fuelType: _fuelType,
          initialKm: initialKm,
          tankCapacityLiters: capacity,
        );
        if (!mounted) return;
        Navigator.of(context).pop(existing);
        return;
      }
      final Vehicle created = await fleet.addVehicle(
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Araç kaydedilemedi. Tekrar deneyin.')),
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
                _isEdit ? 'Aracı Düzenle' : 'Yeni Araç',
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
                maxLength: 12,
                // Plaka yalnızca Latin harf, rakam ve boşluk içerir (dosya adı
                // ve PDF'de güvenli; "34/AB" gibi yol karakterleri engellenir)
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 ]')),
                ],
                validator: (String? v) => (v == null || v.trim().length < 4)
                    ? 'Geçerli bir plaka giriniz.'
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Plaka',
                  hintText: '34 ABC 123',
                  counterText: '',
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
                crossAxisAlignment: CrossAxisAlignment.start,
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
                      // Düzenlemede bu alan aracın güncel kadranı değil,
                      // takibe başlandığı km'dir; etiket bunu açıkça söyler.
                      decoration: InputDecoration(
                        labelText: _isEdit ? 'Başlangıç KM' : 'Mevcut KM',
                        helperText: _isEdit ? 'Takibe başladığınız km' : null,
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
                    : Text(_isEdit ? 'Güncelle' : 'Kaydet'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
