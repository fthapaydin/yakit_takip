import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Bu genişlikten sonra alt menü yerine kenar menüsü kullanılır (spec 19).
const double kWideBreakpoint = 900;

const double kSideNavWidth = 232;

/// Defter satırlarında ad ile değer birbirinden kopmasın.
const double _maxContentWidth = 860;

bool isWideLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= kWideBreakpoint;

/// Sekme listelerinin kenar boşluğu. İçerik başlıkla aynı hizada, solda durur.
/// Boşluk listenin içindedir; fare tekerleği sayfanın her yerinde çalışır.
EdgeInsets tabListPadding(BuildContext context) {
  if (!isWideLayout(context)) return const EdgeInsets.only(bottom: 28);
  final double free =
      MediaQuery.sizeOf(context).width - kSideNavWidth - _maxContentWidth;
  return EdgeInsets.only(right: math.max(0, free), bottom: 40);
}

/// Sayfanın ana düğmesi; geniş ekranda boydan boya uzamaz.
class PageAction extends StatelessWidget {
  const PageAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final Widget button = FilledButton.icon(
      onPressed: onPressed,
      icon: icon == null ? null : Icon(icon, size: 20),
      label: Text(label),
    );
    if (!isWideLayout(context)) return button;
    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(width: 212, child: button),
    );
  }
}

/// Giriş ve kayıt gibi kısa formların penceresi.
const Size kSmallDialog = Size(480, 480);

/// Telefonda yeni sayfa, geniş ekranda ortada pencere açar.
Future<T?> openPage<T>(
  BuildContext context,
  Widget page, {
  Size dialogSize = const Size(600, 860),
}) {
  if (!isWideLayout(context)) {
    return Navigator.of(context)
        .push<T>(MaterialPageRoute<T>(builder: (_) => page));
  }
  return showDialog<T>(
    context: context,
    // Dışarı tıklayınca yarım form kaybolmasın
    barrierDismissible: false,
    builder: (_) => Dialog(
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints.loose(dialogSize),
        child: page,
      ),
    ),
  );
}
