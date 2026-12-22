import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/expense_and_reminder.dart';
import '../../../domain/entities/vehicle.dart';
import '../../providers/fleet_provider.dart';

/// V10 — Gider ekleme ve düzenleme formu (geçmiş tarihli kayıt destekli).
Future<void> showExpenseFormSheet(
  BuildContext context, {
  required Vehicle vehicle,
  required int currentKm,
  VehicleExpense? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _ExpenseFormSheet(
      vehicle: vehicle,
      currentKm: currentKm,
      existing: existing,
    ),
  );
}

class _ExpenseFormSheet extends ConsumerStatefulWidget {
  const _ExpenseFormSheet({
    required this.vehicle,
    required this.currentKm,
    this.existing,
  });

  final Vehicle vehicle;
  final int currentKm;
  final VehicleExpense? existing;

  @override
  ConsumerState<_ExpenseFormSheet> createState() => _ExpenseFormSheetState();
}

class _ExpenseFormSheetState extends ConsumerState<_ExpenseFormSheet> {
  late ExpenseCategory _category;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _kmCtrl;
  late final TextEditingController _notesCtrl;
  late DateTime _recordedAt;
  String? _receiptPath;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final VehicleExpense? e = widget.existing;
    _category = e?.category ?? ExpenseCategory.maintenance;
    _titleCtrl = TextEditingController(text: e?.title ?? _category.label);
    _amountCtrl = TextEditingController(
      text: e == null ? '' : TrFormatters.decimal(e.amount),
    );
    final int? km = e == null ? widget.currentKm : e.odometerKm;
    _kmCtrl = TextEditingController(
      text: km == null ? '' : TrFormatters.integer(km),
    );
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _recordedAt = e?.recordedAt ?? DateTime.now();
    _receiptPath = e?.receiptImagePath;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _kmCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _recordedAt.isAfter(now) ? now : _recordedAt,
      firstDate: DateTime(now.year - 10, now.month, now.day),
      lastDate: now,
      helpText: 'Masraf Tarihi',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _recordedAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _recordedAt.hour,
        _recordedAt.minute,
      );
      if (_recordedAt.isAfter(now)) _recordedAt = now;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final double? amount = TrFormatters.parseDecimal(_amountCtrl.text);
    if (amount == null || amount < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Geçerli bir tutar giriniz.')),
      );
      return;
    }
    final int? km = TrFormatters.parseInteger(_kmCtrl.text);
    setState(() => _saving = true);
    try {
      final FleetController fleet = ref.read(fleetControllerProvider.notifier);
      if (_isEdit) {
        await fleet.updateExpense(
          expenseId: widget.existing!.id,
          vehicleId: widget.vehicle.id,
          category: _category,
          title: _titleCtrl.text,
          amount: amount,
          recordedAt: _recordedAt,
          odometerKm: km,
          notes: _notesCtrl.text,
        );
      } else {
        await fleet.addExpense(
          vehicleId: widget.vehicle.id,
          category: _category,
          title: _titleCtrl.text,
          amount: amount,
          odometerKm: km,
          notes: _notesCtrl.text,
          receiptImagePath: _receiptPath,
          recordedAt: _recordedAt,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Masraf kaydedilemedi. Tekrar deneyin.')),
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              _isEdit ? 'Gideri Düzenle' : 'Gider Ekle',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: t.ink,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<ExpenseCategory>(
              initialValue: _category,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Kategori'),
              items: ExpenseCategory.values
                  .map(
                    (ExpenseCategory c) => DropdownMenuItem<ExpenseCategory>(
                      value: c,
                      child: Text(c.label, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(growable: false),
              onChanged: (ExpenseCategory? val) {
                if (val == null) return;
                setState(() {
                  // Kullanıcı başlığı değiştirmediyse kategori adıyla eşitle
                  if (_titleCtrl.text.trim() == _category.label ||
                      _titleCtrl.text.trim().isEmpty) {
                    _titleCtrl.text = val.label;
                  }
                  _category = val;
                });
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _titleCtrl,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'Başlık',
                counterText: '',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      TrDecimalInputFormatter(maxIntegerDigits: 8),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Tutar',
                      hintText: '4.500,00',
                      suffixText: '₺',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _kmCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [TrIntegerInputFormatter()],
                    decoration: const InputDecoration(
                      labelText: 'Kadran',
                      suffixText: 'km',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: _pickDate,
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Tarih',
                  suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                ),
                child: Text(
                  TrFormatters.shortDate(_recordedAt),
                  style: const TextStyle(fontFeatures: AppTheme.tabularNums),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesCtrl,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Not',
                counterText: '',
              ),
            ),
            if (!_isEdit) ...<Widget>[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _saving
                    ? null
                    : () async {
                        final String? saved = await ref
                            .read(odometerOcrServiceProvider)
                            .pickOnlyReceiptImage(source: ImageSource.gallery);
                        if (saved != null && mounted) {
                          setState(() => _receiptPath = saved);
                        }
                      },
                icon: Icon(
                  _receiptPath != null
                      ? Icons.check_circle_outline
                      : Icons.receipt_long_outlined,
                  size: 18,
                ),
                label: Text(
                  _receiptPath != null ? 'Fiş Eklendi' : 'Fiş / Fatura Ekle',
                ),
              ),
            ],
            const SizedBox(height: 14),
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
    );
  }
}
