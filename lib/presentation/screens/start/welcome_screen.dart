import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/language_tabs.dart';
import '../auth/sign_in_screen.dart';
import '../auth/sign_up_screen.dart';
import '../../widgets/wide_layout.dart';

/// Oturum açılmamışken görülen ilk sayfa. Web'de ayrı tanıtım ekranı yoktur;
/// özellikler [showTopics] ile aynı sayfanın altında anlatılır.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  static const double _pageWidth = 1040;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool wide = isWideLayout(context);
    void open(Widget page) {
      ref.read(authControllerProvider.notifier).clearError();
      openPage<void>(context, page, dialogSize: kSmallDialog);
    }

    final List<Widget> pitch = <Widget>[
      Semantics(
        header: true,
        child: Text(
          tr('Fişi çekin,\nyakıtı yazsın.'),
          style: TextStyle(
            fontSize: wide ? 56 : 34,
            height: wide ? 1.06 : 1.12,
            fontWeight: FontWeight.w700,
            letterSpacing: wide ? -2.2 : -1.2,
            color: AppColors.onPetrol,
          ),
        ),
      ),
      SizedBox(height: wide ? 16 : 10),
      Text(
        tr('Tüketim, gider ve bakım tek defterde.'),
        style: TextStyle(
          fontSize: wide ? 18 : 15.5,
          height: 1.4,
          color: AppColors.onPetrolSub,
        ),
      ),
      SizedBox(height: wide ? 32 : 26),
    ];
    final bool busy = ref.watch(
      authControllerProvider.select((AuthState s) => s.isSubmitting),
    );
    // Kayıtlar sunucudaysa hesap gerekir
    final bool local = ref.watch(
      appConfigProvider.select(
        (AppConfig c) => c.mode == DataBackendMode.localSecure,
      ),
    );
    Widget link(String label, Widget page) => TextButton(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.onPetrol,
        minimumSize: const Size.fromHeight(48),
      ),
      onPressed: busy ? null : () => open(page),
      child: Text(label, textAlign: TextAlign.center),
    );
    final Widget start = local
        ? FilledButton(
            onPressed: busy
                ? null
                : () async {
                    final ScaffoldMessengerState messenger =
                        ScaffoldMessenger.of(context);
                    final AuthController auth = ref.read(
                      authControllerProvider.notifier,
                    );
                    if (await auth.startAsGuest()) return;
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          tr('İşlem tamamlanamadı, tekrar deneyin.'),
                        ),
                      ),
                    );
                  },
            child: Text(tr('Hesapsız başla')),
          )
        : FilledButton(
            onPressed: () => open(const SignUpScreen()),
            child: Text(tr('Hesap oluştur')),
          );
    final Widget links = Row(
      children: <Widget>[
        if (local)
          Expanded(child: link(tr('Hesap oluştur'), const SignUpScreen())),
        Expanded(child: link(tr('Giriş yap'), const SignInScreen())),
      ],
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.petrol,
        body: SafeArea(
          child: CustomScrollView(
            slivers: <Widget>[
              if (wide)
                SliverToBoxAdapter(
                  child: _centered(
                    Column(
                      children: <Widget>[
                        const _TopRow(),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 72),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    ...pitch,
                                    Row(
                                      children: <Widget>[
                                        SizedBox(width: 200, child: start),
                                        const SizedBox(width: 12),
                                        Expanded(child: links),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 48),
                              const SizedBox(
                                width: 400,
                                height: 375,
                                child: _ReceiptToOdometer(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        const _TopRow(),
                        // Kısa ekranda çizim küçülür, düğmeler görünür kalır
                        if (MediaQuery.sizeOf(context).height < 720)
                          const Expanded(
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: 14),
                              child: SizedBox(
                                height: 210,
                                child: FittedBox(
                                  child: SizedBox(
                                    width: 340,
                                    height: 340,
                                    child: Center(child: _ReceiptToOdometer()),
                                  ),
                                ),
                              ),
                            ),
                          )
                        else
                          const Expanded(
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: 24),
                              child: Center(child: _ReceiptToOdometer()),
                            ),
                          ),
                        ...pitch,
                        start,
                        const SizedBox(height: 6),
                        links,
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

  static Widget _centered(Widget child) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _pageWidth),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: child,
      ),
    ),
  );
}

class _TopRow extends StatelessWidget {
  const _TopRow();

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: isWideLayout(context) ? 20 : 0),
    child: const Row(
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
        LanguageSwitch(),
      ],
    ),
  );
}

/// Bir özellik: metni ve örnek ekranı. Geniş ekranda yan yana, sırayla yer
/// değiştirir; dar ekranda alt alta.
class _ReceiptToOdometer extends StatelessWidget {
  const _ReceiptToOdometer();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: tr('Örnek bir yakıt fişi ve okunan kilometre'),
      excludeSemantics: true,
      child: FittedBox(
        // Geniş ekranda kendisine ayrılan yere büyür
        fit: isWideLayout(context) ? BoxFit.contain : BoxFit.scaleDown,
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
