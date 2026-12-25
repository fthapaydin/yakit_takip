import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/formatters/tr_formatters.dart';
import '../../core/theme/app_theme.dart';
import 'cards.dart';
import 'wide_layout.dart';

/// Sayfa kenar boşluğu; bant içi satırlar da aynı hizadan başlar.
const double kPageInset = 16;

/// Kontak işareti: "aç" konumuna çevrilmiş kontak yuvası.
class KontakBrandMark extends StatelessWidget {
  const KontakBrandMark({
    super.key,
    this.size = 34,
    this.tickColor,
    this.turn = 1,
  });

  final double size;

  /// Yuvanın çevresindeki konum çizgileri; koyu panelde açık renk verilir.
  final Color? tickColor;

  /// Anahtarın dönüşü: 0 kapalı, 1 kontak açık.
  final double turn;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _IgnitionPainter(tickColor ?? AppColors.onPetrolSub, turn),
      ),
    );
  }
}

class _IgnitionPainter extends CustomPainter {
  const _IgnitionPainter(this.tickColor, this.turn);

  final Color tickColor;
  final double turn;

  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.width;
    final Offset c = Offset(s / 2, s / 2);
    canvas.drawCircle(c, s * 0.33, Paint()..color = AppColors.signal);

    // Kapalı – kontak – marş konumları; anahtar ikincide durur.
    for (final double deg in <double>[-90, -45, 0]) {
      final double a = deg * math.pi / 180;
      final Offset dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        c + dir * (s * 0.40),
        c + dir * (s * 0.49),
        Paint()
          ..color = deg == -45 && turn >= 0.95 ? AppColors.signal : tickColor
          ..strokeWidth = s * 0.055
          ..strokeCap = StrokeCap.butt,
      );
    }

    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(math.pi / 4 * turn)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: s * 0.115,
            height: s * 0.42,
          ),
          Radius.circular(s * 0.03),
        ),
        Paint()..color = AppColors.petrolDeep,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(covariant _IgnitionPainter old) =>
      old.tickColor != tickColor || old.turn != turn;
}

/// Türk plakası. Gerçek plaka gibi her iki temada da beyazdır.
class PlateBadge extends StatelessWidget {
  const PlateBadge(this.plate, {super.key, this.large = false});

