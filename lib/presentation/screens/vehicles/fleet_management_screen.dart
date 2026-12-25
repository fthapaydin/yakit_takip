import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/config/app_config.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/app_release.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/fleet_overview.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/services/release_notes.dart';
import '../../providers/auth_provider.dart';
import '../../providers/auto_backup_provider.dart';
import '../../providers/backup_provider.dart';
import '../../providers/fleet_provider.dart';
import '../../providers/release_provider.dart';
import '../../widgets/cards.dart';
import '../../widgets/guarded_actions.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/wide_layout.dart';
import '../../widgets/language_tabs.dart';
import '../auth/sign_up_screen.dart';
import '../start/intro_screen.dart';
import '../start/privacy_screen.dart';
import '../start/update_screen.dart';
import '../start/whats_new_screen.dart';
import 'driver_and_password_sheets.dart';
import 'glovebox_and_passport_screen.dart';
import 'vehicle_form_sheet.dart';

class FleetManagementView extends ConsumerWidget {
  const FleetManagementView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final FleetState fleet = ref.watch(fleetControllerProvider);
    final AppUser? user = ref.watch(
      authControllerProvider.select((AuthState s) => s.user),
    );
    final AppConfig cfg = ref.watch(appConfigProvider);
    final ThemeMode themeMode = ref.watch(themeModeProvider);
    final AppUpdate? update = ref.watch(appUpdateProvider).value;
    final AutoBackupState? autoBackup = ref.watch(autoBackupProvider).value;
    final KontakTokens t = KontakTokens.of(context);
    final Vehicle? selected = fleet.selectedVehicle;
    final int? tireKm = fleet.gloveboxProfile?.drivenKmOnCurrentTires(
      fleet.currentVehicleKm,
    );

    void open(Widget screen) => openPage<void>(context, screen);

