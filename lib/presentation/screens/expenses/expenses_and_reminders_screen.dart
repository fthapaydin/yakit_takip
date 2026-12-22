import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/expense_and_reminder.dart';
import '../../../domain/entities/vehicle.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/guarded_actions.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/odometer_photo_viewer.dart';
import '../vehicles/vehicle_form_sheet.dart';

class ExpensesAndRemindersView extends ConsumerStatefulWidget {
  const ExpensesAndRemindersView({super.key});

  @override
  ConsumerState<ExpensesAndRemindersView> createState() =>
      _ExpensesAndRemindersViewState();
}

class _ExpensesAndRemindersViewState
    extends ConsumerState<ExpensesAndRemindersView> {
  int _section = 0; // 0: Hatırlatıcılar, 1: Giderler

  Future<void> _showAddReminderSheet(
    BuildContext context,
    Vehicle vehicle,
    int currentKm, {
    ReminderType initialType = ReminderType.periodicService,
  }) async {
    ReminderType selectedType = initialType;
    final TextEditingController titleCtrl = TextEditingController(
      text: initialType.label,
    );
    final TextEditingController targetKmCtrl = TextEditingController(
      text: initialType.defaultIntervalKm != null
          ? TrFormatters.integer(currentKm + initialType.defaultIntervalKm!)
          : '',
    );
    DateTime? targetDate = initialType.defaultIntervalMonths != null
        ? DateTime(
            DateTime.now().year,
            DateTime.now().month + initialType.defaultIntervalMonths!,
            DateTime.now().day,
          )
        : null;
    bool recurring = true;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (BuildContext ctx) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setModalState) {
            final KontakTokens t = KontakTokens.of(ctx);
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'Hatırlatıcı Ekle',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: t.ink,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<ReminderType>(
                      initialValue: selectedType,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Tür'),
                      items: ReminderType.values
                          .map(
                            (ReminderType type) =>
                                DropdownMenuItem<ReminderType>(
                                  value: type,
                                  child: Text(
                                    type.label,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                          )
                          .toList(growable: false),
                      onChanged: (ReminderType? val) {
                        if (val == null) return;
                        setModalState(() {
                          selectedType = val;
                          titleCtrl.text = val.label;
                          targetKmCtrl.text = val.defaultIntervalKm != null
                              ? TrFormatters.integer(
                                  currentKm + val.defaultIntervalKm!,
                                )
                              : '';
                          targetDate = val.defaultIntervalMonths != null
                              ? DateTime(
                                  DateTime.now().year,
                                  DateTime.now().month +
                                      val.defaultIntervalMonths!,
                                  DateTime.now().day,
                                )
                              : null;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(labelText: 'Başlık'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: targetKmCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [TrIntegerInputFormatter()],
                      decoration: const InputDecoration(
                        labelText: 'Hedef KM',
                        suffixText: 'km',
                      ),
                    ),
                    const SizedBox(height: 8),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: const Icon(Icons.event_outlined, size: 19),
                      title: Text(
                        targetDate != null
                            ? TrFormatters.dateTime(
                                targetDate!,
                                includeTime: false,
                              )
                            : 'Hedef Tarih Seçilmedi',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          TextButton(
                            onPressed: () async {
                              final DateTime? picked = await showDatePicker(
                                context: ctx,
                                initialDate:
                                    targetDate ??
                                    DateTime.now().add(
                                      const Duration(days: 180),
                                    ),
                                firstDate: DateTime.now().subtract(
                                  const Duration(days: 365),
                                ),
                                lastDate: DateTime.now().add(
                                  const Duration(days: 3650),
                                ),
                              );
                              if (picked != null) {
                                setModalState(() => targetDate = picked);
                              }
                            },
                            child: const Text('Seç'),
                          ),
                          if (targetDate != null)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () =>
                                  setModalState(() => targetDate = null),
                              icon: const Icon(Icons.clear, size: 17),
                            ),
                        ],
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: recurring,
                      activeThumbColor: t.accent,
                      title: const Text(
                        'Periyodik Yenile',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onChanged: (bool v) => setModalState(() => recurring = v),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () async {
                        final int? tKm = TrFormatters.parseInteger(
                          targetKmCtrl.text,
                        );
                        try {
                          await ref
                              .read(fleetControllerProvider.notifier)
                              .addReminder(
                                vehicleId: vehicle.id,
                                type: selectedType,
                                title: titleCtrl.text,
                                targetKm: tKm,
                                targetDate: targetDate,
                                intervalKm: recurring
                                    ? selectedType.defaultIntervalKm
                                    : null,
                                intervalMonths: recurring
                                    ? selectedType.defaultIntervalMonths
                                    : null,
                              );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        } on AppException catch (e) {
                          if (!ctx.mounted) return;
                          ScaffoldMessenger.of(ctx)
                              .showSnackBar(SnackBar(content: Text(e.message)));
                        }
                      },
                      child: const Text('Kaydet'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showAddExpenseSheet(
    BuildContext context,
    Vehicle vehicle,
    int currentKm,
  ) async {
    ExpenseCategory category = ExpenseCategory.maintenance;
    final TextEditingController titleCtrl = TextEditingController(
      text: category.label,
    );
    final TextEditingController amountCtrl = TextEditingController();
    final TextEditingController kmCtrl = TextEditingController(
      text: TrFormatters.integer(currentKm),
    );
    final TextEditingController notesCtrl = TextEditingController();
    String? receiptPath;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (BuildContext ctx) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Text(
                      'Gider Ekle',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<ExpenseCategory>(
                      initialValue: category,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Kategori'),
                      items: ExpenseCategory.values
                          .map(
                            (ExpenseCategory c) =>
                                DropdownMenuItem<ExpenseCategory>(
                                  value: c,
                                  child: Text(
                                    c.label,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                          )
                          .toList(growable: false),
                      onChanged: (ExpenseCategory? val) {
                        if (val == null) return;
                        setModalState(() {
                          category = val;
                          titleCtrl.text = val.label;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(labelText: 'Başlık'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: TextField(
                            controller: amountCtrl,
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
                            controller: kmCtrl,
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
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(labelText: 'Not'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final String? saved = await ref
                            .read(odometerOcrServiceProvider)
                            .pickOnlyReceiptImage(source: ImageSource.gallery);
                        if (saved != null) {
                          setModalState(() => receiptPath = saved);
                        }
                      },
                      icon: Icon(
                        receiptPath != null
                            ? Icons.check_circle_outline
                            : Icons.receipt_long_outlined,
                        size: 18,
                      ),
                      label: Text(
                        receiptPath != null
                            ? 'Fiş Eklendi'
                            : 'Fiş / Fatura Ekle',
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: () async {
                        final double? amount = TrFormatters.parseDecimal(
                          amountCtrl.text,
                        );
                        if (amount == null || amount < 1) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                              content: Text('Geçerli bir tutar giriniz.'),
                            ),
                          );
                          return;
                        }
                        try {
                          await ref
                              .read(fleetControllerProvider.notifier)
                              .addExpense(
                                vehicleId: vehicle.id,
                                category: category,
                                title: titleCtrl.text,
                                amount: amount,
                                odometerKm: TrFormatters.parseInteger(
                                  kmCtrl.text,
                                ),
                                notes: notesCtrl.text,
                                receiptImagePath: receiptPath,
                                recordedAt: DateTime.now(),
                              );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        } on AppException catch (e) {
                          if (!ctx.mounted) return;
                          ScaffoldMessenger.of(ctx)
                              .showSnackBar(SnackBar(content: Text(e.message)));
                        }
                      },
                      child: const Text('Kaydet'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final FleetState fleet = ref.watch(fleetControllerProvider);
    final Vehicle? vehicle = fleet.selectedVehicle;

    if (vehicle == null) {
      return KontakEmptyState(
        icon: Icons.handyman_outlined,
        title: 'Araç Seçilmedi',
        subtitle: 'Bakım hatırlatıcıları ve masraf takibi için araç ekleyin.',
        actionLabel: 'Araç Ekle',
        onAction: () => showAddVehicleSheet(context),
      );
    }

    final int currentKm = fleet.currentVehicleKm;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
          child: KontakTrackTabs<int>(
            selected: _section,
            onChanged: (int s) => setState(() => _section = s),
            options: <KontakTabOption<int>>[
              KontakTabOption<int>(
                value: 0,
                label: 'Hatırlatıcılar (${fleet.activeReminders.length})',
              ),
              KontakTabOption<int>(
                value: 1,
                label: 'Giderler (${fleet.expenses.length})',
              ),
            ],
          ),
        ),
        Expanded(
          child: _section == 0
              ? _buildRemindersList(context, fleet, vehicle, currentKm)
              : _buildExpensesList(context, fleet, vehicle, currentKm),
        ),
      ],
    );
  }

  Widget _buildRemindersList(
    BuildContext context,
    FleetState fleet,
    Vehicle vehicle,
    int currentKm,
  ) {
    final KontakTokens t = KontakTokens.of(context);
    final List<(String, ReminderType)> quickTemplates =
        <(String, ReminderType)>[
          ('Yağ Bakımı', ReminderType.periodicService),
          ('TÜVTÜRK', ReminderType.tuvturkInspection),
          ('Trafik Sigortası', ReminderType.trafficInsurance),
          ('Kasko', ReminderType.kasko),
          ('MTV', ReminderType.mtv),
        ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 88),
      children: <Widget>[
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: quickTemplates
                .map(
                  ((String, ReminderType) item) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      avatar: const Icon(Icons.add, size: 15),
                      label: Text(
                        item.$1,
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: () => _showAddReminderSheet(
                        context,
                        vehicle,
                        currentKm,
                        initialType: item.$2,
                      ),
                    ),
                  ),
                )
                .toList(growable: false),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              'Takip Listesi',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: t.ink,
              ),
            ),
            TextButton.icon(
              onPressed: () =>
                  _showAddReminderSheet(context, vehicle, currentKm),
              icon: const Icon(Icons.add, size: 17),
              label: const Text('Ekle'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (fleet.reminders.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Aktif hatırlatıcı yok. Üstteki etiketlerden hızlıca ekleyebilirsiniz.',
                style: TextStyle(fontSize: 13, color: t.subInk),
              ),
            ),
          )
        else
          ...fleet.reminders.map((ServiceReminder r) {
            final ReminderStatus st = r.evaluate(currentOdometerKm: currentKm);
            final Color badgeBg = r.isCompleted
                ? t.muted
                : st.isOverdue
                ? t.dangerBg
                : st.isDueSoon
                ? t.accentBg
                : t.positiveBg;
            final Color badgeFg = r.isCompleted
                ? t.subInk
                : st.isOverdue
                ? t.danger
                : st.isDueSoon
                ? t.accent
                : t.positive;

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              r.title,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: t.ink,
                                decoration: r.isCompleted
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              r.isCompleted ? 'Tamamlandı' : st.summaryLabel,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: badgeFg,
                                fontFeatures: AppTheme.tabularNums,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        <String>[
                          if (r.targetKm != null)
                            'Hedef: ${TrFormatters.km(r.targetKm!)}',
                          if (r.targetDate != null)
                            TrFormatters.dateTime(
                              r.targetDate!,
                              includeTime: false,
                            ),
                        ].join(' • '),
                        style: TextStyle(
                          fontSize: 12,
                          color: t.subInk,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: <Widget>[
                          if (!r.isCompleted)
                            TextButton.icon(
                              onPressed: () => runGuarded(
                                context,
                                () => ref
                                    .read(fleetControllerProvider.notifier)
                                    .completeReminder(r),
                              ),
                              icon: const Icon(
                                Icons.check_circle_outline,
                                size: 16,
                              ),
                              label: const Text('Tamamla'),
                            ),
                          IconButton(
                            tooltip: 'Hatırlatıcıyı sil',
                            visualDensity: VisualDensity.compact,
                            onPressed: () async {
                              final bool confirm = await confirmDestructive(
                                context,
                                title: 'Hatırlatıcıyı Sil',
                                message: '"${r.title}" silinsin mi?',
                              );
                              if (!confirm || !context.mounted) return;
                              await runGuarded(
                                context,
                                () => ref
                                    .read(fleetControllerProvider.notifier)
                                    .removeReminder(r.id),
                              );
                            },
                            icon: Icon(
                              Icons.delete_outline,
                              size: 18,
                              color: t.hintInk,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildExpensesList(
    BuildContext context,
    FleetState fleet,
    Vehicle vehicle,
    int currentKm,
  ) {
    final KontakTokens t = KontakTokens.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 88),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: AppColors.slateDark,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'TOPLAM GİDER',
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        TrFormatters.currency(fleet.summary.totalExpensesCost),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.fuelAmber,
                  minimumSize: const Size(110, 42),
                ),
                onPressed: () =>
                    _showAddExpenseSheet(context, vehicle, currentKm),
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Gider Ekle'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (fleet.expenses.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Henüz bakım, vergi veya sigorta gideri girilmedi.',
                style: TextStyle(color: t.subInk, fontSize: 13),
              ),
            ),
          )
        else
          ...fleet.expenses.map(
            (VehicleExpense exp) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  title: Text(
                    exp.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    <String>[
                      exp.category.label,
                      TrFormatters.shortDate(exp.recordedAt),
                      if (exp.odometerKm != null)
                        TrFormatters.km(exp.odometerKm!),
                    ].join(' • '),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (exp.receiptImagePath != null &&
                          File(exp.receiptImagePath!).existsSync())
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => OdometerPhotoViewer(
                                  imagePath: exp.receiptImagePath!,
                                  odometerKm: exp.odometerKm ?? currentKm,
                                  recordedAt: exp.recordedAt,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.receipt_outlined, size: 18),
                        ),
                      Text(
                        TrFormatters.currency(exp.amount),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Masrafı sil',
                        visualDensity: VisualDensity.compact,
                        onPressed: () async {
                          final bool confirm = await confirmDestructive(
                            context,
                            title: 'Masrafı Sil',
                            message:
                                '"${exp.title}" (${TrFormatters.currency(exp.amount)}) silinsin mi?',
                          );
                          if (!confirm || !context.mounted) return;
                          await runGuarded(
                            context,
                            () => ref
                                .read(fleetControllerProvider.notifier)
                                .removeExpense(exp.id),
                          );
                        },
                        icon: Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: t.hintInk,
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
