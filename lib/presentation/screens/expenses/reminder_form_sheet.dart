import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/validators/input_limits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../core/formatters/tr_input_formatters.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/expense_and_reminder.dart';
import '../../../domain/entities/vehicle.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/kontak_widgets.dart';

Future<void> showReminderFormSheet(
  BuildContext context, {
  required Vehicle vehicle,
  required int currentKm,
  ReminderType initialType = ReminderType.periodicService,
}) => showKontakSheet<void>(
  context,
  (_) => _ReminderFormSheet(
    vehicle: vehicle,
    currentKm: currentKm,
    initialType: initialType,
  ),
);

class _ReminderFormSheet extends ConsumerStatefulWidget {
  const _ReminderFormSheet({
    required this.vehicle,
    required this.currentKm,
    required this.initialType,
  });

  final Vehicle vehicle;
  final int currentKm;
  final ReminderType initialType;

  @override
  ConsumerState<_ReminderFormSheet> createState() => _ReminderFormSheetState();
}

class _ReminderFormSheetState extends ConsumerState<_ReminderFormSheet> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _kmCtrl = TextEditingController();
  late ReminderType _type;
  DateTime? _date;
  bool _recurring = true;
  bool _saving = false;
  String? _error;

  bool get _canRepeat =>
      _type.defaultIntervalKm != null || _type.defaultIntervalMonths != null;

  @override
  void initState() {
    super.initState();
    _applyType(widget.initialType);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _kmCtrl.dispose();
    super.dispose();
  }

  void _applyType(ReminderType type) {
    _type = type;
    _titleCtrl.text = type.label;
    final int? km = type.defaultIntervalKm;
    _kmCtrl.text = km == null
        ? ''
        : TrFormatters.integer(widget.currentKm + km);
    final int? months = type.defaultIntervalMonths;
    _date = months == null
        ? null
        : ReminderAdvance.addMonthsClamped(DateTime.now(), months);
  }

  Future<void> _pickDate() async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _date ?? now.add(const Duration(days: 180)),
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 3650)),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final bool repeat = _recurring && _canRepeat;
      await ref
          .read(fleetControllerProvider.notifier)
          .addReminder(
            vehicleId: widget.vehicle.id,
            type: _type,
            title: _titleCtrl.text,
            targetKm: TrFormatters.parseInteger(_kmCtrl.text),
            targetDate: _date,
            intervalKm: repeat ? _type.defaultIntervalKm : null,
            intervalMonths: repeat ? _type.defaultIntervalMonths : null,
          );
      if (mounted) Navigator.of(context).pop();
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
    return SheetBody(
      title: tr('Hatırlatıcı ekle'),
      error: _error,
      submitLabel: tr('Kaydet'),
      busy: _saving,
      onSubmit: _save,
      children: <Widget>[
        DropdownButtonFormField<ReminderType>(
          initialValue: _type,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('Tür')),
          items: <DropdownMenuItem<ReminderType>>[
            for (final ReminderType type in ReminderType.values)
              DropdownMenuItem<ReminderType>(
                value: type,
                child: Text(type.label, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (ReminderType? v) {
            if (v != null) setState(() => _applyType(v));
          },
        ),
        TextField(
          controller: _titleCtrl,
          inputFormatters: limitTo(InputLimits.title),
          decoration: InputDecoration(labelText: tr('Başlık')),
        ),
        TextField(
          controller: _kmCtrl,
          keyboardType: TextInputType.number,
          inputFormatters: [TrIntegerInputFormatter()],
          decoration: InputDecoration(
            labelText: tr('Hedef km'),
            suffixText: 'km',
          ),
        ),
        PickerField(
          label: tr('Hedef tarih'),
          value: _date == null
              ? null
              : TrFormatters.dateTime(_date!, includeTime: false),
          onTap: _pickDate,
          onClear: () => setState(() => _date = null),
        ),
        // Aralığı tanımlı olmayan türde "tekrarla" bir şey yapmıyordu
        if (_canRepeat)
          SwitchRow(
            label: tr('Tamamlanınca yenisini kur'),
            inset: 0,
            value: _recurring,
            onChanged: (bool v) => setState(() => _recurring = v),
          ),
      ],
    );
  }
}
