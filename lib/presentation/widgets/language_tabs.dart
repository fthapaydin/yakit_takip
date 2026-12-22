import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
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

/// Petrol zemindeki "TR EN" anahtarı (karşılama ve tanıtım).
class LanguageSwitch extends ConsumerWidget {
  const LanguageSwitch({super.key});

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
