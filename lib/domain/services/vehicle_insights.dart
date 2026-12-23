import 'dart:math' as math;

import '../../core/formatters/tr_formatters.dart';
import '../../core/l10n/l10n.dart';
import '../entities/expense_and_reminder.dart';
import '../entities/fuel_entry.dart';

/// Bu ayın gideri ve geçen ayın aynı gününe kadar olan kısmı.
class MonthPace {
  const MonthPace({required this.current, required this.previous});

  final double current;
  final double previous;

  double get difference => current - previous;
}

enum BudgetLevel { calm, near, over }

/// Aylık bütçenin bu ayki durumu (spec 23 §3).
class BudgetStatus {
  const BudgetStatus({required this.budget, required this.spent});

  final double budget;
  final double spent;

  static const double nearRatio = 0.8;

  double get ratio => spent / budget;

  /// Kuruşa yuvarlanır: toplama artığı "0,00 ₺ aşıldı" yazdırmasın.
  double get remaining => ((budget - spent) * 100).round() / 100;
  BudgetLevel get level => remaining < 0
      ? BudgetLevel.over
      : ratio >= nearRatio
      ? BudgetLevel.near
      : BudgetLevel.calm;

  /// "1.200,00 ₺ kaldı" veya "300,00 ₺ aşıldı"
  String get headline {
    final List<Object?> amount = <Object?>[
      TrFormatters.currency(remaining.abs()),
    ];
    return remaining < 0 ? tr('{0} aşıldı', amount) : tr('{0} kaldı', amount);
  }

  /// Yeni kayıt bütçeyi bir üst basamağa taşıdıysa gösterilecek uyarı.
  String? warningAfter(BudgetLevel before) => level.index <= before.index
      ? null
      : level == BudgetLevel.over
      ? tr('Aylık bütçe aşıldı: {0} fazla.', <Object?>[
          TrFormatters.currency(-remaining),
        ])
      : tr('Aylık bütçenin %{0} kadarı harcandı, {1} kaldı.', <Object?>[
          (ratio * 100).floor(),
          TrFormatters.currency(remaining),
        ]);
}

/// Toplam giderin bir kalemi. [category] boşsa yakıttır.
class CostShare {
  const CostShare({
    required this.category,
    required this.amount,
    required this.share,
  });

  final ExpenseCategory? category;
  final double amount;

  /// Toplam içindeki pay, 0-1.
  final double share;

  String get label => category?.label ?? tr('Yakıt');
}

/// Özet, bakım ve rapor ekranlarının ortak hesapları (spec 21 §2).
/// Web aynı sınıfı `webapp/core/core.dart` üzerinden kullanır.
class VehicleInsights {
  const VehicleInsights._();

  static MonthPace? monthPace({
    required List<FuelEntry> entries,
    required List<VehicleExpense> expenses,
    DateTime? now,
  }) {
    final DateTime today = now ?? DateTime.now();
    double current = 0;
    double previous = 0;
    final DateTime last = DateTime(today.year, today.month - 1);
    void add(DateTime at, double amount) {
      if (at.year == today.year && at.month == today.month) {
        current += amount;
      } else if (at.year == last.year &&
          at.month == last.month &&
          at.day <= today.day) {
        previous += amount;
      }
    }

    for (final FuelEntry e in entries) {
      add(e.recordedAt, e.totalCost);
    }
    for (final VehicleExpense e in expenses) {
      add(e.recordedAt, e.amount);
    }
    if (current == 0 && previous == 0) return null;
    return MonthPace(current: current, previous: previous);
  }

  static BudgetStatus? budgetStatus({
    required double? budget,
    required List<FuelEntry> entries,
    required List<VehicleExpense> expenses,
    DateTime? now,
  }) => budget == null || budget <= 0
      ? null
      : BudgetStatus(
          budget: budget,
          spent:
              monthPace(
                entries: entries,
                expenses: expenses,
                now: now,
              )?.current ??
              0,
        );

  static List<CostShare> costShares({
    required List<FuelEntry> entries,
    required List<VehicleExpense> expenses,
  }) {
    final Map<ExpenseCategory?, double> sums = <ExpenseCategory?, double>{};
    double total = 0;
    void add(ExpenseCategory? key, double amount) {
      sums[key] = (sums[key] ?? 0) + amount;
      total += amount;
    }

    for (final FuelEntry e in entries) {
      add(null, e.totalCost);
    }
    for (final VehicleExpense e in expenses) {
      add(e.category, e.amount);
    }
    if (total <= 0) return const <CostShare>[];
    return <CostShare>[
      for (final MapEntry<ExpenseCategory?, double> s in sums.entries)
        if (s.value > 0)
          CostShare(category: s.key, amount: s.value, share: s.value / total),
    ]..sort((CostShare a, CostShare b) => b.amount.compareTo(a.amount));
  }

  /// Hatırlatıcı aralığının dolan kısmı; başlangıcı bilinmiyorsa boş döner.
  static double? reminderProgress(
    ServiceReminder r, {
    required int currentKm,
    DateTime? now,
  }) {
    if (r.isCompleted) return null;
    final DateTime today = now ?? DateTime.now();
    double? best;
    void consider(double v) {
      final double f = v.clamp(0, 1).toDouble();
      best = best == null ? f : math.max(best!, f);
    }

    final int? km = r.targetKm;
    final int? every = r.intervalKm;
    if (km != null && every != null && every > 0) {
      consider(1 - (km - currentKm) / every);
    }
    final DateTime? date = r.targetDate;
    if (date != null) {
      final int months = r.intervalMonths ?? 0;
      final DateTime start = months > 0
          ? _monthsBefore(date, months)
          : r.createdAt;
      final int whole = date.difference(start).inHours;
      if (whole > 0) consider(today.difference(start).inHours / whole);
    }
    return best;
  }

  static DateTime _monthsBefore(DateTime d, int months) {
    final int lastDay = DateTime(d.year, d.month - months + 1, 0).day;
    return DateTime(d.year, d.month - months, math.min(d.day, lastDay));
  }

  /// Son dolumlarda ödenen birim fiyat. Çift yakıtta LPG ve benzin aynı
  /// çizgide karışacağı için boş döner.
  static List<FuelEntry> paidPrices(
    List<AnalyzedFuelEntry> analyzed, {
    required bool dualFuel,
  }) => dualFuel || analyzed.length < 2
      ? const <FuelEntry>[]
      : <FuelEntry>[
          for (final AnalyzedFuelEntry a in analyzed.skip(
            math.max(0, analyzed.length - 10),
          ))
            a.entry,
        ];

  /// Dolu depoyla gidilebilecek yol.
  static int? fullTankRangeKm({double? tankLiters, double? per100Km}) =>
      tankLiters == null || per100Km == null || tankLiters <= 0 || per100Km <= 0
      ? null
      : (tankLiters / per100Km * 100).round();
}