  final String plate;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final double h = large ? 32 : 24;
    return Semantics(
      label: tr('Plaka {0}', <Object?>[TrFormatters.plate(plate)]),
      excludeSemantics: true,
      child: Container(
        height: h,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(4),
        ),
        foregroundDecoration: BoxDecoration(
          border: Border.all(color: AppColors.plateInk, width: 1.2),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: large ? 17 : 13,
              color: AppColors.plateBlue,
              alignment: Alignment.bottomCenter,
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                'TR',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: large ? 8.5 : 6.5,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: large ? 9 : 6),
              child: Text(
                TrFormatters.plate(plate),
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: large ? 17 : 12.5,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  letterSpacing: large ? 0.6 : 0.3,
                  color: AppColors.plateInk,
                  fontFeatures: AppTheme.tabularNums,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mekanik kilometre sayacı. Değer değişince basamaklar döner
/// (sistemde animasyon kapalıysa doğrudan son değere geçer).
class OdometerDrums extends StatelessWidget {
  const OdometerDrums({super.key, required this.km});

  final int km;

  @override
  Widget build(BuildContext context) {
    final String raw = math.max(0, km).toString();
    final String digits = raw.padLeft(6, '0');
    final int leadingZeros = digits.length - raw.length;
    final bool still = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      label: TrFormatters.km(km),
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            for (int i = 0; i < digits.length; i++) ...<Widget>[
              if (i > 0 && (digits.length - i) % 3 == 0)
                const SizedBox(width: 10)
              else if (i > 0)
                const SizedBox(width: 3),
              _Drum(
                digit: int.parse(digits[i]),
                dim: i < leadingZeros,
                duration: still
                    ? Duration.zero
                    : Duration(milliseconds: 500 + i * 70),
              ),
            ],
            const Padding(
              padding: EdgeInsets.only(left: 10, bottom: 5),
              child: Text(
                'km',
                style: TextStyle(fontSize: 17, color: AppColors.onPetrolSub),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Drum extends StatelessWidget {
  const _Drum({required this.digit, required this.dim, required this.duration});

  static const double _w = 37;
  static const double _h = 54;

  final int digit;
  final bool dim;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final TextStyle style = TextStyle(
      fontFamily: AppTheme.fontFamily,
      fontSize: 36,
      height: 1,
      fontWeight: FontWeight.w600,
      color: AppColors.onPetrol.withValues(alpha: dim ? 0.35 : 1),
      fontFeatures: AppTheme.tabularNums,
    );
    Widget cell(int d) => SizedBox(
      width: _w,
      height: _h,
      child: Center(
        child: Text('$d', textScaler: TextScaler.noScaling, style: style),
      ),
    );

    return Container(
      width: _w,
      height: _h,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.petrolDeep,
        borderRadius: BorderRadius.circular(4),
      ),
      // Silindirin üst ve alt kıvrımı
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color(0x66000000),
            Color(0x00000000),
            Color(0x00000000),
            Color(0x66000000),
          ],
          stops: <double>[0, 0.26, 0.74, 1],
        ),
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: digit.toDouble()),
        duration: duration,
        curve: Curves.easeOutCubic,
        builder: (BuildContext context, double v, _) {
          final int low = v.floor();
          final double frac = v - low;
          return Stack(
            children: <Widget>[
              Positioned(top: -frac * _h, child: cell(low)),
              if (frac > 0)
                Positioned(top: (1 - frac) * _h, child: cell((low + 1) % 10)),
            ],
          );
        },
      ),
    );
  }
}

/// Ekranı kenardan kenara kaplayan petrol panel, arkasında kadran çizgileri.
class HeroPanel extends StatelessWidget {
  const HeroPanel({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: heroDecoration(context),
      child: CustomPaint(
        painter: const DialPainter(),
        child: Padding(
          padding:
              padding ??
              const EdgeInsets.fromLTRB(kPageInset, 12, kPageInset, 20),
          child: child,
        ),
      ),
    );
  }
}

BoxDecoration heroDecoration(BuildContext context, {double radius = 0}) {
  final KontakTokens t = KontakTokens.of(context);
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: <Color>[t.hero, t.isDark ? t.bg : AppColors.petrolDeep],
    ),
  );
}

/// Sayacın arkasındaki kadran çizgileri.
class DialPainter extends CustomPainter {
  const DialPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // Geniş ekranda göstergelerin değil sayacın arkasında kalır
    final double r = math.min(size.width * 0.52, 230);
    final Offset c = Offset(size.width > 560 ? r : size.width / 2, r);
    final Paint p = Paint()
      ..color = AppColors.onPetrolSub.withValues(alpha: 0.22)
      ..strokeWidth = 1.4;
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    for (int i = 0; i <= 60; i++) {
      final double a = math.pi * (0.85 + i * 1.3 / 60);
      final Offset dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        c + dir * (r * (i % 5 == 0 ? 0.88 : 0.94)),
        c + dir * r,
        p,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant DialPainter old) => false;
}

/// Bölüm kartlarının köşe yarıçapı; düğme ve alanlar [AppTheme.radius].
const double kCardRadius = 14;

/// Bölüm başlığı ve sağındaki metin düğmesi.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.trailing});

  final String title;

  /// (etiket, işlem)
  final (String, VoidCallback)? action;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: kPageInset + 2, right: 8, top: 6),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: KontakTokens.of(context).ink,
                ),
              ),
            ),
          ),
          if (trailing != null)
            Padding(
              padding: const EdgeInsets.only(left: 10, right: 10),
              child: trailing,
            ),
          if (action != null)
            TextButton(onPressed: action!.$2, child: Text(action!.$1)),
        ],
      ),
    ),
  );
}

