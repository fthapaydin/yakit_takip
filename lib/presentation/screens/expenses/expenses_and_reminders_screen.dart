import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/expense_and_reminder.dart';
import '../../../domain/entities/fuel_entry.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/services/vehicle_insights.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/cards.dart';
import '../../widgets/guarded_actions.dart';
import '../../widgets/kontak_widgets.dart';
import '../../../data/services/photo_store.dart';
import '../../widgets/odometer_photo_viewer.dart';
import '../../widgets/wide_layout.dart';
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
            padding: tabListPadding(context),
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
              LedgerRow(
                icon: reminderIcon(type),
                label: label,
                onTap: () => add(type),
              ),
            LedgerRow(
              icon: Icons.notifications_none,
              label: tr('Başka bir şey'),
              onTap: () => add(ReminderType.custom),
            ),
          ],
        ),
      ];
    }

    final List<ServiceReminder> active = fleet.activeReminders;
    final List<ServiceReminder> done = fleet.completedReminders;
    final List<(String, ReminderType)> missing = <(String, ReminderType)>[
      for (final (String, ReminderType) x in _templates)
        if (!fleet.reminders.any((ServiceReminder r) => r.type == x.$2)) x,
    ];
    return <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(kPageInset, 16, kPageInset, 0),
        child: PageAction(
          icon: Icons.add,
          label: tr('Hatırlatıcı ekle'),
          onPressed: () => add(ReminderType.periodicService),
        ),
      ),
      if (active.isNotEmpty)
        Section(
          title: tr('Yaklaşan işler'),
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
      if (missing.isNotEmpty)
        Section(
          title: tr('Bunları da ekleyin'),
          children: <Widget>[
            for (final (String label, ReminderType type) in missing)
              LedgerRow(
                icon: reminderIcon(type),
                label: label,
                onTap: () => add(type),
              ),
          ],
        ),
    ];
  }

  Widget _reminderRow(ServiceReminder r, int km) {
    return ExpandRow(
      key: ValueKey<String>(r.id),
      header: ReminderHead(reminder: r, currentKm: km),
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
          icon: Icons.receipt_long_outlined,
          title: tr('Gider yok'),
          actionLabel: tr('Gider ekle'),
          onAction: open,
        )
      else ...<Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(kPageInset, 16, kPageInset, 0),
          child: PageAction(
            icon: Icons.add,
            label: tr('Gider ekle'),
            onPressed: open,
          ),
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
        Section(
          title: tr('Dağılım'),
          children: <Widget>[
            for (final CostShare s in VehicleInsights.costShares(
              entries: const <FuelEntry>[],
              expenses: fleet.expenses,
            ))
              ShareRow(s, total: fleet.summary.totalExpensesCost),
          ],
        ),
      ],
    ];
  }

  Widget _expenseRow(VehicleExpense e, int currentKm, VoidCallback onEdit) {
    final KontakTokens t = KontakTokens.of(context);
    final String note = (e.notes ?? '').trim();
    // Başlık kategoriyle aynıysa altına bir daha yazılmaz
    final String sub = <String>[
      TrFormatters.shortDate(e.recordedAt),
      if (note.isNotEmpty)
        note
      else if (TrFormatters.searchKey(e.displayTitle.trim()) !=
          TrFormatters.searchKey(e.category.label))
        e.category.label,
    ].join(', ');
    final bool hasReceipt = PhotoStore.exists(e.receiptImagePath);

    final bool big = isBigText(context);
    final Widget amount = Text(
      TrFormatters.currency(e.amount),
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: t.ink,
        fontFeatures: AppTheme.tabularNums,
      ),
    );

    return ExpandRow(
      key: ValueKey<String>(e.id),
      header: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          IconTile(expenseIcon(e.category)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  e.displayTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: t.ink,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    sub,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: t.subInk),
                  ),
                ),
                if (big) amount,
              ],
            ),
          ),
          if (!big) ...<Widget>[const SizedBox(width: 12), amount],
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
                  onPressed: () => openPage<void>(
                    context,
                    OdometerPhotoViewer(
                      imagePath: e.receiptImagePath!,
                      odometerKm: e.odometerKm,
                      recordedAt: e.recordedAt,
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
