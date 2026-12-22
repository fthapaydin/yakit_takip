import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/validators/app_validators.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/fleet_overview.dart';
import '../../../domain/entities/vehicle.dart';
import '../../providers/auth_provider.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/guarded_actions.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/password_policy_checklist.dart';
import 'glovebox_and_passport_screen.dart';
import 'vehicle_form_sheet.dart';

class FleetManagementView extends ConsumerWidget {
  const FleetManagementView({super.key});

  Future<void> _showAddDriverSheet(BuildContext context, WidgetRef ref) async {
    final TextEditingController nameCtrl = TextEditingController();
    final TextEditingController phoneCtrl = TextEditingController();
    final TextEditingController noteCtrl = TextEditingController();
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (BuildContext ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  'Sürücü Ekle',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  validator: (String? v) => (v == null || v.trim().length < 2)
                      ? 'Sürücü adını giriniz.'
                      : null,
                  decoration: const InputDecoration(labelText: 'Ad Soyad'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Telefon'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'Not'),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    if (!(formKey.currentState?.validate() ?? false)) return;
                    try {
                      await ref
                          .read(fleetControllerProvider.notifier)
                          .addDriver(
                            fullName: nameCtrl.text,
                            phone: phoneCtrl.text,
                            note: noteCtrl.text,
                          );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    } on AppException catch (e) {
                      if (!ctx.mounted) return;
                      ScaffoldMessenger.of(ctx)
                          .showSnackBar(SnackBar(content: Text(e.message)));
                    }
                  },
                  child: const Text('Kaydet'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showChangePasswordSheet(
    BuildContext context,
    WidgetRef ref,
    String userEmail,
  ) async {
    final TextEditingController currentCtrl = TextEditingController();
    final TextEditingController nextCtrl = TextEditingController();
    final TextEditingController confirmCtrl = TextEditingController();
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (BuildContext ctx) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const Text(
                        'Şifre Değiştir',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: currentCtrl,
                        obscureText: true,
                        validator: (String? v) => (v == null || v.isEmpty)
                            ? 'Mevcut şifrenizi giriniz.'
                            : null,
                        decoration: const InputDecoration(
                          labelText: 'Mevcut Şifre',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: nextCtrl,
                        obscureText: true,
                        onChanged: (_) => setModalState(() {}),
                        validator: (String? v) =>
                            AppValidators.validatePassword(v, email: userEmail),
                        decoration: const InputDecoration(
                          labelText: 'Yeni Şifre',
                        ),
                      ),
                      const SizedBox(height: 10),
                      PasswordPolicyChecklist(
                        password: nextCtrl.text,
                        email: userEmail,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: confirmCtrl,
                        obscureText: true,
                        validator: (String? v) =>
                            AppValidators.validatePasswordConfirmation(
                              v,
                              nextCtrl.text,
                            ),
                        decoration: const InputDecoration(
                          labelText: 'Yeni Şifre Tekrar',
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () async {
                          if (!(formKey.currentState?.validate() ?? false)) {
                            return;
                          }
                          final bool ok = await ref
                              .read(authControllerProvider.notifier)
                              .changePassword(
                                currentPassword: currentCtrl.text,
                                newPassword: nextCtrl.text,
                              );
                          if (!ctx.mounted) return;
                          if (ok) {
                            Navigator.of(ctx).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Şifreniz güncellendi.'),
                              ),
                            );
                          } else {
                            final String err =
                                ref.read(authControllerProvider).errorMessage ??
                                'Şifre güncellenemedi.';
                            ScaffoldMessenger.of(ctx)
                                .showSnackBar(SnackBar(content: Text(err)));
                          }
                        },
                        child: const Text('Güncelle'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final FleetState fleet = ref.watch(fleetControllerProvider);
    final AuthState auth = ref.watch(authControllerProvider);
    final AppConfig cfg = ref.watch(appConfigProvider);
    final ThemeMode themeMode = ref.watch(themeModeProvider);
    final KontakTokens t = KontakTokens.of(context);
    final AppUser? user = auth.user;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
      children: <Widget>[
        if (fleet.vehicles.length > 1) ...<Widget>[
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.slateDark,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: <Widget>[
                const Icon(
                  Icons.hub_outlined,
                  color: AppColors.fuelAmber,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${fleet.vehicles.length} Araçlık Filo',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${TrFormatters.km(fleet.fleetOverview.totalFleetDistanceKm)} • ${TrFormatters.currency(fleet.fleetOverview.grandTotalFleetCost)}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontFeatures: AppTheme.tabularNums,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              'Araçlarım (${fleet.vehicles.length})',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: t.ink,
              ),
            ),
            TextButton.icon(
              onPressed: () => showAddVehicleSheet(context),
              icon: const Icon(Icons.add, size: 17),
              label: const Text('Araç Ekle'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (fleet.vehicles.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: OutlinedButton.icon(
                onPressed: () => showAddVehicleSheet(context),
                icon: const Icon(Icons.directions_car_outlined, size: 18),
                label: const Text('İlk Aracı Tanımla'),
              ),
            ),
          )
        else
          ...fleet.vehicles.map((Vehicle v) {
            final bool selected = v.id == fleet.selectedVehicle?.id;
            final VehicleFleetMetric? m = fleet.fleetOverview.metricForVehicle(
              v.id,
            );
            final int liveKm = m?.latestOdometerKm ?? v.initialKm;
            final String subText = <String>[
              v.fuelType.label,
              TrFormatters.km(liveKm),
              if (m != null && m.averageConsumptionPer100Km != null)
                '${TrFormatters.decimal(m.averageConsumptionPer100Km!)} ${v.fuelType.unitSymbol}/100',
            ].join(' • ');

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  onTap: () => ref
                      .read(fleetControllerProvider.notifier)
                      .selectVehicle(v.id),
                  leading: CircleAvatar(
                    backgroundColor: selected ? t.accent : t.muted,
                    foregroundColor: selected ? Colors.white : t.ink,
                    child: const Icon(Icons.directions_car_outlined, size: 19),
                  ),
                  title: Text(
                    '${v.name} (${v.plate})',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    // "6,10 L/100" gibi birimler satır sonunda bölünmesin:
                    // sayı–birim arası bölünmez boşluk, "/" sonrası word joiner.
                    subText
                        .replaceAll(' L/', '\u00A0L/')
                        .replaceAll('/', '/\u2060'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      IconButton(
                        tooltip: 'Aracı düzenle',
                        icon: Icon(
                          Icons.edit_outlined,
                          color: t.hintInk,
                          size: 19,
                        ),
                        onPressed: () =>
                            showVehicleFormSheet(context, existing: v),
                      ),
                      IconButton(
                        tooltip: 'Aracı sil',
                        icon: Icon(
                          Icons.delete_outline,
                          color: t.hintInk,
                          size: 19,
                        ),
                        onPressed: () async {
                          final bool confirm = await confirmDestructive(
                            context,
                            title: 'Aracı Sil',
                            message:
                                '${v.name} (${v.plate}) ile birlikte tüm yakıt, masraf ve hatırlatıcı kayıtları kalıcı olarak silinecek. Bu işlem geri alınamaz.',
                            confirmLabel: 'Aracı ve Kayıtlarını Sil',
                          );
                          if (!confirm || !context.mounted) return;
                          await runGuarded(
                            context,
                            () => ref
                                .read(fleetControllerProvider.notifier)
                                .removeVehicle(v.id),
                            successMessage: 'Araç silindi.',
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),

        if (fleet.selectedVehicle != null) ...<Widget>[
          const SizedBox(height: 14),
          Text(
            'Araç Sicili',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: t.ink,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => DigitalGloveboxScreen(
                          vehicle: fleet.selectedVehicle!,
                        ),
                      ),
                    );
                  },
                  leading: CircleAvatar(
                    backgroundColor: t.accentBg,
                    foregroundColor: t.accent,
                    child: const Icon(Icons.folder_special_outlined, size: 19),
                  ),
                  title: const Text(
                    'Dijital Torpido & Lastik KM',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: Text(
                    fleet.gloveboxProfile?.drivenKmOnCurrentTires(
                              fleet.currentVehicleKm,
                            ) !=
                            null
                        ? '${fleet.gloveboxProfile!.activeTireSeason.label}: ${TrFormatters.km(fleet.gloveboxProfile!.drivenKmOnCurrentTires(fleet.currentVehicleKm)!)}'
                        : 'Yağ kodu, lastik sayacı, poliçe & çekici',
                    style: const TextStyle(
                      fontSize: 12,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 19),
                ),
                const Divider(),
                ListTile(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => VerifiedResalePassportScreen(
                          vehicle: fleet.selectedVehicle!,
                        ),
                      ),
                    );
                  },
                  leading: CircleAvatar(
                    backgroundColor: t.positiveBg,
                    foregroundColor: t.positive,
                    child: const Icon(Icons.verified_outlined, size: 19),
                  ),
                  title: const Text(
                    'Doğrulanmış KM Karnesi',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Satış ve denetim için resmi araç özeti',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 19),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 16),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              'Sürücüler',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: t.ink,
              ),
            ),
            TextButton.icon(
              onPressed: () => _showAddDriverSheet(context, ref),
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 17),
              label: const Text('Ekle'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (fleet.drivers.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'Ek sürücü tanımlanmadı.',
                style: TextStyle(fontSize: 12.5, color: t.subInk),
              ),
            ),
          )
        else
          ...fleet.drivers.map(
            (Driver d) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: t.muted,
                    foregroundColor: t.ink,
                    child: const Icon(Icons.badge_outlined, size: 18),
                  ),
                  title: Text(
                    d.fullName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: (d.phone != null || d.note != null)
                      ? Text(
                          <String>[
                            if (d.phone != null) d.phone!,
                            if (d.note != null) d.note!,
                          ].join(' • '),
                          style: const TextStyle(fontSize: 12),
                        )
                      : null,
                  trailing: IconButton(
                    tooltip: 'Şoförü sil',
                    icon: Icon(
                      Icons.delete_outline,
                      size: 19,
                      color: t.hintInk,
                    ),
                    onPressed: () async {
                      final bool confirm = await confirmDestructive(
                        context,
                        title: 'Şoförü Sil',
                        message:
                            '${d.fullName} silinsin mi? Geçmiş yakıt kayıtları korunur, yalnızca şoför ataması kaldırılır.',
                      );
                      if (!confirm || !context.mounted) return;
                      await runGuarded(
                        context,
                        () => ref
                            .read(fleetControllerProvider.notifier)
                            .removeDriver(d.id),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),

        const SizedBox(height: 18),

        Text(
          'Hesap',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: t.ink,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: <Widget>[
              if (user != null)
                ListTile(
                  leading: const KontakBrandMark(size: 36),
                  title: Text(
                    user.fullName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(user.email),
                ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Text(
                      'Görünüm',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    KontakTrackTabs<ThemeMode>(
                      selected: themeMode,
                      onChanged: (ThemeMode m) =>
                          ref.read(themeModeProvider.notifier).setThemeMode(m),
                      options: const <KontakTabOption<ThemeMode>>[
                        KontakTabOption<ThemeMode>(
                          value: ThemeMode.light,
                          label: 'Açık',
                        ),
                        KontakTabOption<ThemeMode>(
                          value: ThemeMode.dark,
                          label: 'Koyu',
                        ),
                        KontakTabOption<ThemeMode>(
                          value: ThemeMode.system,
                          label: 'Sistem',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.shield_outlined, size: 19),
                title: const Text(
                  'Veri Kasası',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  cfg.mode == DataBackendMode.localSecure
                      ? 'Cihaz Donanım Kasası (Keychain / Keystore)'
                      : 'Merkezi Sunucu (${cfg.apiBaseUrl})',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              if (user != null) ...<Widget>[
                const Divider(),
                ListTile(
                  onTap: () =>
                      _showChangePasswordSheet(context, ref, user.email),
                  leading: const Icon(Icons.lock_reset, size: 19),
                  title: const Text(
                    'Şifre Değiştir',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 19),
                ),
              ],
              const Divider(),
              ListTile(
                onTap: () async {
                  final bool confirm = await confirmDestructive(
                    context,
                    title: 'Çıkış Yap',
                    message: 'Bu cihazdaki oturumunuz kapatılacak.',
                    confirmLabel: 'Çıkış Yap',
                  );
                  if (!confirm || !context.mounted) return;
                  await runGuarded(
                    context,
                    () => ref.read(authControllerProvider.notifier).signOut(),
                  );
                },
                leading: Icon(Icons.logout, size: 19, color: t.danger),
                title: Text(
                  'Çıkış Yap',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: t.danger,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
