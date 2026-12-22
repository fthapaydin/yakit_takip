import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/kontak_widgets.dart';
import '../auth/sign_in_screen.dart';
import '../auth/sign_up_screen.dart';

/// Oturum açılmamışken görülen ilk sayfa.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void open(Widget page) {
      ref.read(authControllerProvider.notifier).clearError();
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.petrol,
        body: SafeArea(
          child: CustomScrollView(
            slivers: <Widget>[
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const Row(
                        children: <Widget>[
                          KontakBrandMark(size: 36),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Kontak',
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.6,
                                color: AppColors.onPetrol,
                              ),
                            ),
                          ),
                          _LanguageSwitch(),
                        ],
                      ),
                      const Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: _ReceiptToOdometer()),
                        ),
                      ),
                      Semantics(
                        header: true,
                        child: Text(
                          tr('Fişi çekin,\nyakıtı yazsın.'),
                          style: const TextStyle(
                            fontSize: 34,
                            height: 1.12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.2,
                            color: AppColors.onPetrol,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        tr('Tüketim, gider ve bakım tek defterde.'),
                        style: const TextStyle(
                          fontSize: 15.5,
                          height: 1.4,
                          color: AppColors.onPetrolSub,
                        ),
                      ),
                      const SizedBox(height: 26),
                      FilledButton(
                        onPressed: () => open(const SignUpScreen()),
                        child: Text(tr('Hesap oluştur')),
                      ),
                      const SizedBox(height: 6),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.onPetrol,
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: () => open(const SignInScreen()),
                        child: Text(tr('Giriş yap')),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LanguageSwitch extends ConsumerWidget {
  const _LanguageSwitch();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLanguage current = ref.watch(languageProvider);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final AppLanguage l in AppLanguage.values)
          Semantics(
            button: true,
            selected: l == current,
            label: l.nativeName,
            excludeSemantics: true,
            child: InkWell(
              onTap: () => ref.read(languageProvider.notifier).setLanguage(l),
              child: Container(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                alignment: Alignment.center,
                child: Container(
                  padding: const EdgeInsets.only(bottom: 3),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 2,
                        color: l == current
                            ? AppColors.signal
                            : Colors.transparent,
                      ),
                    ),
                  ),
                  child: Text(
                    l.code.toUpperCase(),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: l == current
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: l == current
                          ? AppColors.onPetrol
                          : AppColors.onPetrolSub,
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

/// Uygulamanın yaptığı iş tek resimde: fişteki işaretli değerler ve sayaç.
class _ReceiptToOdometer extends StatelessWidget {
  const _ReceiptToOdometer();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: tr('Örnek bir yakıt fişi ve okunan kilometre'),
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        // Resmin içindeki yazı telefonun yazı boyutuyla büyümez
        child: MediaQuery.withNoTextScaling(
          child: SizedBox(
            width: 320,
            height: 300,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Positioned(
                  left: 34,
                  top: 0,
                  child: Transform.rotate(
                    angle: -0.055,
                    child: const _SampleReceipt(),
                  ),
                ),
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Center(child: OdometerDrums(km: 48516)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SampleReceipt extends StatelessWidget {
  const _SampleReceipt();

  @override
  Widget build(BuildContext context) {
    Widget row(String label, String value, {bool read = false}) => Container(
      margin: const EdgeInsets.only(top: 7),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      color: read ? AppColors.signal : null,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
              style: TextStyle(fontWeight: read ? FontWeight.w600 : null),
            ),
          ),
          Text(
            value,
            style: TextStyle(fontWeight: read ? FontWeight.w700 : null),
          ),
        ],
      ),
    );

    return PhysicalShape(
      clipper: const _TornEdgeClipper(),
      color: Colors.white,
      elevation: 6,
      child: Container(
        width: 246,
        padding: const EdgeInsets.fromLTRB(14, 20, 14, 62),
        child: DefaultTextStyle(
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            height: 1.3,
            color: AppColors.petrolDeep,
            fontFeatures: AppTheme.tabularNums,
          ),
          child: Column(
            children: <Widget>[
              Text(
                tr('ÖRNEK FİŞ'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 6),
              row(tr('MOTORİN'), TrFormatters.liters(42.5), read: true),
              row(tr('BİRİM FİYAT'), TrFormatters.unitPrice(46.9), read: true),
              row(tr('KDV %20'), TrFormatters.currency(332.21)),
              row(tr('TOPLAM'), TrFormatters.currency(1993.25), read: true),
            ],
          ),
        ),
      ),
    );
  }
}

/// Alt kenarı yazarkasadan kopmuş kâğıt.
class _TornEdgeClipper extends CustomClipper<Path> {
  const _TornEdgeClipper();

  @override
  Path getClip(Size size) {
    const double tooth = 6;
    final Path p = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height - tooth);
    final int count = (size.width / (tooth * 2)).round();
    final double step = size.width / count;
    for (int i = 0; i < count; i++) {
      final double right = size.width - i * step;
      p
        ..lineTo(right - step / 2, size.height)
        ..lineTo(right - step, size.height - tooth);
    }
    return p..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
