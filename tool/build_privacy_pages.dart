import 'dart:io';

import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/domain/services/privacy_policy.dart';

/// `webapp/public/gizlilik.html` ve `webapp/public/privacy.html` dosyalarını politika metninden
/// yeniden üretir: `dart run tool/build_privacy_pages.dart`
void main() {
  File('webapp/public/gizlilik.html')
      .writeAsStringSync(privacyPageHtml(AppLanguage.turkish));
  File('webapp/public/privacy.html')
      .writeAsStringSync(privacyPageHtml(AppLanguage.english));
}