    return ListView(
      padding: tabListPadding(context),
      children: <Widget>[
        if (fleet.vehicles.isEmpty)
          Section(
            title: tr('Araçlar'),
            children: <Widget>[
              LedgerRow(
                icon: Icons.add,
                label: tr('Araç ekle'),
                onTap: () => showAddVehicleSheet(context),
              ),
            ],
          )
        else ...<Widget>[
          SectionHeader(
            tr('Araçlar'),
            action: (tr('Araç ekle'), () => showAddVehicleSheet(context)),
          ),
          for (final (int i, Vehicle v) in fleet.vehicles.indexed)
            Padding(
              padding: EdgeInsets.fromLTRB(
                kPageInset,
                i == 0 ? 0 : 10,
                kPageInset,
                0,
              ),
              child: _VehicleCard(
                vehicle: v,
                metric: fleet.fleetOverview.metricForVehicle(v.id),
                selected: fleet.vehicles.length > 1 && v.id == selected?.id,
              ),
            ),
        ],
        if (selected != null)
          Section(
            title: fleet.vehicles.length > 1
                ? TrFormatters.plate(selected.plate)
                : tr('Araç bilgileri'),
            children: <Widget>[
              LedgerRow(
                icon: Icons.menu_book_outlined,
                label: tr('Torpido'),
                note: tireKm == null
                    ? tr('Lastik, yağ, poliçe, yol yardım')
                    : '${fleet.gloveboxProfile!.activeTireSeason.label}, '
                          '${TrFormatters.km(tireKm)}',
                onTap: () => open(DigitalGloveboxScreen(vehicle: selected)),
              ),
              LedgerRow(
                icon: Icons.assignment_turned_in_outlined,
                label: tr('Km karnesi'),
                note: tr('Satışta gösterilecek kayıt özeti'),
                onTap: () =>
                    open(VerifiedResalePassportScreen(vehicle: selected)),
              ),
            ],
          ),
        Section(
          title: tr('Sürücüler'),
          action: fleet.drivers.isEmpty
              ? null
              : (tr('Sürücü ekle'), () => showDriverFormSheet(context)),
          children: <Widget>[
            if (fleet.drivers.isEmpty)
              LedgerRow(
                icon: Icons.person_add_alt,
                label: tr('Sürücü ekle'),
                onTap: () => showDriverFormSheet(context),
              )
            else
              for (final Driver d in fleet.drivers) _DriverRow(driver: d),
          ],
        ),
        Section(
          title: tr('Görünüm ve dil'),
          divided: false,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                kPageInset,
                kPageInset,
                kPageInset,
                10,
              ),
              child: KontakTrackTabs<ThemeMode>(
                selected: themeMode,
                onChanged: (ThemeMode m) =>
                    ref.read(themeModeProvider.notifier).setThemeMode(m),
                options: <KontakTabOption<ThemeMode>>[
                  KontakTabOption<ThemeMode>(
                    value: ThemeMode.light,
                    label: tr('Açık'),
                  ),
                  KontakTabOption<ThemeMode>(
                    value: ThemeMode.dark,
                    label: tr('Koyu'),
                  ),
                  KontakTabOption<ThemeMode>(
                    value: ThemeMode.system,
                    label: tr('Sistem'),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(
                kPageInset,
                0,
                kPageInset,
                kPageInset,
              ),
              child: LanguageTabs(),
            ),
          ],
        ),
        if (user != null)
          Section(
            title: tr('Hesap'),
            children: <Widget>[
              if (user.isGuest)
                LedgerRow(
                  icon: Icons.person_add_alt,
                  label: tr('Hesap oluştur'),
                  note: tr('Şu an hesapsızsınız, kayıtlarınız korunur'),
                  onTap: () => openPage<void>(
                    context,
                    const SignUpScreen(),
                    dialogSize: kSmallDialog,
                  ),
                )
              else
                LedgerRow(
                  icon: Icons.person_outline,
                  label: user.fullName,
                  note: user.email,
                ),
              LedgerRow(
                icon: Icons.storage_outlined,
                label: tr('Kayıtlar'),
                note: cfg.mode == DataBackendMode.localSecure
                    ? switch (ref.watch(lastBackupProvider)) {
                        AsyncData<DateTime?>(value: null) =>
                          (autoBackup?.enabled ?? false)
                              ? null
                              : tr('Yedek alınmadı'),
                        AsyncData<DateTime?>(:final DateTime value) => tr(
                          'Son yedek: {0}',
                          <Object?>[
                            TrFormatters.dateTime(value, includeTime: false),
                          ],
                        ),
                        _ => null,
                      }
                    : null,
                value: cfg.mode == DataBackendMode.localSecure
                    ? tr('Bu cihazda')
                    : (Uri.tryParse(cfg.apiBaseUrl)?.host ?? cfg.apiBaseUrl),
              ),
              if (autoBackup != null && autoBackup.available)
                SwitchRow(
                  icon: Icons.cloud_upload_outlined,
                  label: tr('Otomatik yedek'),
                  note: tr(
                    'Telefonunuzun Google yedeğine eklenir, fotoğraflar hariç',
                  ),
                  value: autoBackup.enabled,
                  onChanged: (bool on) => runGuarded(
                    context,
                    () => ref.read(autoBackupProvider.notifier).setEnabled(on),
                  ),
                ),
              if (!user.isGuest)
                LedgerRow(
                  icon: Icons.key_outlined,
                  label: tr('Şifre değiştir'),
                  onTap: () async {
                    final ScaffoldMessengerState m = ScaffoldMessenger.of(
                      context,
                    );
                    if (await showChangePasswordSheet(
                      context,
                      email: user.email,
                    )) {
                      m.showSnackBar(
                        SnackBar(content: Text(tr('Şifre değiştirildi.'))),
                      );
                    }
                  },
                ),
              InkWell(
                onTap: () async {
                  final bool ok = await confirmDestructive(
                    context,
                    title: tr('Çıkış yapılsın mı?'),
                    message: tr('Kayıtlarınız silinmez.'),
                    confirmLabel: tr('Çıkış yap'),
                  );
                  if (!ok || !context.mounted) return;
                  await runGuarded(context, () async {
                    await ref.read(autoBackupProvider.notifier).run();
                    await ref.read(authControllerProvider.notifier).signOut();
                  });
                },
                child: LedgerRow(icon: Icons.logout, label: tr('Çıkış yap')),
              ),
              InkWell(
                onTap: () => showDeleteAccountSheet(context),
                child: LedgerRow(
                  icon: Icons.delete_outline,
                  iconLevel: NoticeLevel.danger,
                  label: user.isGuest
                      ? tr('Kayıtlarımı sil')
                      : tr('Hesabı sil'),
                  labelColor: t.danger,
                ),
              ),
            ],
          ),
        Section(
          title: tr('Uygulama'),
          children: <Widget>[
            if (update != null)
              LedgerRow(
                icon: Icons.system_update_outlined,
                label: tr('Güncelle'),
                value: tr('{0} hazır', <Object?>[update.latest]),
                onTap: () => openUpdateScreen(context, update),
              ),
            LedgerRow(
              icon: Icons.auto_awesome_outlined,
              label: tr('Yenilikler'),
              value: '$kAppVersion',
              onTap: () => open(WhatsNewScreen(releases: appReleases)),
            ),
            if (storeUrl != null) ...<Widget>[
              LedgerRow(
                icon: Icons.star_outline,
                label: tr('Uygulamayı puanla'),
                onTap: () async {
                  final ScaffoldMessengerState m = ScaffoldMessenger.of(
                    context,
                  );
                  if (await openStore()) return;
                  m.showSnackBar(
                    SnackBar(content: Text(tr('Mağaza açılamadı.'))),
                  );
                },
              ),
              LedgerRow(
                icon: Icons.ios_share,
                label: tr('Arkadaşına gönder'),
                onTap: () => runGuarded(context, () async {
                  final RenderBox? box =
                      context.findRenderObject() as RenderBox?;
                  await SharePlus.instance.share(
                    ShareParams(
                      text: tr(
                        'Aracımın yakıt ve masraflarını Kontak ile takip '
                        'ediyorum: {0}',
                        <Object?>[storeUrl],
                      ),
                      sharePositionOrigin: box == null
                          ? null
                          : box.localToGlobal(Offset.zero) & box.size,
                    ),
                  );
                }),
              ),
            ],
            LedgerRow(
              icon: Icons.shield_outlined,
              label: tr('Gizlilik politikası'),
              onTap: () => open(const PrivacyScreen()),
            ),
            LedgerRow(
              icon: Icons.play_circle_outline,
              label: tr('Tanıtım'),
              onTap: () => open(
                Builder(
                  builder: (BuildContext c) =>
                      IntroScreen(onDone: () => Navigator.of(c).pop()),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _VehicleCard extends ConsumerWidget {
  const _VehicleCard({
    required this.vehicle,
    required this.metric,
    required this.selected,
  });

  final Vehicle vehicle;
  final VehicleFleetMetric? metric;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final KontakTokens t = KontakTokens.of(context);
    final Vehicle v = vehicle;
    final double? cons = metric?.averageConsumptionPer100Km;

    final TextStyle fact = TextStyle(
      fontSize: 13.5,
      color: t.subInk,
      fontFeatures: AppTheme.tabularNums,
    );

    return Semantics(
      selected: selected,
      child: Material(
        color: t.card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kCardRadius),
          side: selected
              ? BorderSide(color: t.accent, width: 2)
              : BorderSide(color: t.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            InkWell(
              onTap: () => ref
                  .read(fleetControllerProvider.notifier)
                  .selectVehicle(v.id),
              child: Padding(
                padding: const EdgeInsets.all(kPageInset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        PlateBadge(v.plate),
                        const Spacer(),
                        if (selected) ...<Widget>[
                          Icon(Icons.check, size: 18, color: t.accent),
                          const SizedBox(width: 4),
                          Text(
                            tr('Seçili'),
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: t.accent,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Icon(
                          vehicleIcon(v.kind),
                          size: 20,
                          color: t.subInk,
                          semanticLabel: v.kind.label,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            v.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              color: t.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 14,
                      runSpacing: 2,
                      children: <Widget>[
                        Text(
                          TrFormatters.km(
                            metric?.latestOdometerKm ?? v.initialKm,
                          ),
                          style: fact,
                        ),
                        Text(
                          cons == null
                              ? v.fuelType.label
                              : TrFormatters.per100(
                                  cons,
                                  unit: v.fuelType.unitSymbol,
                                ),
                          style: fact,
                        ),
                        Text(
                          TrFormatters.currency(metric?.grandTotalCost ?? 0),
                          style: fact,
                        ),
                      ],
                    ),
                    if (metric?.hasOverdueAlert ?? false)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          tr('Bakım gecikti'),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: t.danger,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Wrap(
                alignment: WrapAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: () => showVehicleFormSheet(context, existing: v),
                    child: Text(tr('Düzenle')),
                  ),
                  DangerTextButton(
                    label: tr('Sil'),
                    onPressed: () => _delete(context, ref),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final bool ok = await confirmDestructive(
      context,
      title: tr('{0} silinsin mi?', <Object?>[
        TrFormatters.plate(vehicle.plate),
      ]),
      message: tr(
        'Aracın tüm yakıt, gider ve hatırlatıcı kayıtları da silinir. '
        'Geri alınamaz.',
      ),
      confirmLabel: tr('Aracı sil'),
    );
    if (!ok || !context.mounted) return;
    await runGuarded(
      context,
      () =>
          ref.read(fleetControllerProvider.notifier).removeVehicle(vehicle.id),
      successMessage: tr('Araç silindi.'),
    );
  }
}

class _DriverRow extends ConsumerWidget {
  const _DriverRow({required this.driver});

  final Driver driver;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String note = <String>[
      if ((driver.phone ?? '').trim().isNotEmpty) driver.phone!.trim(),
      if ((driver.note ?? '').trim().isNotEmpty) driver.note!.trim(),
    ].join(', ');
    return Row(
      children: <Widget>[
        Expanded(
          child: LedgerRow(
            icon: Icons.person_outline,
            label: driver.fullName,
            note: note.isEmpty ? null : note,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: DangerTextButton(
            label: tr('Sil'),
            onPressed: () async {
              final bool ok = await confirmDestructive(
                context,
                title: tr('{0} silinsin mi?', <Object?>[driver.fullName]),
                message: tr('Yakıt kayıtları kalır, sürücü adı kaldırılır.'),
              );
              if (!ok || !context.mounted) return;
              await runGuarded(
                context,
                () => ref
                    .read(fleetControllerProvider.notifier)
                    .removeDriver(driver.id),
              );
            },
          ),
        ),
      ],
    );
  }
}
