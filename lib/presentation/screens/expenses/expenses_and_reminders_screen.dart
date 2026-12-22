import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/expense_and_reminder.dart';
import '../../../domain/entities/vehicle.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/fuel_entry_row.dart';
import '../../widgets/guarded_actions.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/odometer_photo_viewer.dart';
import '../vehicles/vehicle_form_sheet.dart';
import 'expense_form_sheet.dart';
import 'reminder_form_sheet.dart';

class ExpensesAndRemindersView extends ConsumerStatefulWidget {
  const ExpensesAndRemindersView({super.key});

  @override
  ConsumerState<ExpensesAndRemindersView> createState() =>
      _ExpensesAndRemindersViewState();
}

class _ExpensesAndRemindersViewState
    extends ConsumerState<ExpensesAndRemindersView> {
  int _section = 0; // 0: Hatırlatıcılar, 1: Giderler

  FleetController get _notifier => ref.read(fleetControllerProvider.notifier);

  @override
  Widget build(BuildContext context) {
    final FleetState fleet = ref.watch(fleetControllerProvider);
    final Vehicle? vehicle = fleet.selectedVehicle;

    if (vehicle == null) {
      return KontakEmptyState(
        title: tr('Araç yok'),
        actionLabel: tr('Araç ekle'),
        onAction: () => showAddVehicleSheet(context),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KontakPageTabs<int>(
          selected: _section,
          onChanged: (int s) => setState(() => _section = s),
          options: <KontakTabOption<int>>[
            KontakTabOption<int>(value: 0, label: tr('Hatırlatıcılar')),
            KontakTabOption<int>(value: 1, label: tr('Giderler')),
          ],
        ),
        Expanded(
          child: ListView(
            key: ValueKey<int>(_section),
            padding: const EdgeInsets.only(bottom: 28),
            children: _section == 0
                ? _reminders(fleet, vehicle)
                : _expenses(fleet, vehicle),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- Hatırlatıcı

  static List<(String, ReminderType)> get _templates =>
      <(String, ReminderType)>[
        (tr('Yağ ve filtre'), ReminderType.periodicService),
        (tr('Muayene'), ReminderType.tuvturkInspection),
        (tr('Trafik sigortası'), ReminderType.trafficInsurance),
        (tr('Kasko'), ReminderType.kasko),
        ('MTV', ReminderType.mtv),
      ];

  List<Widget> _reminders(FleetState fleet, Vehicle vehicle) {
    final int km = fleet.currentVehicleKm;
    void add(ReminderType type) => showReminderFormSheet(
      context,
      vehicle: vehicle,
      currentKm: km,
      initialType: type,
    );

    if (fleet.reminders.isEmpty) {
      return <Widget>[
        Section(
          title: tr('Neyi hatırlatalım?'),
          children: <Widget>[
            for (final (String label, ReminderType type) in _templates)
              LedgerRow(label: label, onTap: () => add(type)),
            LedgerRow(
              label: tr('Başka bir şey'),
              onTap: () => add(ReminderType.custom),
            ),
          ],
        ),
      ];
    }

    final List<ServiceReminder> active = fleet.activeReminders;
    final List<ServiceReminder> done = fleet.completedReminders;
    return <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: FilledButton(
          onPressed: () => add(ReminderType.periodicService),
          child: Text(tr('Hatırlatıcı ekle')),
        ),
      ),
      if (active.isNotEmpty)
        Section(
          children: <Widget>[
            for (final ServiceReminder r in active) _reminderRow(r, km),
          ],
        ),
      if (done.isNotEmpty)
        Section(
          title: tr('Tamamlananlar'),
          children: <Widget>[
            for (final ServiceReminder r in done) _reminderRow(r, km),
          ],
        ),
    ];
  }

  Widget _reminderRow(ServiceReminder r, int km) {
    final KontakTokens t = KontakTokens.of(context);
    final ReminderStatus st = r.evaluate(currentOdometerKm: km);
    final Color tone = r.isCompleted
        ? t.subInk
        : st.isOverdue
        ? t.danger
        : st.isDueSoon
        ? t.warning
        : t.ink;

    String days(int d) => switch (d) {
      < 0 => tr('{0} gün geçti', <Object?>[-d]),
      0 => tr('Bugün'),
      _ => tr('{0} gün', <Object?>[d]),
    };
    String kms(int k) => k < 0
        ? tr('{0} geçti', <Object?>[TrFormatters.km(-k)])
        : TrFormatters.km(k);

    // Hangisi önce dolacaksa o büyük yazılır
    final int? rd = st.remainingDays;
    final int? rk = st.remainingKm;
    final bool kmFirst = rk != null && (rd == null || rk / 40 < rd);
    final String main = kmFirst ? kms(rk) : (rd == null ? '' : days(rd));
    final String? other = kmFirst
        ? (rd == null ? null : days(rd))
        : (rk == null ? null : kms(rk));

    return ExpandRow(
      key: ValueKey<String>(r.id),
      header: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              r.displayTitle,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: r.isCompleted ? t.subInk : t.ink,
              ),
            ),
          ),
          const SizedBox(width: 12),
          if (r.isCompleted)
            Icon(
              Icons.check,
              size: 20,
              color: t.positive,
              semanticLabel: tr('Tamamlandı'),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  main,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.3,
                    color: tone,
                    fontFeatures: AppTheme.tabularNums,
                  ),
                ),
                if (other != null)
                  Text(
                    other,
                    style: TextStyle(
                      fontSize: 13,
                      color: t.subInk,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
              ],
            ),
        ],
      ),
      details: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (r.targetKm != null)
            LedgerRow(
              label: tr('Hedef km'),
              value: TrFormatters.km(r.targetKm!),
              dense: true,
            ),
          if (r.targetDate != null)
            LedgerRow(
              label: tr('Tarih'),
              value: TrFormatters.dateTime(r.targetDate!, includeTime: false),
              dense: true,
            ),
          RowActions(
            children: <Widget>[
              if (!r.isCompleted)
                TextButton(
                  onPressed: () => _complete(r),
                  child: Text(tr('Tamamlandı')),
                ),
              DangerTextButton(
                label: tr('Sil'),
                onPressed: () async {
                  final bool ok = await confirmDestructive(
                    context,
                    title: tr('Hatırlatıcıyı sil'),
                    message: tr('{0} silinsin mi?', <Object?>[r.displayTitle]),
                  );
                  if (!ok || !mounted) return;
                  await runGuarded(
                    context,
                    () => _notifier.removeReminder(r.id),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _complete(ServiceReminder r) {
    final bool repeats = (r.intervalKm ?? 0) > 0 || (r.intervalMonths ?? 0) > 0;
    return runGuarded(
      context,
      () => _notifier.completeReminder(r),
      // Tekrarlı hatırlatıcı listede kalır; ne olduğu söylenmezse
      // düğme çalışmamış gibi görünüyordu.
      successMessage: repeats
          ? tr('Sonraki dönem için yeniden kuruldu.')
          : null,
    );
  }

  // --------------------------------------------------------------------- Gider

  List<Widget> _expenses(FleetState fleet, Vehicle vehicle) {
    final KontakTokens t = KontakTokens.of(context);
    final int km = fleet.currentVehicleKm;
    void open([VehicleExpense? existing]) => showExpenseFormSheet(
      context,
      vehicle: vehicle,
      currentKm: km,
      existing: existing,
    );

    return <Widget>[
      if (fleet.expenses.isEmpty)
        KontakEmptyState(
          title: tr('Gider yok'),
          actionLabel: tr('Gider ekle'),
          onAction: open,
        )
      else ...<Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: FilledButton(onPressed: open, child: Text(tr('Gider ekle'))),
        ),
        Section(
          title: tr('Toplam'),
          trailing: Text(
            TrFormatters.currency(fleet.summary.totalExpensesCost),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: t.ink,
              fontFeatures: AppTheme.tabularNums,
            ),
          ),
          children: <Widget>[
            for (final VehicleExpense e in fleet.expenses)
              _expenseRow(e, km, () => open(e)),
          ],
        ),
      ],
    ];
  }

  Widget _expenseRow(VehicleExpense e, int currentKm, VoidCallback onEdit) {
    final KontakTokens t = KontakTokens.of(context);
    final String note = (e.notes ?? '').trim();
    // Başlık kategoriyle aynıysa altına bir daha yazılmaz
    final String sub = note.isNotEmpty
        ? note
        : (e.displayTitle.trim() != e.category.label ? e.category.label : '');
    final bool hasReceipt =
        e.receiptImagePath != null && File(e.receiptImagePath!).existsSync();

    return ExpandRow(
      key: ValueKey<String>(e.id),
      header: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DateStub(e.recordedAt),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  e.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: t.ink,
                  ),
                ),
                if (sub.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: t.subInk),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            TrFormatters.currency(e.amount),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: t.ink,
              fontFeatures: AppTheme.tabularNums,
            ),
          ),
        ],
      ),
      details: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          LedgerRow(
            label: tr('Tarih'),
            value: TrFormatters.dateTime(e.recordedAt, includeTime: false),
            dense: true,
          ),
          LedgerRow(
            label: tr('Kategori'),
            value: e.category.label,
            dense: true,
          ),
          if (e.odometerKm != null)
            LedgerRow(
              label: tr('Sayaç'),
              value: TrFormatters.km(e.odometerKm!),
              dense: true,
            ),
          if (note.isNotEmpty)
            LedgerRow(label: tr('Not'), value: note, dense: true),
          RowActions(
            children: <Widget>[
              TextButton(onPressed: onEdit, child: Text(tr('Düzenle'))),
              if (hasReceipt)
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => OdometerPhotoViewer(
                        imagePath: e.receiptImagePath!,
                        odometerKm: e.odometerKm,
                        recordedAt: e.recordedAt,
                      ),
                    ),
                  ),
                  child: Text(tr('Fişi gör')),
                ),
              DangerTextButton(
                label: tr('Sil'),
                onPressed: () async {
                  final bool ok = await confirmDestructive(
                    context,
                    title: tr('Gideri sil'),
                    message: tr('{0}, {1}. Geri alınamaz.', <Object?>[
                      e.displayTitle,
                      TrFormatters.currency(e.amount),
                    ]),
                  );
                  if (!ok || !mounted) return;
                  await runGuarded(
                    context,
                    () => _notifier.removeExpense(e.id),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