/// Başlık + yuvarlak köşeli kart. Satırlar ince çizgiyle ayrılır.
class Section extends StatelessWidget {
  const Section({
    super.key,
    this.title,
    this.action,
    this.trailing,
    required this.children,
    this.divided = true,
  });

  final String? title;

  /// Başlığın sağındaki metin düğmesi: (etiket, işlem)
  final (String, VoidCallback)? action;
  final Widget? trailing;
  final List<Widget> children;
  final bool divided;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (title != null)
          SectionHeader(title!, action: action, trailing: trailing)
        else
          const SizedBox(height: 14),
        // Material: satırlardaki dokunma dalgası bandın üstünde görünsün
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: kPageInset),
          child: Material(
            color: t.card,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(kCardRadius),
              side: BorderSide(color: t.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (int i = 0; i < children.length; i++) ...<Widget>[
                  if (divided && i > 0) const Divider(),
                  children[i],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Defter satırı: solda ad, sağda değer.
class LedgerRow extends StatelessWidget {
  const LedgerRow({
    super.key,
    required this.label,
    this.value,
    this.note,
    this.valueColor,
    this.labelColor,
    this.icon,
    this.iconLevel,
    this.onTap,
    this.dense = false,
  });

  final String label;
  final String? value;

  /// Adın altında ikincil bilgi.
  final String? note;
  final Color? valueColor;
  final Color? labelColor;
  final IconData? icon;
  final NoticeLevel? iconLevel;
  final VoidCallback? onTap;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    // Büyük yazıda değer yarım sütuna sığmaz, tutar ortadan bölünürdü
    final bool below = value != null && isBigText(context);
    final Widget? amount = value == null
        ? null
        : Text(
            value!,
            textAlign: below ? TextAlign.left : TextAlign.right,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: valueColor ?? t.ink,
              fontFeatures: AppTheme.tabularNums,
            ),
          );
    final Widget row = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: kPageInset,
        vertical: dense
            ? 6
            : icon != null
            ? 10
            : 14,
      ),
      child: Row(
        children: <Widget>[
          if (icon != null) ...<Widget>[
            IconTile(icon!, level: iconLevel),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14.5,
                    color:
                        labelColor ??
                        (onTap != null || !dense ? t.ink : t.subInk),
                  ),
                ),
                if (note != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      note!,
                      style: TextStyle(
                        fontSize: 13,
                        color: t.subInk,
                        fontFeatures: AppTheme.tabularNums,
                      ),
                    ),
                  ),
                if (below) amount!,
              ],
            ),
          ),
          if (amount != null && !below) ...<Widget>[
            const SizedBox(width: 14),
            Expanded(child: amount),
          ],
          if (onTap != null)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Icon(Icons.chevron_right, size: 20, color: t.hintInk),
            ),
        ],
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}

/// Dokununca ayrıntısı açılan satır (yakıt, gider, hatırlatıcı listeleri).
class ExpandRow extends StatefulWidget {
  const ExpandRow({super.key, required this.header, required this.details});

  final Widget header;
  final Widget details;

  @override
  State<ExpandRow> createState() => _ExpandRowState();
}

class _ExpandRowState extends State<ExpandRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          button: true,
          expanded: _open,
          child: InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: kPageInset,
                vertical: 13,
              ),
              child: widget.header,
            ),
          ),
        ),
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: _open
              ? widget.details
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// Açılan ayrıntının altındaki eylemler.
class RowActions extends StatelessWidget {
  const RowActions({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
    child: Wrap(children: children),
  );
}

/// Kırmızı metin düğmesi (sil, çıkış).
class DangerTextButton extends StatelessWidget {
  const DangerTextButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: KontakTokens.of(context).danger,
    ),
    onPressed: onPressed,
    child: Text(label),
  );
}

