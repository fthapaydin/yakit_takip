import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/expense_and_reminder.dart';
import '../../../domain/entities/vehicle.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/kontak_widgets.dart';

/// V10 — Gider ekleme ve düzenleme formu (geçmiş tarihli kayıt destekli).
Future<void> showExpenseFormSheet(
  BuildContext context, {
  required Vehicle vehicle,
  required int currentKm,
  VehicleExpense? existing,
}) {
  return showKontakSheet<void>(
    context,
    (_) => _ExpenseFormSheet(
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
  bool _saved = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final VehicleExpense? e = widget.existing;
    _category = e?.category ?? ExpenseCategory.maintenance;
    _titleCtrl = TextEditingController(
      text: e?.displayTitle ?? _category.label,
    );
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

  /// Seçilip kaydedilmeyen fiş fotoğrafı cihazda bırakılmaz.
  void _discardUnsavedReceipt() {
    final String? path = _receiptPath;
    if (_saved || path == null || path == widget.existing?.receiptImagePath) {
      return;
    }
    try {
      final File f = File(path);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {
      // Silinemeyen geçici dosya akışı bozmaz
    }
  }

  Future<void> _pickReceipt() async {
    try {
      final String? picked = await ref
          .read(odometerOcrServiceProvider)
          .pickOnlyReceiptImage(source: ImageSource.gallery);
      if (picked == null) return;
      if (!mounted) {
        File(picked).deleteSync();
        return;
      }
      _discardUnsavedReceipt();
      setState(() => _receiptPath = picked);
    } catch (_) {
      if (mounted) setState(() => _error = tr('Fotoğraf eklenemedi.'));
    }
  }

  @override
  void dispose() {
    _discardUnsavedReceipt();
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
      setState(() => _error = tr('Tutar en az 1,00 ₺ olmalı.'));
      return;
    }
    final int? km = TrFormatters.parseInteger(_kmCtrl.text);
    setState(() {
      _saving = true;
      _error = null;
    });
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
      _saved = true;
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
      title: _isEdit ? tr('Gideri düzenle') : tr('Gider ekle'),
      error: _error,
      submitLabel: _isEdit ? tr('Güncelle') : tr('Kaydet'),
      busy: _saving,
      onSubmit: _save,
      children: <Widget>[
        DropdownButtonFormField<ExpenseCategory>(
          initialValue: _category,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('Kategori')),
          items: <DropdownMenuItem<ExpenseCategory>>[
            for (final ExpenseCategory c in ExpenseCategory.values)
              DropdownMenuItem<ExpenseCategory>(
                value: c,
                child: Text(c.label, overflow: TextOverflow.ellipsis),
              ),
          ],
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
        TextField(
          controller: _titleCtrl,
          maxLength: 80,
          decoration: InputDecoration(labelText: tr('Başlık'), counterText: ''),
        ),
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [TrDecimalInputFormatter(maxIntegerDigits: 8)],
                decoration: InputDecoration(
                  labelText: tr('Tutar'),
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
                decoration: InputDecoration(
                  labelText: tr('Sayaç'),
                  suffixText: 'km',
                ),
              ),
            ),
          ],
        ),
        PickerField(
          label: tr('Tarih'),
          value: TrFormatters.dateTime(_recordedAt, includeTime: false),
          onTap: _pickDate,
        ),
        TextField(
          controller: _notesCtrl,
          maxLength: 500,
          decoration: InputDecoration(labelText: tr('Not'), counterText: ''),
        ),
        if (!_isEdit)
          OutlinedButton(
            onPressed: _saving ? null : _pickReceipt,
            child: Text(
              _receiptPath == null ? tr('Fiş ekle') : tr('Fişi değiştir'),
            ),
          ),
      ],
    );
  }
}
