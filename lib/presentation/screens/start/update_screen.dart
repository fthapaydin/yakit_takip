import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/app_release.dart';
import '../../../domain/services/release_notes.dart';
import '../../providers/release_provider.dart';
import '../../widgets/kontak_widgets.dart';

void openUpdateScreen(BuildContext context, AppUpdate update) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => UpdateScreen(update: update)));

/// Mağazadaki yeni sürüm. Zorunluysa geçilemez, değilse "Sonra" denebilir.
class UpdateScreen extends ConsumerWidget {
  const UpdateScreen({super.key, required this.update});

  final AppUpdate update;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget version(String label, AppVersion v, {bool isNew = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 15,
                color: AppColors.onPetrolSub,
              ),
            ),
          ),
          Text(
            '$v',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: isNew ? AppColors.signal : AppColors.onPetrol,
              fontFeatures: AppTheme.tabularNums,
            ),
          ),
        ],
      ),
    );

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
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      // Zorunlu güncellemede anahtar "kapalı"da durur
                      Align(
                        alignment: Alignment.centerLeft,
                        child: KontakBrandMark(
                          size: 72,
                          turn: update.required ? 0 : 1,
                        ),
                      ),
                      const SizedBox(height: 28),
                      Semantics(
                        header: true,
                        child: Text(
                          update.required
                              ? tr('Güncelleme gerekli')
                              : tr('Yeni sürüm hazır'),
                          style: const TextStyle(
                            fontSize: 32,
                            height: 1.12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.1,
                            color: AppColors.onPetrol,
                          ),
                        ),
                      ),
                      if (update.required) ...<Widget>[
                        const SizedBox(height: 10),
                        Text(
                          tr(
                            'Bu sürüm artık desteklenmiyor. Kayıtlarınız silinmez.',
                          ),
                          style: const TextStyle(
                            fontSize: 15.5,
                            height: 1.4,
                            color: AppColors.onPetrolSub,
                          ),
                        ),
                      ],
                      const SizedBox(height: 22),
                      version(tr('Telefonunuzdaki'), kAppVersion),
                      const Divider(color: AppColors.onPetrolSub, height: 1),
                      version(tr('Yeni sürüm'), update.latest, isNew: true),
                      const Spacer(),
                      const SizedBox(height: 24),
                      if (storeUrl == null)
                        Text(
                          tr('App Store üzerinden güncelleyin.'),
                          style: const TextStyle(
                            fontSize: 15.5,
                            color: AppColors.onPetrol,
                          ),
                        )
                      else
                        FilledButton(
                          onPressed: () async {
                            final ScaffoldMessengerState m =
                                ScaffoldMessenger.of(context);
                            if (!await openStore()) {
                              m.showSnackBar(
                                SnackBar(
                                  content: Text(tr('Mağaza açılamadı.')),
                                ),
                              );
                            }
                          },
                          child: Text(tr('Güncelle')),
                        ),
                      if (!update.required) ...<Widget>[
                        const SizedBox(height: 6),
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.onPetrol,
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: () {
                            ref
                                .read(releaseMemoryProvider.notifier)
                                .postpone(update.latest);
                            Navigator.of(context).pop();
                          },
                          child: Text(tr('Sonra')),
                        ),
                      ],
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