/// Tek satırlık durum bildirimi (uyarı, hata, sonuç).
class NoticeBar extends StatelessWidget {
  const NoticeBar(
    this.message, {
    super.key,
    this.level = NoticeLevel.danger,
    this.onTap,
    this.fullBleed = false,
  });

  final String message;
  final NoticeLevel level;
  final VoidCallback? onTap;
  final bool fullBleed;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final (Color bg, Color fg) = switch (level) {
      NoticeLevel.danger => (t.dangerBg, t.danger),
      NoticeLevel.warning => (t.warningBg, t.warning),
      NoticeLevel.positive => (t.positiveBg, t.positive),
      NoticeLevel.neutral => (t.muted, t.ink),
    };
    return Semantics(
      liveRegion: level == NoticeLevel.danger,
      child: Material(
        color: bg,
        borderRadius: fullBleed ? null : BorderRadius.circular(AppTheme.radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: fullBleed ? kPageInset : 14,
              vertical: onTap != null ? 13 : 10,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: fg,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                ),
                if (onTap != null)
                  Icon(Icons.chevron_right, size: 20, color: fg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum NoticeLevel { danger, warning, positive, neutral }

class KontakTabOption<T> {
  const KontakTabOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// Sayfa sekmeleri: düz metin, seçilinin altında çizgi.
class KontakPageTabs<T> extends StatelessWidget {
  const KontakPageTabs({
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
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: <Widget>[
            for (final KontakTabOption<T> opt in options)
              Semantics(
                button: true,
                selected: opt.value == selected,
                child: InkWell(
                  onTap: () => onChanged(opt.value),
                  child: Container(
                    height: 46,
                    margin: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          width: 3,
                          color: opt.value == selected
                              ? t.accent
                              : Colors.transparent,
                        ),
                      ),
                    ),
                    child: Text(
                      opt.label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: opt.value == selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: opt.value == selected ? t.ink : t.subInk,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Form içi 2–3 seçenekli anahtar. Kelime bölmez.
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
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: t.muted,
        borderRadius: BorderRadius.circular(AppTheme.radius),
      ),
      child: Row(
        children: <Widget>[
          for (final KontakTabOption<T> opt in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: opt.value == selected,
                child: Material(
                  color: opt.value == selected ? t.card : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppTheme.radius - 3),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onChanged(opt.value),
                    child: Container(
                      height: 42,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          opt.label,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: opt.value == selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: opt.value == selected ? t.ink : t.subInk,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 4'ten fazla seçenek için satıra sığmayınca alta geçen seçici.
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
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final KontakTabOption<T> opt in options)
          Semantics(
            button: true,
            selected: opt.value == selected,
            child: Material(
              color: opt.value == selected ? t.accentBg : t.card,
              shape: StadiumBorder(
                side: BorderSide(
                  color: opt.value == selected ? t.accent : t.border,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onChanged(opt.value),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Text(
                    opt.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: opt.value == selected ? t.accent : t.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Boş ekran: sola hizalı kısa metin ve tek eylem.
class KontakEmptyState extends StatelessWidget {
  const KontakEmptyState({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.icon,
    this.secondLabel,
    this.onSecond,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondLabel;
  final VoidCallback? onSecond;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(kPageInset, 48, kPageInset, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (icon != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: IconTile(icon!),
              ),
            ),
          Text(
            title,
            style: TextStyle(
              fontSize: 26,
              height: 1.2,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.6,
              color: t.ink,
            ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              subtitle!,
              style: TextStyle(fontSize: 15, height: 1.4, color: t.subInk),
            ),
          ],
          if (actionLabel != null && onAction != null) ...<Widget>[
            const SizedBox(height: 22),
            PageAction(label: actionLabel!, onPressed: onAction),
          ],
          if (secondLabel != null) ...<Widget>[
            const SizedBox(height: 6),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: onSecond,
              child: Text(secondLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

/// Alt pencerelerin ortak açılışı; geniş ekranda ortada açılır.
Future<T?> showKontakSheet<T>(BuildContext context, WidgetBuilder builder) =>
    isWideLayout(context)
    ? showDialog<T>(
        context: context,
        builder: (BuildContext ctx) => Dialog(
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: builder(ctx),
          ),
        ),
      )
    : showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: builder,
      );

/// Alt pencere gövdesi: başlık, alanlar, hata satırı, tek ana düğme.
/// Hata pencerenin içinde gösterilir; SnackBar arkada kalıp görünmüyordu.
class SheetBody extends StatelessWidget {
  const SheetBody({
    super.key,
    required this.title,
    required this.children,
    this.error,
    this.submitLabel,
    this.onSubmit,
    this.busy = false,
    this.destructive = false,
  });

  final String title;
  final List<Widget> children;
  final String? error;
  final String? submitLabel;
  final VoidCallback? onSubmit;
  final bool busy;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        kPageInset,
        20,
        kPageInset,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                  color: t.ink,
                ),
              ),
            ),
            const SizedBox(height: 16),
            for (int i = 0; i < children.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 12),
              children[i],
            ],
            if (error != null) ...<Widget>[
              const SizedBox(height: 12),
              NoticeBar(error!),
            ],
            if (submitLabel != null) ...<Widget>[
              const SizedBox(height: 20),
              BusyButton(
                label: submitLabel!,
                onPressed: onSubmit,
                busy: busy,
                destructive: destructive,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// İşlem sürerken kilitlenen ana düğme.
class BusyButton extends StatelessWidget {
  const BusyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.destructive = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final bool destructive;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: destructive
        ? FilledButton.styleFrom(
            backgroundColor: KontakTokens.of(context).danger,
            foregroundColor: KontakTokens.of(context).onDanger,
          )
        : null,
    onPressed: busy ? null : onPressed,
    child: busy
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          )
        : Text(label),
  );
}

/// Bant içinde ad + anahtar.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.note,
    this.icon,
    this.inset = kPageInset,
  });

  final String label;
  final String? note;
  final IconData? icon;
  final bool value;
  final ValueChanged<bool> onChanged;
  final double inset;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.symmetric(horizontal: inset),
    dense: true,
    value: value,
    onChanged: onChanged,
    horizontalTitleGap: 12,
    secondary: icon == null ? null : IconTile(icon!),
    title: Text(
      label,
      style: TextStyle(fontSize: 14.5, color: KontakTokens.of(context).ink),
    ),
    subtitle: note == null
        ? null
        : Text(
            note!,
            style: TextStyle(
              fontSize: 13,
              color: KontakTokens.of(context).subInk,
            ),
          ),
  );
}

/// Dokununca tarih seçtiren, metin alanı görünümünde kutu.
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final String? value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(AppTheme.radius),
    onTap: onTap,
    child: InputDecorator(
      isEmpty: value == null,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: value != null && onClear != null
            ? IconButton(
                tooltip: tr('Temizle'),
                onPressed: onClear,
                icon: const Icon(Icons.clear, size: 18),
              )
            : const Icon(Icons.expand_more, size: 20),
      ),
      child: value == null
          ? null
          : Text(
              value!,
              style: const TextStyle(
                fontSize: 16,
                fontFeatures: AppTheme.tabularNums,
              ),
            ),
    ),
  );
}

/// Şifre alanındaki göster/gizle düğmesi.
class ObscureToggle extends StatelessWidget {
  const ObscureToggle({
    super.key,
    required this.obscured,
    required this.onChanged,
  });

  final bool obscured;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: obscured ? tr('Şifreyi göster') : tr('Şifreyi gizle'),
    onPressed: () => onChanged(!obscured),
    icon: Icon(
      obscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
      size: 20,
    ),
  );
}
