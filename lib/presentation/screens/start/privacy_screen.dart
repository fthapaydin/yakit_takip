import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/services/privacy_policy.dart';
import '../../widgets/kontak_widgets.dart';

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    Widget section(String title, List<Widget> children) => Section(
      title: title,
      divided: false,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(kPageInset, 14, kPageInset, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final Widget w in children)
                Padding(padding: const EdgeInsets.only(bottom: 10), child: w),
            ],
          ),
        ),
      ],
    );
    final TextStyle body = TextStyle(fontSize: 15, height: 1.5, color: t.ink);
    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: Text(tr('Gizlilik politikası'))),
      body: SelectionArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 28),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(kPageInset, 4, kPageInset, 0),
              child: Text(
                TrFormatters.shortDate(kPrivacyPolicyDate),
                style: TextStyle(fontSize: 14, color: t.subInk),
              ),
            ),
            for (final PolicySection s in privacyPolicy(L10n.current))
              section(s.title, <Widget>[
                for (final String p in s.paragraphs) Text(p, style: body),
              ]),
            section(tr('İletişim'), <Widget>[
              Text(
                tr('Veri sorumlusu Kontak uygulamasının geliştiricisidir.'),
                style: body,
              ),
              Text(
                kPrivacyContactEmail,
                style: body.copyWith(fontWeight: FontWeight.w600),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
