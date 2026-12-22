import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../providers/auth_provider.dart';
import 'kontak_widgets.dart';

class LanguageTabs extends ConsumerWidget {
  const LanguageTabs({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      KontakTrackTabs<AppLanguage>(
        selected: ref.watch(languageProvider),
        onChanged: (AppLanguage l) =>
            ref.read(languageProvider.notifier).setLanguage(l),
        options: <KontakTabOption<AppLanguage>>[
          for (final AppLanguage l in AppLanguage.values)
            KontakTabOption<AppLanguage>(value: l, label: l.nativeName),
        ],
      );
}
