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
import '../../widgets/odometer_photo_viewer.dart';

class ExpensesAndRemindersView extends ConsumerStatefulWidget {
  const ExpensesAndRemindersView({super.key});

  @override
  ConsumerState<ExpensesAndRemindersView> createState() =>
      _ExpensesAndRemindersViewState();
}

class _ExpensesAndRemindersViewState
    extends ConsumerState<ExpensesAndRemindersView> {
  int _section = 0; // 0: Hatırlatıcılar, 1: Masraflar

  Future<void> _showAddReminderSheet(
    BuildContext context,
    Vehicle vehicle,
    int currentKm, {
    ReminderType initialType = ReminderType.periodicService,
  }) async {
    ReminderType selectedType = initialType;
    final TextEditingController titleCtrl =
        TextEditingController(text: initialType.label);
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
                      'Bakım / Yasal Hatırlatıcı Ekle',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Güncel kadran: ${TrFormatters.km(currentKm)}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.inkSecondary,
                        fontFeatures: AppTheme.tabularNums,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<ReminderType>(
                      initialValue: selectedType,
                      decoration: const InputDecoration(
                        labelText: 'Hatırlatıcı Türü',
                      ),
                      items: ReminderType.values
                          .map(
                            (ReminderType t) => DropdownMenuItem<ReminderType>(
                              value: t,
                              child: Text(t.label),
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
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Başlık',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: targetKmCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [TrIntegerInputFormatter()],
                      decoration: const InputDecoration(
                        labelText: 'Hedef Kilometre (Opsiyonel)',
                        hintText: 'Örn. 150.000',
                        suffixText: 'km',
                      ),
                    ),
                    const SizedBox(height: 10),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_outlined, size: 20),
                      title: const Text(
                        'Hedef Tarih (Muayene / Sigorta / MTV)',
                        style: TextStyle(fontSize: 13),
                      ),
                      subtitle: Text(
                        targetDate != null
                            ? TrFormatters.dateTime(
                                targetDate!,
                                includeTime: false,
                              )
                            : 'Tarih seçilmedi',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          TextButton(
                            onPressed: () async {
                              final DateTime? picked = await showDatePicker(
                                context: ctx,
                                initialDate: targetDate ??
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
                              icon: const Icon(Icons.clear, size: 18),
                            ),
                        ],
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: recurring,
                      activeThumbColor: AppColors.fuelAmber,
                      title: const Text(
                        'Tamamlandığında otomatik yenile',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onChanged: (bool v) =>
                          setModalState(() => recurring = v),
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: () async {
                        final int? tKm =
                            TrFormatters.parseInteger(targetKmCtrl.text);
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
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text(e.message)),
                          );
                        }
                      },
                      child: const Text('Hatırlatıcıyı Kaydet'),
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
    final TextEditingController titleCtrl =
        TextEditingController(text: category.label);
    final TextEditingController amountCtrl = TextEditingController();
    final TextEditingController kmCtrl =
        TextEditingController(text: TrFormatters.integer(currentKm));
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
                      'Araç Masraf / Bakım Kaydı Ekle',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<ExpenseCategory>(
                      initialValue: category,
                      decoration: const InputDecoration(
                        labelText: 'Masraf Kategorisi',
                      ),
                      items: ExpenseCategory.values
                          .map(
                            (ExpenseCategory c) =>
                                DropdownMenuItem<ExpenseCategory>(
                              value: c,
                              child: Text(c.label),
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
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Açıklama / İşlem Başlığı',
                      ),
                    ),
                    const SizedBox(height: 12),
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
                              labelText: 'Kadran (Opsiyonel)',
                              suffixText: 'km',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Servis / Poliçe Notu (Opsiyonel)',
                      ),
                    ),
                    const SizedBox(height: 12),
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
                            ? 'Fatura / Fiş Görseli Eklendi'
                            : 'Fatura / Fiş Fotoğrafı Ekle (Opsiyonel)',
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () async {
                        final double? amount =
                            TrFormatters.parseDecimal(amountCtrl.text);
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
                                odometerKm:
                                    TrFormatters.parseInteger(kmCtrl.text),
                                notes: notesCtrl.text,
                                receiptImagePath: receiptPath,
                                recordedAt: DateTime.now(),
                              );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        } on AppException catch (e) {
                          if (!ctx.mounted) return;
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text(e.message)),
                          );
                        }
                      },
                      child: const Text('Masrafı Kaydet'),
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
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Önce Özet sekmesinden aracınızı tanımlayınız.'),
        ),
      );
    }

    final int currentKm = fleet.currentVehicleKm;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
          child: SegmentedButton<int>(
            segments: <ButtonSegment<int>>[
              ButtonSegment<int>(
                value: 0,
                icon: const Icon(Icons.notifications_active_outlined, size: 18),
                label: Text('Hatırlatıcılar (${fleet.activeReminders.length})'),
              ),
              ButtonSegment<int>(
                value: 1,
                icon: const Icon(Icons.build_outlined, size: 18),
                label: Text('Masraflar (${fleet.expenses.length})'),
              ),
            ],
            selected: <int>{_section},
            onSelectionChanged: (Set<int> s) =>
                setState(() => _section = s.first),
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
    final List<ReminderType> quickTemplates = <ReminderType>[
      ReminderType.periodicService,
      ReminderType.tuvturkInspection,
      ReminderType.trafficInsurance,
      ReminderType.kasko,
      ReminderType.mtv,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 88),
      children: <Widget>[
        const Text(
          'Hızlı Türkiye Şablonları (Tek Dokunuşla Kur)',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AppColors.inkSecondary,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: quickTemplates
              .map(
                (ReminderType t) => ActionChip(
                  avatar: const Icon(Icons.add_alarm, size: 16),
                  label: Text(t.label, style: const TextStyle(fontSize: 12)),
                  onPressed: () => _showAddReminderSheet(
                    context,
                    vehicle,
                    currentKm,
                    initialType: t,
                  ),
                ),
              )
              .toList(growable: false),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            const Text(
              'Aktif Takip Listesi',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            TextButton.icon(
              onPressed: () =>
                  _showAddReminderSheet(context, vehicle, currentKm),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Özel Ekle'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (fleet.reminders.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text(
                'Henüz hatırlatıcı kurulmadı. Yukarıdaki hazır şablonlardan yağ bakımı, TÜVTÜRK muayene, MTV veya sigorta hatırlatıcısı ekleyebilirsiniz; kalan KM ve gün ana ekranda da görünür.',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.inkSecondary,
                  height: 1.45,
                ),
              ),
            ),
          )
        else
          ...fleet.reminders.map((ServiceReminder r) {
            final ReminderStatus st =
                r.evaluate(currentOdometerKm: currentKm);
            final Color badgeBg = r.isCompleted
                ? AppColors.surfaceMuted
                : st.isOverdue
                    ? AppColors.dangerSoft
                    : st.isDueSoon
                        ? AppColors.fuelAmberSoft
                        : AppColors.positiveSoft;
            final Color badgeFg = r.isCompleted
                ? AppColors.inkSecondary
                : st.isOverdue
                    ? AppColors.danger
                    : st.isDueSoon
                        ? AppColors.fuelAmber
                        : AppColors.positive;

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
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                decoration: r.isCompleted
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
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
                      const SizedBox(height: 8),
                      Text(
                        <String>[
                          if (r.targetKm != null)
                            'Hedef: ${TrFormatters.km(r.targetKm!)}',
                          if (r.targetDate != null)
                            'Tarih: ${TrFormatters.dateTime(r.targetDate!, includeTime: false)}',
                        ].join('  •  '),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.inkSecondary,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: <Widget>[
                          if (!r.isCompleted)
                            TextButton.icon(
                              onPressed: () => ref
                                  .read(fleetControllerProvider.notifier)
                                  .completeReminder(r),
                              icon: const Icon(Icons.check_circle_outline, size: 17),
                              label: Text(
                                (r.intervalKm != null ||
                                        r.intervalMonths != null)
                                    ? 'Yapıldı (Sonrakine Aktar)'
                                    : 'Tamamlandı İşaretle',
                              ),
                            ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => ref
                                .read(fleetControllerProvider.notifier)
                                .removeReminder(r.id),
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 19,
                              color: AppColors.inkMuted,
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 88),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: AppColors.slateDark,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'TOPLAM BAKIM / VERGİ / SİGORTA',
                    style: TextStyle(
                      color: Colors.white60,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    TrFormatters.currency(fleet.summary.totalExpensesCost),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                  if (fleet.summary.totalOwnershipCostPerKm != null) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      'Yakıt + Masraf Gerçek Maliyet: ${TrFormatters.costPerKm(fleet.summary.totalOwnershipCostPerKm!)}',
                      style: const TextStyle(
                        color: Color(0xFFF59E56),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFeatures: AppTheme.tabularNums,
                      ),
                    ),
                  ],
                ],
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.fuelAmber,
                  minimumSize: const Size(110, 42),
                ),
                onPressed: () =>
                    _showAddExpenseSheet(context, vehicle, currentKm),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Masraf Ekle'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (fleet.expenses.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text(
                'Henüz bakım, MTV, sigorta, kasko, muayene veya HGS masrafı eklenmedi.',
                style: TextStyle(color: AppColors.inkSecondary),
              ),
            ),
          )
        else
          ...fleet.expenses.map(
            (VehicleExpense exp) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  title: Text(
                    exp.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  subtitle: Text(
                    <String>[
                      exp.category.label,
                      TrFormatters.shortDate(exp.recordedAt),
                      if (exp.odometerKm != null)
                        TrFormatters.km(exp.odometerKm!),
                      if (exp.notes != null && exp.notes!.isNotEmpty) exp.notes!,
                    ].join(' • '),
                    style: const TextStyle(
                      fontSize: 12,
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
                          icon: const Icon(Icons.receipt_outlined, size: 19),
                        ),
                      Text(
                        TrFormatters.currency(exp.amount),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => ref
                            .read(fleetControllerProvider.notifier)
                            .removeExpense(exp.id),
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: AppColors.inkMuted,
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
