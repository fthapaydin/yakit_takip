import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/validators/input_limits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../core/formatters/tr_input_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/services/file_export.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/glovebox_profile.dart';
import '../../../domain/entities/vehicle.dart';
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tr('Bilgiler yüklenemedi.'))));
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tr('Kaydedildi.'))));
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is AppException
                ? e.message
                : tr('Kaydedilemedi, tekrar deneyin.'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final int currentKm = ref.watch(
      fleetControllerProvider.select((FleetState f) => f.currentVehicleKm),
    );
    final KontakTokens t = KontakTokens.of(context);
    final int? mountedKm = TrFormatters.parseInteger(_tireKmCtrl.text);
    final int? driven = (mountedKm != null && currentKm >= mountedKm)
        ? currentKm - mountedKm
        : null;

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: t.ink,
        ),
      ),
    );
    Widget field(
      TextEditingController c,
      String label, {
      TextInputType? keyboard,
      int maxLines = 1,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        inputFormatters: limitTo(
          maxLines > 1 ? InputLimits.gloveboxNotes : InputLimits.glovebox,
        ),
        keyboardType: keyboard,
        maxLines: maxLines,
        minLines: 1,
        decoration: InputDecoration(labelText: label),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(tr('Torpido')),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: kPageInset),
            child: Center(child: PlateBadge(widget.vehicle.plate)),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: BusyButton(
            label: tr('Kaydet'),
            busy: _saving,
            onPressed: _loaded ? _save : null,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        children: <Widget>[
          heading(tr('Lastik')),
          KontakTrackTabs<TireSeasonType>(
            selected: _tireSeason,
            onChanged: (TireSeasonType next) =>
                setState(() => _tireSeason = next),
            options: <KontakTabOption<TireSeasonType>>[
              KontakTabOption<TireSeasonType>(
                value: TireSeasonType.summer,
                label: tr('Yazlık'),
              ),
              KontakTabOption<TireSeasonType>(
                value: TireSeasonType.winter,
                label: tr('Kışlık'),
              ),
              KontakTabOption<TireSeasonType>(
                value: TireSeasonType.allSeason,
                label: tr('4 mevsim'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          field(_tireSpecCtrl, tr('Ebat ve basınç')),
          TextField(
            controller: _tireKmCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [TrIntegerInputFormatter()],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: tr('Takıldığı km'),
              suffixText: 'km',
            ),
          ),
          if (driven != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
              child: Text(
                tr('Bu lastiklerle {0}', <Object?>[TrFormatters.km(driven)]),
                style: TextStyle(
                  fontSize: 13.5,
                  color: driven >= 40000 ? t.warning : t.subInk,
                  fontFeatures: AppTheme.tabularNums,
                ),
              ),
            ),
          heading(tr('Yağ, akü, parça')),
          Row(
            children: <Widget>[
              Expanded(flex: 2, child: field(_oilSpecCtrl, tr('Motor yağı'))),
              const SizedBox(width: 10),
              Expanded(child: field(_oilCapCtrl, tr('Litre'))),
            ],
          ),
          field(_batteryCtrl, tr('Akü')),
          field(_partsCtrl, tr('Parça kodları, not'), maxLines: 4),
          heading(tr('Sigorta ve yol yardım')),
          field(_insuranceCtrl, tr('Trafik sigortası, poliçe no')),
          field(_kaskoCtrl, tr('Kasko, poliçe no')),
          field(
            _roadsideCtrl,
            tr('Yol yardım telefonu'),
            keyboard: TextInputType.phone,
          ),
        ],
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
      appBar: AppBar(titleSpacing: 0, title: Text(tr('Km karnesi'))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: FilledButton(
            onPressed: () => _copyAndSave(reportText),
            child: Text(tr('Kopyala ve kaydet')),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 20),
        children: <Widget>[
          if (metrics.isChronologyIntact)
            NoticeBar(
              tr('Km kayıtları tutarlı'),
              level: NoticeLevel.positive,
              fullBleed: true,
            ),
          Section(
            children: <Widget>[
              LedgerRow(
                label: tr('Kayıtlı yol'),
                value: TrFormatters.km(metrics.verifiedDistanceSpanKm),
              ),
              LedgerRow(
                label: tr('Fotoğraflı kayıt'),
                value: tr('%{0}', <Object?>[metrics.photoCoveragePercent]),
              ),
              LedgerRow(
                label: tr('Bakım kaydı'),
                value: '${metrics.maintenanceRecordCount}',
              ),
              SwitchRow(
                label: tr('Tutarları gizle'),
                value: _hideFinancialAmounts,
                onChanged: (bool v) =>
                    setState(() => _hideFinancialAmounts = v),
              ),
              SwitchRow(
                label: tr('Plakayı gizle'),
                value: _hidePlate,
                onChanged: (bool v) => setState(() => _hidePlate = v),
              ),
            ],
          ),
          Section(
            title: tr('Önizleme'),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(kPageInset),
                child: SelectableText(
                  reportText,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: t.ink,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _copyAndSave(String reportText) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    // Plaka gizliyse dosya adı da gerçek plakayı sızdırmamalı
    final String plate = _hidePlate
        ? VerifiedVehiclePassportService.maskPlate(widget.vehicle.plate)
        : widget.vehicle.plate;
    try {
      await Clipboard.setData(ClipboardData(text: reportText));
      if (!mounted) return;
      await FileExport.deliver(
        context,
        fileName:
            'kontak_karne_${plate.replaceAll(RegExp(r'[^A-Za-z0-9*]'), '_')}.txt',
        bytes: <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(reportText)],
        mimeType: 'text/plain',
      );
      messenger.showSnackBar(SnackBar(content: Text(tr('Karne kopyalandı.'))));
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(content: Text(tr('Dosya kaydedilemedi.'))),
      );
    }
  }
}
