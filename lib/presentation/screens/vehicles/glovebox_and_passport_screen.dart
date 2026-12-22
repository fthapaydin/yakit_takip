import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/glovebox_profile.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/services/analytics_and_export_service.dart';
import '../../../domain/services/verified_vehicle_passport_service.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/kontak_widgets.dart';

class DigitalGloveboxScreen extends ConsumerStatefulWidget {
  const DigitalGloveboxScreen({super.key, required this.vehicle});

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

  /// Profil bu araca ait olarak yüklenene kadar Kaydet kapalıdır:
  /// başka aracın torpido bilgisinin bu araca yazılmasını engeller (V7 §3.1).
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _oilSpecCtrl = TextEditingController();
    _oilCapCtrl = TextEditingController();
    _tireSpecCtrl = TextEditingController();
    _tireKmCtrl = TextEditingController();
    _batteryCtrl = TextEditingController();
    _insuranceCtrl = TextEditingController();
    _kaskoCtrl = TextEditingController();
    _roadsideCtrl = TextEditingController();
    _partsCtrl = TextEditingController();

    final VehicleGloveboxProfile? cached = ref
        .read(fleetControllerProvider)
        .gloveboxProfile;
    if (cached != null && cached.vehicleId == widget.vehicle.id) {
      _apply(cached);
      _loaded = true;
    } else {
      _loadForVehicle();
    }
  }

  Future<void> _loadForVehicle() async {
    try {
      final VehicleGloveboxProfile? p = await ref
          .read(fleetRepositoryProvider)
          .getGloveboxProfile(
            ownerId: widget.vehicle.ownerId,
            vehicleId: widget.vehicle.id,
          );
      if (!mounted) return;
      setState(() {
        if (p != null && p.vehicleId == widget.vehicle.id) _apply(p);
        _loaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Torpido bilgileri yüklenemedi.')),
      );
    }
  }

  void _apply(VehicleGloveboxProfile p) {
    _oilSpecCtrl.text = p.engineOilSpec ?? '';
    _oilCapCtrl.text = p.oilCapacityLiters ?? '';
    _tireSpecCtrl.text = p.tireSizeAndPressure ?? '';
    _tireKmCtrl.text = p.tireMountedAtKm != null
        ? TrFormatters.integer(p.tireMountedAtKm!)
        : '';
    _batteryCtrl.text = p.batteryInstallDate ?? '';
    _insuranceCtrl.text = p.insuranceCompanyAndPolicyNo ?? '';
    _kaskoCtrl.text = p.kaskoCompanyAndPolicyNo ?? '';
    _roadsideCtrl.text = p.roadsideAssistancePhone ?? '';
    _partsCtrl.text = p.partCodesAndNotes ?? '';
    _tireSeason = p.activeTireSeason;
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
      await ref
          .read(fleetControllerProvider.notifier)
          .saveGloveboxProfile(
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
        const SnackBar(content: Text('Torpido bilgileri kaydedildi.')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is AppException ? e.message : 'Torpido bilgileri kaydedilemedi.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final FleetState fleet = ref.watch(fleetControllerProvider);
    final KontakTokens t = KontakTokens.of(context);
    final int currentKm = fleet.currentVehicleKm;
    final int? mountedKm = TrFormatters.parseInteger(_tireKmCtrl.text);
    final int? drivenOnTires = (mountedKm != null && currentKm >= mountedKm)
        ? (currentKm - mountedKm)
        : null;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('Dijital Torpido'),
            Text(
              '${widget.vehicle.name} • ${widget.vehicle.plate}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: t.subInk,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
          children: <Widget>[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'Lastik Seti',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: t.ink,
                      ),
                    ),
                    const SizedBox(height: 10),
                    KontakTrackTabs<TireSeasonType>(
                      selected: _tireSeason,
                      onChanged: (TireSeasonType next) =>
                          setState(() => _tireSeason = next),
                      options: const <KontakTabOption<TireSeasonType>>[
                        KontakTabOption<TireSeasonType>(
                          value: TireSeasonType.summer,
                          label: 'Yazlık',
                        ),
                        KontakTabOption<TireSeasonType>(
                          value: TireSeasonType.winter,
                          label: 'Kışlık',
                        ),
                        KontakTabOption<TireSeasonType>(
                          value: TireSeasonType.allSeason,
                          label: '4 Mevsim',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _tireSpecCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Ebat & Basınç',
                        hintText: '215/55 R17 • 34 PSI',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _tireKmCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [TrIntegerInputFormatter()],
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Takıldığı KM',
                        hintText: TrFormatters.integer(currentKm),
                        suffixText: 'km',
                      ),
                    ),
                    if (drivenOnTires != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: drivenOnTires >= 40000
                              ? t.accentBg
                              : t.positiveBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Text(
                              'Kullanım',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: drivenOnTires >= 40000
                                    ? t.accent
                                    : t.positive,
                              ),
                            ),
                            Text(
                              TrFormatters.km(drivenOnTires),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: drivenOnTires >= 40000
                                    ? t.accent
                                    : t.positive,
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
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'Yağ, Akü & Parçalar',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: t.ink,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _oilSpecCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Motor Yağı',
                              hintText: '5W-30',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _oilCapCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Litre',
                              hintText: '4,7 L',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _batteryCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Akü Bilgisi',
                        hintText: '72Ah EFB • Ekim 2025',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _partsCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Parça Kodları / Notlar',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'Poliçe & Yol Yardım',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: t.ink,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _insuranceCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Trafik Sigortası & Poliçe No',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _kaskoCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Kasko & Poliçe No',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _roadsideCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Çekici / Yol Yardım Tel',
                        prefixIcon: Icon(
                          Icons.phone_in_talk_outlined,
                          size: 19,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: (_saving || !_loaded) ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }
}

class VerifiedResalePassportScreen extends ConsumerStatefulWidget {
  const VerifiedResalePassportScreen({super.key, required this.vehicle});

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
    final KontakTokens t = KontakTokens.of(context);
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
      appBar: AppBar(title: const Text('Doğrulanmış KM Karnesi')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
          children: <Widget>[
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
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          metrics.isChronologyIntact
                              ? 'Kronolojik KM Doğrulandı'
                              : 'KM Özeti',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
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
                        label: 'KAYITLI YOL',
                        value: TrFormatters.km(metrics.verifiedDistanceSpanKm),
                      ),
                      _PassportBadgeMetric(
                        label: 'GÖRSEL KANIT',
                        value: '%${metrics.photoCoveragePercent}',
                      ),
                      _PassportBadgeMetric(
                        label: 'BAKIM',
                        value: '${metrics.maintenanceRecordCount} kayıt',
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Card(
              child: Column(
                children: <Widget>[
                  SwitchListTile(
                    dense: true,
                    value: _hideFinancialAmounts,
                    activeThumbColor: t.accent,
                    title: const Text(
                      'TL Tutarlarını Gizle',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onChanged: (bool v) =>
                        setState(() => _hideFinancialAmounts = v),
                  ),
                  const Divider(),
                  SwitchListTile(
                    dense: true,
                    value: _hidePlate,
                    activeThumbColor: t.accent,
                    title: const Text(
                      'Plakayı Maskele',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onChanged: (bool v) => setState(() => _hidePlate = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: SelectableText(
                  reportText,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.45,
                    color: t.ink,
                    fontFamily: 'monospace',
                    fontFeatures: AppTheme.tabularNums,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: reportText));
                final String
                savedPath = await AnalyticsAndExportService.saveExportFile(
                  fileName:
                      // Plaka gizliyse dosya adı da gerçek plakayı sızdırmamalı
                      'kontak_karne_${(_hidePlate ? VerifiedVehiclePassportService.maskPlate(widget.vehicle.plate) : widget.vehicle.plate).replaceAll(RegExp(r'[^A-Za-z0-9*]'), '_')}.txt',
                  content: reportText,
                  includeUtf8Bom: true,
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Karne kopyalandı ($savedPath).')),
                );
              },
              icon: const Icon(Icons.copy_outlined, size: 18),
              label: const Text('Kopyala & Dosyaya Kaydet'),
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
            fontSize: 14,
            fontWeight: FontWeight.w800,
            fontFeatures: AppTheme.tabularNums,
          ),
        ),
      ],
    );
  }
}
