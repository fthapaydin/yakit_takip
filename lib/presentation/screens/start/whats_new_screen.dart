import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/app_release.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/wide_layout.dart';

/// Sürüm notları. Güncelleme sonrası [onDone] ile bir kez, Garaj'dan ise geri
/// tuşuyla açılır.
class WhatsNewScreen extends StatelessWidget {
  const WhatsNewScreen({super.key, required this.releases, this.onDone});

  final List<AppRelease> releases;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final Widget page = AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: t.hero,
          foregroundColor: AppColors.onPetrol,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          automaticallyImplyLeading: onDone == null,
          titleSpacing: onDone == null ? 0 : kPageInset,
          title: Text(
            tr('Yenilikler'),
            style: const TextStyle(color: AppColors.onPetrol),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 28),
          children: <Widget>[
            for (final AppRelease r in releases)
              Section(
                title: tr('Sürüm {0}', <Object?>[r.version]),
                trailing: Text(
                  TrFormatters.shortDate(r.date),
                  style: TextStyle(fontSize: 13.5, color: t.subInk),
                ),
                children: <Widget>[
                  for (final (String title, String text) in r.changes)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: kPageInset,
                        vertical: 14,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: t.ink,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            text,
                            style: TextStyle(
                              fontSize: 14.5,
                              height: 1.4,
                              color: t.subInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        ),
        bottomNavigationBar: onDone == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: FilledButton(
                    onPressed: onDone,
                    child: Text(tr('Devam')),
                  ),
                ),
              ),
      ),
    );
    // Garaj'dan açılınca zaten pencerededir
    if (onDone == null || !isWideLayout(context)) return page;
    return ColoredBox(
      color: t.hero,
      child: Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(width: 600, height: 560, child: page),
        ),
      ),
    );
  }
}
