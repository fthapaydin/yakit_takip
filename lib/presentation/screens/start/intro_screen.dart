import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/expense_and_reminder.dart';
import '../../../domain/services/analytics_and_export_service.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/language_tabs.dart';
import '../analytics/report_charts.dart';

typedef IntroTopic = ({String title, String text, Widget picture});

/// Uygulamanın öne çıkan işleri. Telefonda tanıtım sayfaları, web'de
/// karşılama sayfasının bölümleridir.
List<IntroTopic> get introTopics => <IntroTopic>[
  (
    title: tr('Fişi okur,\nformu doldurur.'),
    text: tr(
      'Litre, fiyat ve tutar fotoğraftan gelir. Yanlışsa düzeltirsiniz.',
    ),
    picture: const _FilledForm(),
  ),
  (
    title: tr('Ne yaktığını\nhesaplar.'),
    text: tr('100 km’de kaç litre, kilometrede kaç lira.'),
    picture: const _Consumption(),
  ),
  (
    title: tr('Muayene gününü\nkaçırmazsınız.'),
    text: tr('Bir hafta kala ve son gün telefonunuz haber verir.'),
    picture: const _Reminders(),
  ),
  (
    title: tr('Bir araç da olur,\nbütün filo da.'),
    text: tr(
      'Her aracın gideri ayrı durur, PDF raporu tek dokunuşla hazır olur.',
    ),
    picture: const _Fleet(),
  ),
];

/// İlk açılıştaki tanıtım. Üstteki anahtar sayfalar ilerledikçe "kapalı"dan
/// "kontak"a döner.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  final int _count = introTopics.length;

  final PageController _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(
        page,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool last = _index == _count - 1;
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) _goTo(_index - 1);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: AppColors.petrol,
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 8, 0),
                  child: Row(
                    children: <Widget>[
                      AnimatedBuilder(
                        animation: _pages,
                        builder: (BuildContext context, _) => KontakBrandMark(
                          size: 44,
                          turn:
                              (_pages.hasClients &&
                                      _pages.position.haveDimensions
                                  ? _pages.page!
                                  : _index.toDouble()) /
                              (_count - 1),
                        ),
                      ),
                      const Spacer(),
                      const LanguageSwitch(),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.onPetrol,
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: widget.onDone,
                        child: Text(tr('Geç')),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: _count,
                    onPageChanged: (int i) => setState(() => _index = i),
                    itemBuilder: (BuildContext context, int i) =>
                        _IntroPage(topic: introTopics[i]),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Semantics(
                        label: tr('Sayfa {0} / {1}', <Object?>[
                          _index + 1,
                          _count,
                        ]),
                        child: Row(
                          children: <Widget>[
                            for (int i = 0; i < _count; i++)
                              Container(
                                width: 28,
                                height: 3,
                                margin: const EdgeInsets.only(right: 6),
                                color: i <= _index
                                    ? AppColors.signal
                                    : AppColors.petrolDeep,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: last
                            ? widget.onDone
                            : () => _goTo(_index + 1),
                        child: Text(last ? tr('Başla') : tr('Devam')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IntroPage extends StatelessWidget {
  const _IntroPage({required this.topic});

  final IntroTopic topic;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: <Widget>[
      SliverFillRemaining(
        hasScrollBody: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: SampleSheet(child: topic.picture)),
                ),
              ),
              Semantics(
                header: true,
                child: Text(
                  topic.title,
                  style: const TextStyle(
                    fontSize: 32,
                    height: 1.12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -1.1,
                    color: AppColors.onPetrol,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                topic.text,
                style: const TextStyle(
                  fontSize: 15.5,
                  height: 1.4,
                  color: AppColors.onPetrolSub,
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    ],
  );
}

/// Uygulamanın kendi parçalarıyla çizilen örnek ekran. Koyu temada da açık
/// kalır: petrol zeminde kâğıt gibi durur.
class SampleSheet extends StatelessWidget {
  const SampleSheet({super.key, required this.child});

  static const double _width = 330;
  static const double _height = 300;

  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: tr('Örnek ekran'),
    excludeSemantics: true,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: MediaQuery.withNoTextScaling(
        child: Theme(
          data: AppTheme.light(),
          child: SizedBox(
            width: _width,
            height: _height,
            child: Material(
              color: KontakTokens.light.card,
              elevation: 6,
              borderRadius: BorderRadius.circular(AppTheme.radius),
              clipBehavior: Clip.antiAlias,
              // Resimdir; dokunuşlar sayfa kaydırmaya kalır
              child: IgnorePointer(child: child),
            ),
          ),
        ),
      ),
    ),
  );
}

class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: KontakTokens.light.ink,
            ),
          ),
        ),
        Text(
          tr('ÖRNEK'),
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
            color: KontakTokens.light.hintInk,
          ),
        ),
      ],
    ),
  );
}

