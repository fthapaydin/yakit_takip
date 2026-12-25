import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/formatters/tr_formatters.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/expense_and_reminder.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/services/vehicle_insights.dart';
import 'kontak_widgets.dart';

/// Kart içeriğinin ortak parçaları (spec 21). Web'deki karşılıkları
/// `webapp/src/ui.tsx` içindedir.

IconData expenseIcon(ExpenseCategory? c) => switch (c) {
  null => Icons.local_gas_station_outlined,
  ExpenseCategory.maintenance => Icons.build_outlined,
  ExpenseCategory.repair => Icons.settings_outlined,
  ExpenseCategory.tire => Icons.tire_repair,
  ExpenseCategory.inspection => Icons.assignment_turned_in_outlined,
  ExpenseCategory.mtv => Icons.description_outlined,
  ExpenseCategory.trafficInsurance => Icons.shield_outlined,
  ExpenseCategory.kasko => Icons.verified_user_outlined,
  ExpenseCategory.toll => Icons.add_road,
  ExpenseCategory.washParking => Icons.local_parking,
  ExpenseCategory.other => Icons.more_horiz,
};

IconData vehicleIcon(VehicleKind kind) => switch (kind) {
  VehicleKind.car => Icons.directions_car_outlined,
  VehicleKind.motorcycle => Icons.two_wheeler,
  VehicleKind.commercial => Icons.local_shipping_outlined,
};

IconData reminderIcon(ReminderType type) => switch (type) {
  ReminderType.periodicService => Icons.build_outlined,
  ReminderType.tuvturkInspection => Icons.assignment_turned_in_outlined,
  ReminderType.trafficInsurance => Icons.shield_outlined,
  ReminderType.kasko => Icons.verified_user_outlined,
  ReminderType.mtv => Icons.description_outlined,
  ReminderType.timingBelt => Icons.settings_outlined,
  ReminderType.tireChange => Icons.tire_repair,
  ReminderType.custom => Icons.notifications_none,
};

/// Yazı, yan yana iki sütunun okunamayacağı kadar büyütülmüş mü?
bool isBigText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 13.5;

/// Satır başındaki simge kutusu.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.level});

  final IconData icon;

  /// Boşsa sıradan satır.
  final NoticeLevel? level;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final (Color bg, Color fg) = switch (level) {
      NoticeLevel.danger => (t.dangerBg, t.danger),
      NoticeLevel.warning => (t.warningBg, t.warning),
      _ => (t.accentBg, t.accent),
    };
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppTheme.radius),
      ),
      child: Icon(icon, size: 20, color: fg),
    );
  }
}

/// Bir kez 0'dan 1'e giden kısa hareket; sistemde kapalıysa doğrudan biter.
class Grow extends StatelessWidget {
  const Grow({super.key, required this.builder, this.milliseconds = 600});

  final Widget Function(BuildContext context, double value) builder;
  final int milliseconds;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: milliseconds),
    curve: Curves.easeOutCubic,
    builder: (BuildContext context, double v, _) => builder(context, v),
  );
}

/// Dolan çizgi (0-1). Aynı bilgi yanında yazıyla da durur.
class Meter extends StatelessWidget {
  const Meter(this.value, {super.key, this.color});

