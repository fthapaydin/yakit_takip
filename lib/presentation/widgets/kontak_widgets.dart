import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Kontak marka amblemi: Koyu arduvaz kadran içinde minimalist İsviçre
/// takometre yayı ve yakıt damlası merkezli bakır-kehribar ibre.
class KontakBrandMark extends StatelessWidget {
  const KontakBrandMark({
    super.key,
    this.size = 34,
    this.showWordmark = false,
  });

  final double size;
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final Widget badge = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.slateDark,
        borderRadius: BorderRadius.circular(size * 0.26),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        'assets/brand/kontak_icon_1024.png',
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => CustomPaint(
          painter: _KontakGaugeLogoPainter(),
        ),
      ),
    );

    if (!showWordmark) return badge;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        badge,
        const SizedBox(width: 10),
        Text(
          'KONTAK',
          style: TextStyle(
            fontSize: size * 0.46,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.4,
            color: t.ink,
          ),
        ),
      ],
    );
  }
}

class _KontakGaugeLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height * 0.56);
    final double outerR = size.width * 0.36;

    // İsviçre saat / takometre tarzı 240 derece kadran çentikleri
    const int totalTicks = 24;
    const double startDeg = 150.0;
    const double sweepDeg = 240.0;

    for (int i = 0; i <= totalTicks; i++) {
      final bool isMajor = i % 4 == 0;
      final double rad = (startDeg + (sweepDeg / totalTicks) * i) * (math.pi / 180.0);
      final double innerR = outerR * (isMajor ? 0.78 : 0.86);
      final Offset p1 = Offset(
        center.dx + math.cos(rad) * innerR,
        center.dy + math.sin(rad) * innerR,
      );
      final Offset p2 = Offset(
        center.dx + math.cos(rad) * outerR,
        center.dy + math.sin(rad) * outerR,
      );
      final Paint tickPaint = Paint()
        ..color = const Color(0xFFF4F2EC).withValues(alpha: isMajor ? 0.95 : 0.62)
        ..strokeWidth = size.width * (isMajor ? 0.048 : 0.026)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(p1, p2, tickPaint);
    }

    // Yakıt damlası merkezli bakır-kehribar ibre (~saat 1:30 yönü)
    const double needleAngle = -56 * (math.pi / 180.0);
    final Offset needleTip = Offset(
      center.dx + math.cos(needleAngle) * (outerR * 0.76),
      center.dy + math.sin(needleAngle) * (outerR * 0.76),
    );
    final Offset tailTip = Offset(
      center.dx - math.cos(needleAngle) * (outerR * 0.22),
      center.dy - math.sin(needleAngle) * (outerR * 0.22),
    );

    final Paint copperPaint = Paint()
      ..color = AppColors.fuelAmberBright
      ..strokeWidth = size.width * 0.062
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(tailTip, needleTip, copperPaint);

    // Merkez damla göbek
    final Paint hubPaint = Paint()..color = AppColors.fuelAmberBright;
    canvas.drawCircle(center, size.width * 0.095, hubPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class KontakTabOption<T> {
  const KontakTabOption({
    required this.value,
    required this.label,
  });

  final T value;
  final String label;
}

/// Material 3 SegmentedButton'ın kelime kırma ("Fiyatl\nar") ve soluk mavi
/// şablon görünümünü ortadan kaldıran özel tek satırlı sekme çubuğu.
class KontakTrackTabs<T> extends StatelessWidget {
  const KontakTrackTabs({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<KontakTabOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);

    return Container(
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(
        color: t.muted,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.border, width: 0.8),
      ),
      child: Row(
        children: options.map((KontakTabOption<T> opt) {
          final bool active = opt.value == selected;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(opt.value),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 8.5,
                ),
                decoration: BoxDecoration(
                  color: active ? t.card : Colors.transparent,
                  borderRadius: BorderRadius.circular(7.5),
                  border: active
                      ? Border.all(color: t.border, width: 0.8)
                      : null,
                ),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    opt.label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      color: active ? t.ink : t.subInk,
                      letterSpacing: -0.1,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(growable: false),
      ),
    );
  }
}

/// 4'ten fazla seçenek (örn. Hesaplayıcı modları veya Yakıt türleri) için
/// yatay kaydırılabilir, kelime bölmeyen kompakt hap seçici.
class KontakModeChips<T> extends StatelessWidget {
  const KontakModeChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<KontakTabOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: options.map((KontakTabOption<T> opt) {
          final bool active = opt.value == selected;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => onChanged(opt.value),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: active
                      ? (t.isDark ? AppColors.fuelAmberBright : AppColors.slateDark)
                      : t.card,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: active
                        ? Colors.transparent
                        : t.border,
                  ),
                ),
                child: Text(
                  opt.label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    color: active ? Colors.white : t.subInk,
                  ),
                ),
              ),
            ),
          );
        }).toList(growable: false),
      ),
    );
  }
}

class KontakEmptyState extends StatelessWidget {
  const KontakEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: t.muted,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 26, color: t.accent),
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: t.ink,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    subtitle!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: t.subInk,
                      height: 1.35,
                    ),
                  ),
                ],
                if (actionLabel != null && onAction != null) ...<Widget>[
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: onAction,
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(actionLabel!),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
