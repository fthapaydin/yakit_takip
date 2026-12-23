import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/formatters/tr_formatters.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/services/file_export.dart';
import '../../domain/entities/expense_and_reminder.dart';
import '../../domain/entities/fuel_entry.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/services/year_summary.dart';
import 'kontak_widgets.dart';

/// Yılın tek kartı ve paylaşılan görseli (spec 23 §4).
class YearSection extends StatefulWidget {
  const YearSection({
    super.key,
    required this.vehicle,
    required this.entries,
    required this.expenses,
  });

  final Vehicle vehicle;
  final List<FuelEntry> entries;
  final List<VehicleExpense> expenses;

  @override
  State<YearSection> createState() => _YearSectionState();
}

class _YearSectionState extends State<YearSection> {
  int? _picked;
  bool _busy = false;

  Future<void> _share(BuildContext anchor, YearSummary y) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final Uint8List png = await renderYearImage(y);
      if (!anchor.mounted) return;
      await FileExport.deliver(
        anchor,
        fileName: 'kontak_${y.year}.png',
        bytes: png,
        mimeType: 'image/png',
      );
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(content: Text(tr('Görsel hazırlanamadı.'))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final List<int> years = YearSummary.years(
      entries: widget.entries,
      expenses: widget.expenses,
    );
    final YearSummary? y = years.isEmpty
        ? null
        : YearSummary.build(
            vehicle: widget.vehicle,
            entries: widget.entries,
            expenses: widget.expenses,
            year: years.contains(_picked) ? _picked! : years.first,
          );
    if (y == null) return const SizedBox.shrink();
    final bool road = y.distanceKm > 0;
    final String money = TrFormatters.currency(y.totalCost);
    return Section(
      title: tr('Yıl özeti'),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(kPageInset, 14, kPageInset, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (years.length > 1) ...<Widget>[
                KontakModeChips<int>(
                  selected: y.year,
                  onChanged: (int v) => setState(() => _picked = v),
                  options: <KontakTabOption<int>>[
                    for (final int v in years.take(5))
                      KontakTabOption<int>(value: v, label: '$v'),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          road ? TrFormatters.km(y.distanceKm) : money,
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.5,
                            color: t.ink,
                            fontFeatures: AppTheme.tabularNums,
                          ),
                        ),
                      ),
                      Text(
                        road
                            ? tr('{0} yılında, {1}', <Object?>[y.year, money])
                            : tr('{0} gideri', <Object?>[y.year]),
                        style: TextStyle(
                          fontSize: 13.5,
                          color: t.subInk,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                    ],
                  ),
                  Builder(
                    // iPad'de paylaşım penceresi düğmenin yanında açılır
                    builder: (BuildContext anchor) => OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: _busy ? null : () => _share(anchor, y),
                      icon: const Icon(Icons.ios_share, size: 18),
                      label: Text(tr('Görsel al')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        for (final (String label, String value) in y.lines)
          LedgerRow(dense: true, label: label, value: value),
      ],
    );
  }
}

/// 1080×1350 PNG. Plaka, sürücü ve not yazılmaz.
Future<Uint8List> renderYearImage(YearSummary y) async {
  const double w = 1080;
  const double h = 1350;
  const double x = 84;
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, w, h),
    Paint()..color = AppColors.petrol,
  );
  final Paint tick = Paint()
    ..color = AppColors.onPetrol.withValues(alpha: 0.13)
    ..strokeWidth = 4;
  for (int i = 0; i <= 60; i++) {
    final double a = math.pi * (0.85 + i * 1.3 / 60);
    final Offset dir = Offset(math.cos(a), math.sin(a));
    const Offset c = Offset(w / 2, 640);
    canvas.drawLine(c + dir * (i % 5 == 0 ? 520 : 555), c + dir * 592, tick);
  }

  /// Yazının taban çizgisi [baseline] üstüne oturur; kapladığı eni döndürür.
  double write(
    String text,
    double baseline,
    double size,
    FontWeight weight,
    Color color, {
    bool right = false,
    double room = w - 2 * x,
  }) {
    final TextPainter p = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: AppTheme.fontFamily,
          fontSize: size,
          fontWeight: weight,
          color: color,
          fontFeatures: AppTheme.tabularNums,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: room);
    p.paint(
      canvas,
      Offset(
        right ? w - x - p.width : x,
        baseline - p.computeDistanceToActualBaseline(TextBaseline.alphabetic),
      ),
    );
    final double used = p.width;
    p.dispose();
    return used;
  }

  const Color ink = AppColors.onPetrol;
  const Color sub = AppColors.onPetrolSub;
  final String money = TrFormatters.currency(y.totalCost);
  final bool road = y.distanceKm > 0;
  final String big = road ? TrFormatters.km(y.distanceKm) : money;
  write('${y.year}', 190, 104, FontWeight.w700, AppColors.signal);
  write(y.vehicleName, 256, 40, FontWeight.w400, sub);
  // On milyonluk tutar da kırpılmadan sığsın
  write(big, 490, big.length > 12 ? 96 : 132, FontWeight.w700, ink);
  write(
    road ? tr('{0} harcandı', <Object?>[money]) : tr('harcandı'),
    560,
    44,
    FontWeight.w400,
    sub,
  );
  final List<(String, String)> lines = y.lines;
  final double step = math.min(82, 560 / lines.length);
  for (int i = 0; i < lines.length; i++) {
    final double at = 670 + i * step;
    canvas.drawRect(
      Rect.fromLTWH(x, at - step * 0.62, w - 2 * x, 2),
      Paint()..color = sub.withValues(alpha: 0.28),
    );
    final double used = write(
      lines[i].$1,
      at,
      34,
      FontWeight.w400,
      sub,
      room: 430,
    );
    write(
      lines[i].$2,
      at,
      36,
      FontWeight.w600,
      ink,
      right: true,
      room: w - 2 * x - used - 32,
    );
  }
  write('Kontak', h - 62, 34, FontWeight.w700, ink);

  final ui.Picture picture = recorder.endRecording();
  final ui.Image image = await picture.toImage(w.toInt(), h.toInt());
  final ByteData? data = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  return data!.buffer.asUint8List();
}
