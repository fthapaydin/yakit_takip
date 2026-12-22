import '../../core/formatters/tr_formatters.dart';
import '../../core/l10n/l10n.dart';
import '../entities/expense_and_reminder.dart';

/// V10 — Cihazda zamanlanacak tek bir yerel bildirim.
class PlannedNotification {
  const PlannedNotification({
    required this.id,
    required this.when,
    required this.title,
    required this.body,
  });

  final int id;
  final DateTime when;
  final String title;
  final String body;
}

/// V10 — Hatırlatıcılardan yerel bildirim planı üretir (platformdan bağımsız,
/// birim testlenebilir). Bildirim metni plaka içermez: kilit ekranında görünür.
class ReminderNotificationPlanner {
  const ReminderNotificationPlanner._();

  static const int notifyHour = 9;
  static const int earlyWarningDays = 7;
  static const int kmWarningThreshold = 500;

  /// iOS bekleyen bildirim sınırı 64'tür; pay bırakılır.
  static const int maxScheduled = 60;

  static List<PlannedNotification> plan(
    Iterable<ServiceReminder> reminders, {
    required DateTime now,
  }) {
    final List<PlannedNotification> out = <PlannedNotification>[];
    for (final ServiceReminder r in reminders) {
      final DateTime? target = r.targetDate;
      if (r.isCompleted || target == null) continue;

      final DateTime dueDay = DateTime(
        target.year,
        target.month,
        target.day,
        notifyHour,
      );
      final DateTime early = DateTime(
        target.year,
        target.month,
        target.day - earlyWarningDays,
        notifyHour,
      );
      if (early.isAfter(now)) {
        out.add(
          PlannedNotification(
            id: stableId(r.id, 'early'),
            when: early,
            title: r.displayTitle,
            body: tr('Aracınız için: {0} — {1} gün kaldı.', <Object?>[
              r.displayTitle,
              earlyWarningDays,
            ]),
          ),
        );
      }
      if (dueDay.isAfter(now)) {
        out.add(
          PlannedNotification(
            id: stableId(r.id, 'due'),
            when: dueDay,
            title: r.displayTitle,
            body: tr('Aracınız için: {0} — bugün son gün.', <Object?>[
              r.displayTitle,
            ]),
          ),
        );
      }
    }
    out.sort(
      (PlannedNotification a, PlannedNotification b) =>
          a.when.compareTo(b.when),
    );
    return out.length > maxScheduled ? out.sublist(0, maxScheduled) : out;
  }

  /// Yeni girilen kadranla KM eşiğini (≤ 500 km kaldı veya gecikti) İLK KEZ
  /// geçen hatırlatıcılar: her eşik geçişinde yalnız bir kez bildirilir.
  static List<ServiceReminder> crossedKmThreshold(
    Iterable<ServiceReminder> reminders, {
    required int previousKm,
    required int currentKm,
  }) {
    return reminders
        .where((ServiceReminder r) {
          final int? target = r.targetKm;
          if (r.isCompleted || target == null) return false;
          final int before = target - previousKm;
          final int after = target - currentKm;
          return before > kmWarningThreshold && after <= kmWarningThreshold;
        })
        .toList(growable: false);
  }

  static String kmBody(ServiceReminder r, int currentKm) {
    final int remaining = (r.targetKm ?? currentKm) - currentKm;
    return remaining < 0
        ? tr('Aracınız için: {0} — {1} km gecikti.', <Object?>[
            r.displayTitle,
            TrFormatters.integer(-remaining),
          ])
        : tr('Aracınız için: {0} — {1} km kaldı.', <Object?>[
            r.displayTitle,
            TrFormatters.integer(remaining),
          ]);
  }

  /// Platform bildirim kimliği: 31 bit pozitif, kararlı FNV-1a özeti.
  static int stableId(String reminderId, String slot) {
    int hash = 0x811c9dc5;
    for (final int c in '$reminderId|$slot'.codeUnits) {
      hash ^= c;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash & 0x7fffffff;
  }
}