  final double value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: Container(
          height: 5,
          color: t.muted,
          alignment: Alignment.centerLeft,
          child: Grow(
            builder: (_, double g) => FractionallySizedBox(
              widthFactor: math.max(0.015, value.clamp(0, 1) * g),
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color ?? t.accent,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Türünün simgesi, kalan süre ve aralığın dolan kısmı.
class ReminderHead extends StatelessWidget {
  const ReminderHead({
    super.key,
    required this.reminder,
    required this.currentKm,
  });

  final ServiceReminder reminder;
  final int currentKm;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final ServiceReminder r = reminder;
    final ReminderStatus st = r.evaluate(currentOdometerKm: currentKm);
    final List<String> parts = st.summaryLabel.split(' • ');
    final double? progress = VehicleInsights.reminderProgress(
      r,
      currentKm: currentKm,
    );
    final NoticeLevel? level = r.isCompleted
        ? null
        : st.isOverdue
        ? NoticeLevel.danger
        : st.isDueSoon
        ? NoticeLevel.warning
        : null;
    final Color tone = switch (level) {
      NoticeLevel.danger => t.danger,
      NoticeLevel.warning => t.warning,
      _ => t.ink,
    };
    final String other = parts.skip(1).join(', ');
    final bool big = isBigText(context);
    final Widget status = Text(
      parts.first,
      textAlign: big ? TextAlign.left : TextAlign.right,
      style: TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
        color: tone,
        fontFeatures: AppTheme.tabularNums,
      ),
    );

    return Row(
      children: <Widget>[
        IconTile(reminderIcon(r.type), level: level),
        const SizedBox(width: 12),
        Expanded(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        r.displayTitle,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: r.isCompleted ? t.subInk : t.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (r.isCompleted)
                      Icon(
                        Icons.check,
                        size: 20,
                        color: t.positive,
                        semanticLabel: tr('Tamamlandı'),
                      )
                    else if (!big)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: box.maxWidth * 0.58,
                        ),
                        child: status,
                      ),
                  ],
                ),
                if (big && !r.isCompleted) status,
                if (!r.isCompleted && (progress != null || other.isNotEmpty))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: progress == null
                              ? const SizedBox.shrink()
                              : Meter(
                                  progress,
                                  color: level == null ? null : tone,
                                ),
                        ),
                        if (other.isNotEmpty)
                          Container(
                            constraints: BoxConstraints(
                              maxWidth: box.maxWidth * 0.58,
                            ),
                            padding: const EdgeInsets.only(left: 10),
                            child: Text(
                              other,
                              style: TextStyle(
                                fontSize: 13,
                                color: t.subInk,
                                fontFeatures: AppTheme.tabularNums,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Giderin kalemlere dağılımı; pay hem çizgi hem yüzdeyle yazılır.
class ShareRow extends StatelessWidget {
  const ShareRow(this.share, {super.key, required this.total});

  final CostShare share;

  /// Yüzdenin alındığı toplam (yakıt gösterilmeyen listede yalnız giderler).
  final double total;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final double part = total <= 0 ? 0 : share.amount / total;
    final int percent = (part * 100).round();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: kPageInset, vertical: 12),
      child: Row(
        children: <Widget>[
          IconTile(expenseIcon(share.category)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 10,
                    children: <Widget>[
                      Text(
                        share.label,
                        style: TextStyle(fontSize: 14.5, color: t.ink),
                      ),
                      Text(
                        TrFormatters.currency(share.amount),
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: t.ink,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Meter(
                        part,
                        color: share.category == null
                            ? t.chartFuel
                            : t.chartExpense,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      tr('%{0}', <Object?>[percent]),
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
          ),
        ],
      ),
    );
  }
}

/// Ad, sayı ve isteğe bağlı kısa açıklama.
class Figure {
  const Figure(this.label, this.value, this.format, {this.note});

  final String label;
  final double value;
  final String Function(double v) format;
  final String? note;
}

class _FigureText extends StatelessWidget {
  const _FigureText(this.figure, {required this.ink, required this.sub});

  final Figure figure;
  final Color ink;
  final Color sub;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(figure.label, style: TextStyle(fontSize: 13, color: sub)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Grow(
            milliseconds: 800,
            builder: (_, double g) => Text(
              figure.format(figure.value * g),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.4,
                color: ink,
                fontFeatures: AppTheme.tabularNums,
              ),
            ),
          ),
        ),
        if (figure.note != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              figure.note!,
              style: TextStyle(
                fontSize: 12.5,
                color: sub,
                fontFeatures: AppTheme.tabularNums,
              ),
            ),
          ),
      ],
    ),
  );
}

/// Petrol paneldeki göstergeler: dar ekranda ikişer, genişte yan yana.
class HeroFigures extends StatelessWidget {
  const HeroFigures(this.figures, {super.key});

  final List<Figure> figures;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints box) {
      final bool wide = box.maxWidth >= 560;
      final double half = (box.maxWidth - 16) / 2;
      return Wrap(
        spacing: 16,
        runSpacing: 14,
        children: <Widget>[
          for (final (int i, Figure f) in figures.indexed)
            SizedBox(
              width: wide
                  ? (box.maxWidth - 16 * (figures.length - 1)) / figures.length
                  : i == figures.length - 1 && i.isEven
                  ? box.maxWidth
                  : half,
              child: _FigureText(
                f,
                ink: AppColors.onPetrol,
                sub: AppColors.onPetrolSub,
              ),
            ),
        ],
      );
    },
  );
}

/// Kart içinde dört gösterge: 2x2, geniş ekranda tek sıra.
class FigureCard extends StatelessWidget {
  const FigureCard(this.figures, {super.key});

  final List<Figure> figures;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final int columns = box.maxWidth >= 600 ? figures.length : 2;
        return Section(
          children: <Widget>[
            for (int row = 0; row < figures.length; row += columns)
              IntrinsicHeight(
                child: Row(
                  children: <Widget>[
                    for (
                      int i = row;
                      i < math.min(row + columns, figures.length);
                      i++
                    ) ...<Widget>[
                      if (i > row) VerticalDivider(width: 1, color: t.border),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: kPageInset,
                            vertical: 12,
                          ),
                          child: _FigureText(
                            figures[i],
                            ink: t.ink,
                            sub: t.subInk,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
