import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/validators/app_validators.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/vehicle.dart';
import '../../providers/auth_provider.dart';
import '../../providers/fleet_provider.dart';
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
      backgroundColor: AppColors.surface,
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
                  'Şoför / Sürücü Ekle',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Kadran görüntüsü gönderen şoförlerinizi ekleyerek kimin kaç kilometre yaptığını ayrı ayrı takip edebilirsiniz.',
                  style: TextStyle(fontSize: 13, color: AppColors.inkSecondary),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  validator: (String? v) =>
                      (v == null || v.trim().length < 2)
                          ? 'Şoför adını giriniz.'
                          : null,
                  decoration: const InputDecoration(
                    labelText: 'Ad Soyad',
                    hintText: 'Örn. Ahmet Yılmaz',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Telefon (Opsiyonel)',
                    hintText: '05XX XXX XX XX',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Not / Bölge (Opsiyonel)',
                  ),
                ),
                const SizedBox(height: 18),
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
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text(e.message)),
                      );
                    }
                  },
                  child: const Text('Şoförü Kaydet'),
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
      backgroundColor: AppColors.surface,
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
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 14),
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
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: nextCtrl,
                        obscureText: true,
                        onChanged: (_) => setModalState(() {}),
                        validator: (String? v) =>
                            AppValidators.validatePassword(
                          v,
                          email: userEmail,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Yeni Şifre',
                        ),
                      ),
                      const SizedBox(height: 10),
                      PasswordPolicyChecklist(
                        password: nextCtrl.text,
                        email: userEmail,
                      ),
                      const SizedBox(height: 12),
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
                      const SizedBox(height: 18),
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
                                content: Text('Şifreniz başarıyla güncellendi.'),
                              ),
                            );
                          } else {
                            final String err =
                                ref.read(authControllerProvider).errorMessage ??
                                    'Şifre güncellenemedi.';
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text(err)),
                            );
                          }
                        },
                        child: const Text('Şifreyi Güncelle'),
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
    final AppUser? user = auth.user;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
      children: <Widget>[
        // 1. ARAÇLARIM BÖLÜMÜ
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            const Text(
              'Araçlarım',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            TextButton.icon(
              onPressed: () => showAddVehicleSheet(context),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Araç Ekle'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (fleet.vehicles.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: <Widget>[
                  const Text(
                    'Henüz kayıtlı bir araç yok.',
                    style: TextStyle(color: AppColors.inkSecondary),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => showAddVehicleSheet(context),
                    icon: const Icon(Icons.directions_car_outlined, size: 18),
                    label: const Text('İlk Aracı Tanımla'),
                  ),
                ],
              ),
            ),
          )
        else
          ...fleet.vehicles.map(
            (Vehicle v) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  onTap: () => ref
                      .read(fleetControllerProvider.notifier)
                      .selectVehicle(v.id),
                  leading: CircleAvatar(
                    backgroundColor: v.id == fleet.selectedVehicle?.id
                        ? AppColors.slateDark
                        : AppColors.surfaceMuted,
                    foregroundColor: v.id == fleet.selectedVehicle?.id
                        ? Colors.white
                        : AppColors.ink,
                    child: const Icon(Icons.directions_car_outlined, size: 20),
                  ),
                  title: Text(
                    '${v.name} (${v.plate})',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  subtitle: Text(
                    '${v.fuelType.label} • Başlangıç: ${TrFormatters.km(v.initialKm)}'
                    '${v.tankCapacityLiters != null ? ' • Depo: ${TrFormatters.liters(v.tankCapacityLiters!)}' : ''}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                  trailing: IconButton(
                    tooltip: 'Aracı Sil',
                    icon: const Icon(
                      Icons.delete_outline,
                      color: AppColors.inkMuted,
                      size: 20,
                    ),
                    onPressed: () async {
                      final bool? confirm = await showDialog<bool>(
                        context: context,
                        builder: (BuildContext ctx) => AlertDialog(
                          title: const Text('Aracı Sil'),
                          content: Text(
                            '${v.name} (${v.plate}) ve bu araca ait tüm yakıt kayıtları silinecek. Onaylıyor musunuz?',
                          ),
                          actions: <Widget>[
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
                              child: const Text('Vazgeç'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.of(ctx).pop(true),
                              child: const Text('Sil'),
                            ),
                          ],
                        ),
                      );
                      if (confirm == true) {
                        await ref
                            .read(fleetControllerProvider.notifier)
                            .removeVehicle(v.id);
                      }
                    },
                  ),
                ),
              ),
            ),
          ),

        const SizedBox(height: 18),

        // 1.5 SEÇİLİ ARAÇ DİJİTİL TORPİDO & EKSPERTİZ KARNESİ
        if (fleet.selectedVehicle != null) ...<Widget>[
          Text(
            '${fleet.selectedVehicle!.name} — Özel Araç Sicili',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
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
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.fuelAmberSoft,
                    foregroundColor: AppColors.fuelAmber,
                    child: Icon(Icons.folder_special_outlined, size: 20),
                  ),
                  title: const Text(
                    'Dijital Torpido & Lastik KM Sayacı',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: Text(
                    fleet.gloveboxProfile?.drivenKmOnCurrentTires(
                              fleet.currentVehicleKm,
                            ) !=
                            null
                        ? '${fleet.gloveboxProfile!.activeTireSeason.label}: ${TrFormatters.km(fleet.gloveboxProfile!.drivenKmOnCurrentTires(fleet.currentVehicleKm)!)} yapıldı'
                        : 'Motor yağı kodu, yazlık/kışlık lastik km, poliçe & çekici no',
                    style: const TextStyle(
                      fontSize: 12,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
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
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.positiveSoft,
                    foregroundColor: AppColors.positive,
                    child: Icon(Icons.verified_outlined, size: 20),
                  ),
                  title: const Text(
                    'İkinci El Satış & Doğrulanmış KM Karnesi',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Alıcıya veya denetçiye özel fiyat/plaka gizlemeli resmi araç sicil raporu',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],

        // 2. ŞOFÖR / EKİP YÖNETİMİ (İSTEĞE BAĞLI)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            const Text(
              'Şoförler (İsteğe Bağlı Ekip Takibi)',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            TextButton.icon(
              onPressed: () => _showAddDriverSheet(context, ref),
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
              label: const Text('Şoför Ekle'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (fleet.drivers.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Şahsi kullanımda şoför eklemenize gerek yoktur. Aracı başka sürücüler de kullanıyorsa şoför ekleyerek kayıtları sürücü bazında filtreleyebilirsiniz.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.inkSecondary,
                  height: 1.4,
                ),
              ),
            ),
          )
        else
          ...fleet.drivers.map(
            (Driver d) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.surfaceMuted,
                    foregroundColor: AppColors.ink,
                    child: Icon(Icons.badge_outlined, size: 19),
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
                          style: const TextStyle(fontSize: 12.5),
                        )
                      : null,
                  trailing: IconButton(
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 20,
                      color: AppColors.inkMuted,
                    ),
                    onPressed: () => ref
                        .read(fleetControllerProvider.notifier)
                        .removeDriver(d.id),
                  ),
                ),
              ),
            ),
          ),

        const SizedBox(height: 22),

        // 3. HESAP VE GÜVENLİK
        const Text(
          'Hesap ve Güvenlik',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: <Widget>[
              if (user != null)
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.slateDark,
                    foregroundColor: Colors.white,
                    child: Icon(Icons.person_outline, size: 20),
                  ),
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
                    const Row(
                      children: <Widget>[
                        Icon(Icons.contrast_outlined, size: 20),
                        SizedBox(width: 16),
                        Text(
                          'Görünüm Teması',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<ThemeMode>(
                      segments: const <ButtonSegment<ThemeMode>>[
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.light,
                          label: Text('Açık'),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.dark,
                          label: Text('Koyu'),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.system,
                          label: Text('Otomatik'),
                        ),
                      ],
                      selected: <ThemeMode>{themeMode},
                      onSelectionChanged: (Set<ThemeMode> next) {
                        ref
                            .read(themeModeProvider.notifier)
                            .setThemeMode(next.first);
                      },
                    ),
                  ],
                ),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.shield_outlined, size: 20),
                title: const Text(
                  'Veri Güvenlik Modu',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  cfg.mode == DataBackendMode.localSecure
                      ? 'Donanım Destekli Cihaz Kasası (PBKDF2 + Keychain/Keystore)'
                      : 'Merkezi REST API (${cfg.apiBaseUrl})',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
              if (user != null) ...<Widget>[
                const Divider(),
                ListTile(
                  onTap: () => _showChangePasswordSheet(
                    context,
                    ref,
                    user.email,
                  ),
                  leading: const Icon(Icons.lock_reset, size: 20),
                  title: const Text(
                    'Şifre Değiştir',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                ),
              ],
              const Divider(),
              ListTile(
                onTap: () async {
                  await ref.read(authControllerProvider.notifier).signOut();
                },
                leading: const Icon(
                  Icons.logout,
                  size: 20,
                  color: AppColors.danger,
                ),
                title: const Text(
                  'Güvenli Çıkış Yap',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.danger,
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
