import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/services/analytics_and_export_service.dart';
import '../../widgets/cards.dart';
import '../../widgets/kontak_widgets.dart';

TextPainter _label(String s, Color color, {bool strong = false}) => TextPainter(
  text: TextSpan(
    text: s,
    style: TextStyle(
      fontFamily: AppTheme.fontFamily,
      fontSize: 12,
      fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
      color: color,
      fontFeatures: AppTheme.tabularNums,
    ),
  ),
  textDirection: TextDirection.ltr,
)..layout();

class _Headline extends StatelessWidget {
  const _Headline({required this.value, required this.caption});

  final String value;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.7,
              color: t.ink,
              fontFeatures: AppTheme.tabularNums,
            ),
          ),
        ),
        Text(caption, style: TextStyle(fontSize: 13.5, color: t.subInk)),
      ],
    );
  }
}

/// Son 6 ayın gideri. Aya dokununca üstteki tutar o aya geçer.
class MonthlyCostChart extends StatefulWidget {
  const MonthlyCostChart({super.key, required this.buckets});

  final List<MonthlyCostBucket> buckets;

  @override
  State<MonthlyCostChart> createState() => _MonthlyCostChartState();
}

class _MonthlyCostChartState extends State<MonthlyCostChart> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final List<MonthlyCostBucket> b = widget.buckets;
    if (b.isEmpty) return const SizedBox.shrink();
    int index =
        _picked ?? b.lastIndexWhere((MonthlyCostBucket m) => m.totalCost > 0);
    if (index < 0 || index >= b.length) index = b.length - 1;
    final MonthlyCostBucket sel = b[index];
    final bool hasExpense = b.any((MonthlyCostBucket m) => m.expenseCost > 0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(kPageInset, 14, kPageInset, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _Headline(
            value: TrFormatters.currency(sel.totalCost),
            caption: TrFormatters.monthYear(DateTime(sel.year, sel.month)),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) => Semantics(
              label: <String>[
                for (final MonthlyCostBucket m in b)
                  '${m.label} ${TrFormatters.currency(m.totalCost)}',
              ].join(', '),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (TapDownDetails d) => setState(
                  () => _picked = (d.localPosition.dx / box.maxWidth * b.length)
                      .floor()
                      .clamp(0, b.length - 1),
                ),
                child: Grow(
                  builder: (_, double g) => CustomPaint(
                    size: Size(box.maxWidth, 150),
                    painter: _BarsPainter(
                      buckets: b,
                      selected: index,
                      t: t,
                      grow: g,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (hasExpense)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Wrap(
                spacing: 18,
                runSpacing: 4,
                children: <Widget>[
                  _Legend(
                    t.chartFuel,
                    tr('Yakıt {0}', <Object?>[
                      TrFormatters.currency(sel.fuelCost),
                    ]),
                  ),
                  _Legend(
                    t.chartExpense,
                    tr('Bakım ve gider {0}', <Object?>[
                      TrFormatters.currency(sel.expenseCost),
                    ]),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 7),
      Flexible(
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: KontakTokens.of(context).subInk,
            fontFeatures: AppTheme.tabularNums,
          ),
        ),
      ),
    ],
  );
}

class _BarsPainter extends CustomPainter {
  const _BarsPainter({
    required this.buckets,
    required this.selected,
    required this.t,
    required this.grow,
  });

  /// Sütunların açılıştaki boyu (0-1).
  final double grow;
  final List<MonthlyCostBucket> buckets;
  final int selected;
  final KontakTokens t;

  @override
  void paint(Canvas canvas, Size size) {
    const double axis = 26;
    final double h = size.height - axis;
    final double slot = size.width / buckets.length;
    final double barW = math.min(40, slot * 0.56);
    double maxV = 0;
    for (final MonthlyCostBucket b in buckets) {
      maxV = math.max(maxV, b.totalCost);
    }

    canvas.drawLine(
      Offset(0, h),
      Offset(size.width, h),
      Paint()..color = t.border,
    );

    void bar(double x, double bottom, double height, Color color, bool top) {
      const Radius r = Radius.circular(4);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(x, bottom - height, barW, height),
          topLeft: top ? r : Radius.zero,
          topRight: top ? r : Radius.zero,
        ),
        Paint()..color = color,
      );
    }

    for (int i = 0; i < buckets.length; i++) {
      final MonthlyCostBucket b = buckets[i];
      final bool on = i == selected;
      final double x = i * slot + (slot - barW) / 2;
      final double alpha = on ? 1 : 0.45;
      if (maxV > 0) {
        final double fuel = b.fuelCost / maxV * h * grow;
        final double exp = b.expenseCost / maxV * h * grow;
        // Üst üste iki parça arasında 2 px boşluk
        final double gap = fuel > 0 && exp > 4 ? 2 : 0;
        if (fuel > 0) {
          bar(x, h, fuel, t.chartFuel.withValues(alpha: alpha), exp <= 0);
        }
        if (exp > 0) {
          bar(
            x,
            h - fuel - gap,
            math.max(1, exp - gap),
            t.chartExpense.withValues(alpha: alpha),
            true,
          );
        }
      }
      final TextPainter tp = _label(
        TrFormatters.shortMonth(DateTime(b.year, b.month)),
        on ? t.ink : t.subInk,
        strong: on,
      );
      tp.paint(canvas, Offset(i * slot + (slot - tp.width) / 2, h + 8));
    }
  }

  @override
  bool shouldRepaint(covariant _BarsPainter old) =>
      old.buckets != buckets ||
      old.selected != selected ||
      old.grow != grow ||
      old.t != t;
}

/// Dolumdan doluma değişen bir değer (tüketim, ödenen birim fiyat).
/// Noktaya dokununca üstteki sayı ona geçer.
class TrendChart extends StatefulWidget {
  const TrendChart({
    super.key,
    required this.points,
    required this.format,
    this.average,
    this.expense = false,
  });

  /// (tarih, değer), eskiden yeniye.
  final List<(String, double)> points;
  final String Function(double v) format;
  final double? average;

  /// Para çizgileri gider rengiyle, tüketim yakıt rengiyle çizilir.
  final bool expense;

  @override
  State<TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends State<TrendChart> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final List<(String, double)> p = widget.points;
    if (p.length < 2) {
      return Padding(
        padding: const EdgeInsets.all(kPageInset),
        child: Text(tr('Grafik için üç dolum gerekir.')),
      );
    }
    int index = _picked ?? p.length - 1;
    if (index >= p.length) index = p.length - 1;
    final double? average = widget.average;

    return Padding(
      padding: const EdgeInsets.fromLTRB(kPageInset, 14, kPageInset, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _Headline(value: widget.format(p[index].$2), caption: p[index].$1),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) => Semantics(
              label: <String>[
                for (final (String date, double v) in p)
                  '$date ${widget.format(v)}',
              ].join(', '),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (TapDownDetails d) => setState(
                  () => _picked =
                      ((d.localPosition.dx - _LinePainter.side) /
                              (box.maxWidth - 2 * _LinePainter.side) *
                              (p.length - 1))
                          .round()
                          .clamp(0, p.length - 1),
                ),
                child: Grow(
                  milliseconds: 800,
                  builder: (_, double g) => CustomPaint(
                    size: Size(box.maxWidth, 140),
                    painter: _LinePainter(
                      points: p,
                      average: average,
                      selected: index,
                      color: widget.expense ? t.chartExpense : t.chartFuel,
                      grow: g,
                      t: t,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (average != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: <Widget>[
                  for (int i = 0; i < 2; i++)
                    Container(
                      width: 6,
                      height: 1.5,
                      margin: const EdgeInsets.only(right: 3),
                      color: t.hintInk,
                    ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      tr('Ortalama {0}', <Object?>[widget.format(average)]),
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
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter({
    required this.points,
    required this.selected,
    required this.color,
    required this.grow,
    required this.t,
    this.average,
  });

  static const double side = 7;

  final List<(String, double)> points;
  final int selected;
  final Color color;

  /// Çizginin soldan sağa açılan kısmı (0-1).
  final double grow;
  final double? average;
  final KontakTokens t;

  @override
  void paint(Canvas canvas, Size size) {
    const double axis = 24;
    const double top = 10;
    final double h = size.height - axis - top;
    double lo = double.infinity;
    double hi = double.negativeInfinity;
    for (final (_, double v) in points) {
      lo = math.min(lo, v);
      hi = math.max(hi, v);
    }
    final double? avg = average;
    if (avg != null) {
      lo = math.min(lo, avg);
      hi = math.max(hi, avg);
    }
    final double pad = math.max(0.3, (hi - lo) * 0.15);
    lo = math.max(0, lo - pad);
    hi += pad;

    double y(double v) => top + h - (v - lo) / (hi - lo) * h;
    double x(int i) => side + i * (size.width - 2 * side) / (points.length - 1);

    canvas.drawLine(
      Offset(0, top + h),
      Offset(size.width, top + h),
      Paint()..color = t.border,
    );

    if (avg != null) {
      final Paint dash = Paint()
        ..color = t.hintInk
        ..strokeWidth = 1;
      for (double dx = 0; dx < size.width; dx += 7) {
        canvas.drawLine(Offset(dx, y(avg)), Offset(dx + 3, y(avg)), dash);
      }
    }

    final Path path = Path();
    for (int i = 0; i < points.length; i++) {
      final Offset o = Offset(x(i), y(points[i].$2));
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, size.width * grow, size.height))
      ..drawPath(
        Path.from(path)
          ..lineTo(x(points.length - 1), top + h)
          ..lineTo(x(0), top + h)
          ..close(),
        Paint()..color = color.withValues(alpha: 0.1),
      )
      ..drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2,
      );
    for (int i = 0; i < points.length; i++) {
      final Offset o = Offset(x(i), y(points[i].$2));
      final bool on = i == selected;
      canvas
        ..drawCircle(o, on ? 7 : 5, Paint()..color = t.card)
        ..drawCircle(o, on ? 5.5 : 3, Paint()..color = color);
    }
    canvas.restore();

    final TextPainter first = _label(points.first.$1, t.subInk);
    final TextPainter last = _label(points.last.$1, t.subInk);
    final double ly = top + h + 7;
    first.paint(canvas, Offset(0, ly));
    last.paint(canvas, Offset(size.width - last.width, ly));
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) =>
      old.points != points ||
      old.selected != selected ||
      old.average != average ||
      old.grow != grow ||
      old.color != color ||
      old.t != t;
}