/// Fişten gelen değerler sırayla sarıyla işaretlenir.
class _FilledForm extends StatefulWidget {
  const _FilledForm();

  @override
  State<_FilledForm> createState() => _FilledFormState();
}

class _FilledFormState extends State<_FilledForm>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctrl.value = 1;
    } else if (_ctrl.isDismissed) {
      _ctrl.forward();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<(String, String)> rows = <(String, String)>[
      (tr('Litre'), TrFormatters.liters(42.5)),
      (tr('Birim fiyat'), TrFormatters.unitPrice(46.9)),
      (tr('Toplam'), TrFormatters.currency(1993.25)),
      (tr('Kilometre'), TrFormatters.km(48516)),
    ];
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (BuildContext context, _) => Column(
        children: <Widget>[
          _SheetTitle(tr('Yakıt ekle')),
          for (int i = 0; i < rows.length; i++)
            _row(rows[i], ((_ctrl.value * 5.2 - i) / 1.4).clamp(0.0, 1.0)),
        ],
      ),
    );
  }

  Widget _row((String, String) row, double shown) => Container(
    height: 56,
    padding: const EdgeInsets.symmetric(horizontal: 20),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: KontakTokens.light.border)),
    ),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Text(
            row.$1,
            style: TextStyle(fontSize: 15, color: KontakTokens.light.subInk),
          ),
        ),
        Stack(
          children: <Widget>[
            Positioned.fill(
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: shown,
                child: const ColoredBox(color: AppColors.signal),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: Opacity(
                opacity: shown,
                child: Text(
                  row.$2,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: KontakTokens.light.ink,
                    fontFeatures: AppTheme.tabularNums,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _Consumption extends StatelessWidget {
  const _Consumption();

  static const List<double> _values = <double>[7.4, 7.1, 7.6, 6.9, 6.6, 6.4];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      _SheetTitle(tr('Tüketim')),
      Expanded(
        child: ConsumptionChart(
          unit: 'L',
          average:
              _values.reduce((double a, double b) => a + b) / _values.length,
          points: <ConsumptionTrendPoint>[
            for (int i = 0; i < _values.length; i++)
              ConsumptionTrendPoint(
                dateLabel: TrFormatters.shortMonth(DateTime(2026, i + 1)),
                odometerKm: 45000 + i * 700,
                consumptionPer100Km: _values[i],
                unitPrice: 46.9,
              ),
          ],
        ),
      ),
    ],
  );
}

class _Reminders extends StatelessWidget {
  const _Reminders();

  static const List<(ReminderType, int)> _items = <(ReminderType, int)>[
    (ReminderType.tuvturkInspection, 7),
    (ReminderType.trafficInsurance, 26),
    (ReminderType.periodicService, 58),
    (ReminderType.tireChange, 91),
  ];

  @override
  Widget build(BuildContext context) => Column(
    children: <Widget>[
      _SheetTitle(tr('Hatırlatıcılar')),
      for (final (ReminderType type, int days) in _items)
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: days <= 7 ? KontakTokens.light.warningBg : null,
            border: Border(top: BorderSide(color: KontakTokens.light.border)),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  type.label,
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.2,
                    color: KontakTokens.light.ink,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                tr('{0} gün kaldı', <Object?>[days]),
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: days <= 7
                      ? KontakTokens.light.warning
                      : KontakTokens.light.ink,
                  fontFeatures: AppTheme.tabularNums,
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

class _Fleet extends StatelessWidget {
  const _Fleet();

  @override
  Widget build(BuildContext context) {
    const List<(String, double)> items = <(String, double)>[
      ('34 ABC 123', 8420),
      ('06 ABC 123', 14960),
      ('35 ABC 123', 21310),
    ];
    Widget line(Widget left, double value, {bool total = false}) => Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: total ? KontakTokens.light.muted : null,
        border: Border(top: BorderSide(color: KontakTokens.light.border)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(child: left),
          Text(
            TrFormatters.currency(value),
            style: TextStyle(
              fontSize: 15,
              fontWeight: total ? FontWeight.w700 : FontWeight.w600,
              color: KontakTokens.light.ink,
              fontFeatures: AppTheme.tabularNums,
            ),
          ),
        ],
      ),
    );
    return Column(
      children: <Widget>[
        _SheetTitle(tr('Araçlar')),
        for (final (String plate, double cost) in items)
          line(
            Align(alignment: Alignment.centerLeft, child: PlateBadge(plate)),
            cost,
          ),
        line(
          Text(
            tr('Toplam'),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: KontakTokens.light.ink,
            ),
          ),
          items.fold(0, (double a, (String, double) b) => a + b.$2),
          total: true,
        ),
      ],
    );
  }
}
