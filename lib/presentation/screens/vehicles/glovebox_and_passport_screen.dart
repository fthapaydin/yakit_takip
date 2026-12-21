import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/glovebox_profile.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/services/analytics_and_export_service.dart';
import '../../../domain/services/verified_vehicle_passport_service.dart';
import '../../providers/fleet_provider.dart';

class DigitalGloveboxScreen extends ConsumerStatefulWidget {
  const DigitalGloveboxScreen({
    super.key,
    required this.vehicle,
  });

  final Vehicle vehicle;

  @override
  ConsumerState<DigitalGloveboxScreen> createState() =>
      _DigitalGloveboxScreenState();
}

class _DigitalGloveboxScreenState extends ConsumerState<DigitalGloveboxScreen> {
  late final TextEditingController _oilSpecCtrl;
  late final TextEditingController _oilCapCtrl;
  late final TextEditingController _tireSpecCtrl;
  late final TextEditingController _tireKmCtrl;
  late final TextEditingController _batteryCtrl;
  late final TextEditingController _insuranceCtrl;
  late final TextEditingController _kaskoCtrl;
  late final TextEditingController _roadsideCtrl;
  late final TextEditingController _partsCtrl;
  TireSeasonType _tireSeason = TireSeasonType.summer;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final VehicleGloveboxProfile? p =
        ref.read(fleetControllerProvider).gloveboxProfile;
    _oilSpecCtrl = TextEditingController(text: p?.engineOilSpec ?? '');
    _oilCapCtrl = TextEditingController(text: p?.oilCapacityLiters ?? '');
    _tireSpecCtrl = TextEditingController(text: p?.tireSizeAndPressure ?? '');
    _tireKmCtrl = TextEditingController(
      text: p?.tireMountedAtKm != null
          ? TrFormatters.integer(p!.tireMountedAtKm!)
          : '',
    );
    _batteryCtrl = TextEditingController(text: p?.batteryInstallDate ?? '');
    _insuranceCtrl =
        TextEditingController(text: p?.insuranceCompanyAndPolicyNo ?? '');
    _kaskoCtrl = TextEditingController(text: p?.kaskoCompanyAndPolicyNo ?? '');
    _roadsideCtrl =
        TextEditingController(text: p?.roadsideAssistancePhone ?? '');
    _partsCtrl = TextEditingController(text: p?.partCodesAndNotes ?? '');
    _tireSeason = p?.activeTireSeason ?? TireSeasonType.summer;
  }

  @override
  void dispose() {
    _oilSpecCtrl.dispose();
    _oilCapCtrl.dispose();
    _tireSpecCtrl.dispose();
    _tireKmCtrl.dispose();
    _batteryCtrl.dispose();
    _insuranceCtrl.dispose();
    _kaskoCtrl.dispose();
    _roadsideCtrl.dispose();
    _partsCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(fleetControllerProvider.notifier).saveGloveboxProfile(
            vehicleId: widget.vehicle.id,
            engineOilSpec: _oilSpecCtrl.text,
            oilCapacityLiters: _oilCapCtrl.text,
            tireSizeAndPressure: _tireSpecCtrl.text,
            activeTireSeason: _tireSeason,
            tireMountedAtKm: TrFormatters.parseInteger(_tireKmCtrl.text),
            batteryInstallDate: _batteryCtrl.text,
            insuranceCompanyAndPolicyNo: _insuranceCtrl.text,
            kaskoCompanyAndPolicyNo: _kaskoCtrl.text,
            roadsideAssistancePhone: _roadsideCtrl.text,
            partCodesAndNotes: _partsCtrl.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Dijital torpido ve lastik sicili kaydedildi.'),
        ),
      );
      Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final FleetState fleet = ref.watch(fleetControllerProvider);
    final int currentKm = fleet.currentVehicleKm;
    final int? mountedKm = TrFormatters.parseInteger(_tireKmCtrl.text);
    final int? drivenOnTires =
        (mountedKm != null && currentKm >= mountedKm)
            ? (currentKm - mountedKm)
            : null;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('Dijital Torpido & Lastik Sicili'),
            Text(
              '${widget.vehicle.name} • ${widget.vehicle.plate}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.inkSecondary,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
          children: <Widget>[
            // 1. LASTİK VE KM SAYACI
            Card(
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Text(
                      'Aktif Lastik Seti ve Kullanım Sayacı',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<TireSeasonType>(
                      segments: TireSeasonType.values
                          .map(
                            (TireSeasonType t) => ButtonSegment<TireSeasonType>(
                              value: t,
                              label: Text(
                                switch (t) {
                                  TireSeasonType.summer => 'Yazlık',
                                  TireSeasonType.winter => 'Kışlık',
                                  TireSeasonType.allSeason => '4 Mevsim',
                                },
                              ),
                            ),
                          )
                          .toList(growable: false),
                      selected: <TireSeasonType>{_tireSeason},
                      onSelectionChanged: (Set<TireSeasonType> s) =>
                          setState(() => _tireSeason = s.first),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _tireSpecCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Lastik Ebadı, Marka & Hava Basıncı',
                        hintText: 'Örn. 215/55 R17 Continental • Ön/Arka 34 PSI',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _tireKmCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [TrIntegerInputFormatter()],
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Bu Lastik Setinin Takıldığı KM',
                        hintText: TrFormatters.integer(currentKm),
                        suffixText: 'km',
                      ),
                    ),
                    if (drivenOnTires != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: drivenOnTires >= 40000
                              ? AppColors.fuelAmberSoft
                              : AppColors.positiveSoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Text(
                              'Mevcut ${_tireSeason.label} ile yapılan yol:',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: drivenOnTires >= 40000
                                    ? AppColors.fuelAmber
                                    : AppColors.positive,
                              ),
                            ),
                            Text(
                              TrFormatters.km(drivenOnTires),
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: drivenOnTires >= 40000
                                    ? AppColors.fuelAmber
                                    : AppColors.positive,
                                fontFeatures: AppTheme.tabularNums,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // 2. MOTOR YAĞI, AKÜ VE PARÇA KODLARI
            Card(
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Text(
                      'Motor Yağı, Akü ve Yedek Parça Kodları',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _oilSpecCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Motor Yağı Tipi / Kodu',
                              hintText: '5W-30 Tam Sentetik',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _oilCapCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Kapasite',
                              hintText: '4,7 L',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _batteryCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Akü Marka / Amper & Takılış Tarihi',
                        hintText: 'Örn. Varta 72Ah EFB • Ekim 2025',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _partsCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Filtre / Silecek / Bujiler & Özel Notlar',
                        hintText: 'Ön silecek 650/450mm, Mann filtre kodu vb.',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // 3. SİGORTA, KASKO VE ACİL YOL YARDIM
            Card(
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Text(
                      'Poliçe Numaraları ve Acil Çekici / Yol Yardım',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _insuranceCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Trafik Sigortası Şirket & Poliçe No',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _kaskoCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Kasko Şirket & Poliçe No',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _roadsideCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Acil Yol Yardım / Çekici Telefonu',
                        hintText: '0850 XXX XX XX',
                        prefixIcon: Icon(Icons.phone_in_talk_outlined, size: 20),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Torpido Bilgilerini Kaydet'),
            ),
          ],
        ),
      ),
    );
  }
}

class VerifiedResalePassportScreen extends ConsumerStatefulWidget {
  const VerifiedResalePassportScreen({
    super.key,
    required this.vehicle,
  });

  final Vehicle vehicle;

  @override
  ConsumerState<VerifiedResalePassportScreen> createState() =>
      _VerifiedResalePassportScreenState();
}

class _VerifiedResalePassportScreenState
    extends ConsumerState<VerifiedResalePassportScreen> {
  bool _hidePlate = false;
  bool _hideFinancialAmounts = true;

  @override
  Widget build(BuildContext context) {
    final FleetState fleet = ref.watch(fleetControllerProvider);
    final VerifiedPassportMetrics metrics =
        VerifiedVehiclePassportService.computeMetrics(
      vehicle: widget.vehicle,
      analyzedEntries: fleet.analyzedEntries,
      expenses: fleet.expenses,
    );
    final String reportText =
        VerifiedVehiclePassportService.generateShareableReport(
      vehicle: widget.vehicle,
      summary: fleet.summary,
      analyzedEntries: fleet.analyzedEntries,
      expenses: fleet.expenses,
      glovebox: fleet.gloveboxProfile,
      hidePlate: _hidePlate,
      hideFinancialAmounts: _hideFinancialAmounts,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Doğrulanmış KM & Ekspertiz Karnesi'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
          children: <Widget>[
            // ÜST ROZET KARTI
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.slateDark,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        metrics.isChronologyIntact
                            ? Icons.verified_rounded
                            : Icons.info_outline,
                        color: const Color(0xFF6EE7B7),
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          metrics.isChronologyIntact
                              ? 'Kronolojik Kilometre Bütünlüğü Doğrulandı'
                              : 'Kilometre Kayıt Özeti',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${widget.vehicle.name} • ${_hidePlate ? VerifiedVehiclePassportService.maskPlate(widget.vehicle.plate) : widget.vehicle.plate}',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      _PassportBadgeMetric(
                        label: 'TAKİP EDİLEN YOL',
                        value: TrFormatters.km(metrics.verifiedDistanceSpanKm),
                      ),
                      _PassportBadgeMetric(
                        label: 'GÖRSEL KANIT',
                        value: '%${metrics.photoCoveragePercent}',
                      ),
                      _PassportBadgeMetric(
                        label: 'KAYITLI BAKIM',
                        value: '${metrics.maintenanceRecordCount} işlem',
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // GİZLİLİK SEÇENEKLERİ
            Card(
              child: Column(
                children: <Widget>[
                  SwitchListTile(
                    value: _hideFinancialAmounts,
                    activeThumbColor: AppColors.fuelAmber,
                    title: const Text(
                      'Ödenen TL Tutarlarını Gizle',
                      style:
                          TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Alıcıya sadece kilometre tutarlılığını, tüketimi ve yapılan bakımları gösterir.',
                      style: TextStyle(fontSize: 12),
                    ),
                    onChanged: (bool v) =>
                        setState(() => _hideFinancialAmounts = v),
                  ),
                  const Divider(),
                  SwitchListTile(
                    value: _hidePlate,
                    activeThumbColor: AppColors.fuelAmber,
                    title: const Text(
                      'Plakayı Maskele (34 *** 34)',
                      style:
                          TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'İlan sitelerinde paylaşırken plakanızı gizler.',
                      style: TextStyle(fontSize: 12),
                    ),
                    onChanged: (bool v) => setState(() => _hidePlate = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // CANLI KARNE METNİ ÖNİZLEMESİ
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: SelectableText(
                  reportText,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    fontFamily: 'monospace',
                    fontFeatures: AppTheme.tabularNums,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: reportText));
                final String savedPath =
                    await AnalyticsAndExportService.saveExportFile(
                  fileName:
                      'ekspertiz_karnesi_${widget.vehicle.plate.replaceAll(' ', '_')}.txt',
                  content: reportText,
                  includeUtf8Bom: true,
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Ekspertiz karnesi kopyalandı ve kaydedildi ($savedPath).',
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.share_outlined, size: 18),
              label: const Text('Ekspertiz Karnesini Kopyala & Dosyaya Kaydet'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PassportBadgeMetric extends StatelessWidget {
  const _PassportBadgeMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(
            color: Colors.white60,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
            fontFeatures: AppTheme.tabularNums,
          ),
        ),
      ],
    );
  }
}
