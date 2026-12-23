import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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
import '../../providers/fleet_provider.dart';
import '../../providers/release_provider.dart';
import '../../widgets/guarded_actions.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/wide_layout.dart';
import '../../widgets/language_tabs.dart';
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
    final KontakTokens t = KontakTokens.of(context);
    final Vehicle? selected = fleet.selectedVehicle;
    final int? tireKm = fleet.gloveboxProfile?.drivenKmOnCurrentTires(
      fleet.currentVehicleKm,
    );

    void open(Widget screen) => openPage<void>(context, screen);

    return ListView(
      padding: tabListPadding(context),
      children: <Widget>[
        Section(
          title: tr('Araçlar'),
          action: fleet.vehicles.isEmpty
              ? null
              : (tr('Araç ekle'), () => showAddVehicleSheet(context)),
          children: <Widget>[
            if (fleet.vehicles.isEmpty)
              LedgerRow(
                label: tr('Araç ekle'),
                onTap: () => showAddVehicleSheet(context),
              )
            else
              for (final Vehicle v in fleet.vehicles)
                _VehicleRow(
                  vehicle: v,
                  metric: fleet.fleetOverview.metricForVehicle(v.id),
                  selected: fleet.vehicles.length > 1 && v.id == selected?.id,
                ),
          ],
        ),
        if (selected != null)
          Section(
            title: fleet.vehicles.length > 1
                ? TrFormatters.plate(selected.plate)
                : tr('Araç bilgileri'),
            children: <Widget>[
              LedgerRow(
                label: tr('Torpido'),
                note: tireKm == null
                    ? null
                    : '${fleet.gloveboxProfile!.activeTireSeason.label}, '
                          '${TrFormatters.km(tireKm)}',
                onTap: () => open(DigitalGloveboxScreen(vehicle: selected)),
              ),
              LedgerRow(
                label: tr('Km karnesi'),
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
                label: tr('Sürücü ekle'),
                onTap: () => showDriverFormSheet(context),
              )
            else
              for (final Driver d in fleet.drivers) _DriverRow(driver: d),
          ],
        ),
        Section(
          title: tr('Görünüm'),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(kPageInset),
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
          ],
        ),
        Section(
          title: tr('Dil'),
          children: const <Widget>[
            Padding(padding: EdgeInsets.all(kPageInset), child: LanguageTabs()),
          ],
        ),
        if (user != null)
          Section(
            title: tr('Hesap'),
            children: <Widget>[
              LedgerRow(label: user.fullName, note: user.email),
              LedgerRow(
                label: tr('Kayıtlar'),
                value: cfg.mode == DataBackendMode.localSecure
                    ? tr('Bu cihazda')
                    : (Uri.tryParse(cfg.apiBaseUrl)?.host ?? cfg.apiBaseUrl),
              ),
              LedgerRow(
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
                  await runGuarded(
                    context,
                    () => ref.read(authControllerProvider.notifier).signOut(),
                  );
                },
                child: LedgerRow(label: tr('Çıkış yap'), labelColor: t.danger),
              ),
              InkWell(
                onTap: () => showDeleteAccountSheet(context),
                child: LedgerRow(label: tr('Hesabı sil'), labelColor: t.danger),
              ),
            ],
          ),
        Section(
          title: tr('Uygulama'),
          children: <Widget>[
            if (update != null)
              LedgerRow(
                label: tr('Güncelle'),
                value: tr('{0} hazır', <Object?>[update.latest]),
                onTap: () => openUpdateScreen(context, update),
              ),
            LedgerRow(
              label: tr('Yenilikler'),
              value: '$kAppVersion',
              onTap: () => open(WhatsNewScreen(releases: appReleases)),
            ),
            LedgerRow(
              label: tr('Gizlilik politikası'),
              onTap: () => open(const PrivacyScreen()),
            ),
            LedgerRow(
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

class _VehicleRow extends ConsumerWidget {
  const _VehicleRow({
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

    return Semantics(
      selected: selected,
      child: InkWell(
        onTap: () =>
            ref.read(fleetControllerProvider.notifier).selectVehicle(v.id),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(kPageInset, 12, 6, 12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        PlateBadge(v.plate),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            v.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: t.ink,
                            ),
                          ),
                        ),
                        if (selected)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Icon(
                              Icons.check,
                              size: 18,
                              color: t.accent,
                              semanticLabel: tr('Seçili araç'),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      <String>[
                        v.fuelType.label,
                        TrFormatters.km(
                          metric?.latestOdometerKm ?? v.initialKm,
                        ),
                        if (cons != null)
                          TrFormatters.per100(
                            cons,
                            unit: v.fuelType.unitSymbol,
                          ),
                      ].join(', '),
                      style: TextStyle(
                        fontSize: 13,
                        color: t.subInk,
                        fontFeatures: AppTheme.tabularNums,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<bool>(
                tooltip: tr('Araç işlemleri'),
                icon: Icon(Icons.more_vert, color: t.subInk),
                onSelected: (bool edit) => edit
                    ? showVehicleFormSheet(context, existing: v)
                    : _delete(context, ref),
                itemBuilder: (_) => <PopupMenuEntry<bool>>[
                  PopupMenuItem<bool>(value: true, child: Text(tr('Düzenle'))),
                  PopupMenuItem<bool>(
                    value: false,
                    child: Text(tr('Sil'), style: TextStyle(color: t.danger)),
                  ),
                ],
              ),
            ],
          ),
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
