import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/validators/app_validators.dart';
import '../../../data/services/odometer_ocr_service.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/fuel_entry.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/services/fuel_analysis_engine.dart';
import '../../../domain/services/odometer_ocr_parser.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/odometer_photo_viewer.dart';

enum _FuelField { liters, unitPrice, totalCost }

class AddFuelEntryScreen extends ConsumerStatefulWidget {
  const AddFuelEntryScreen({
    super.key,
    required this.vehicle,
    this.existingEntry,
  });

  final Vehicle vehicle;
  final FuelEntry? existingEntry;

  @override
  ConsumerState<AddFuelEntryScreen> createState() => _AddFuelEntryScreenState();
}

class _AddFuelEntryScreenState extends ConsumerState<AddFuelEntryScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _kmCtrl = TextEditingController();
  final TextEditingController _litersCtrl = TextEditingController();
  final TextEditingController _unitPriceCtrl = TextEditingController();
  final TextEditingController _totalCostCtrl = TextEditingController();
  final TextEditingController _stationCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();

  final List<_FuelField> _recentEditedFields = <_FuelField>[];
  bool _isAutoCalculating = false;

  late DateTime _recordedAt;
  bool _isFullTank = true;
  bool _isReserveLightOn = false;
  bool _isUttsVerified = false;
  DrivingCondition _drivingCondition = DrivingCondition.mixed;
  DateTime? _imageCapturedAt;
  String? _fuelSubType;
  String? _selectedDriverId;
  String? _odometerImagePath;
  List<OdometerCandidate> _ocrCandidates = const <OdometerCandidate>[];
  bool _isScanningOcr = false;
  bool _isSubmitting = false;

  bool get _isEditing => widget.existingEntry != null;

  @override
  void initState() {
    super.initState();
    final FuelEntry? e = widget.existingEntry;
    if (e != null) {
      _kmCtrl.text = TrFormatters.integer(e.odometerKm);
      _litersCtrl.text = TrFormatters.decimal(e.liters);
      _unitPriceCtrl.text = TrFormatters.decimal(e.pricePerLiter);
      _totalCostCtrl.text = TrFormatters.decimal(e.totalCost);
      _stationCtrl.text = e.stationName ?? '';
      _notesCtrl.text = e.notes ?? '';
      _recordedAt = e.recordedAt;
      _isFullTank = e.isFullTank;
      _isReserveLightOn = e.isReserveLightOn;
      _isUttsVerified = e.isUttsVerified;
      _drivingCondition = e.drivingCondition;
      _imageCapturedAt = e.imageCapturedAt;
      _fuelSubType = e.fuelSubType;
      _selectedDriverId = e.driverId;
      _odometerImagePath = e.odometerImagePath;
    } else {
      _recordedAt = DateTime.now();
      if (widget.vehicle.fuelType.isDualFuel) {
        _fuelSubType = 'lpg';
      }
    }
  }

  @override
  void dispose() {
    _kmCtrl.dispose();
    _litersCtrl.dispose();
    _unitPriceCtrl.dispose();
    _totalCostCtrl.dispose();
    _stationCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  ChronologicalNeighbors _neighbors(List<FuelEntry> entries) {
    return FuelAnalysisEngine.findNeighbors(
      entries,
      _recordedAt,
      excludeEntryId: widget.existingEntry?.id,
    );
  }

  void _onTripleFieldEdited(_FuelField edited) {
    if (_isAutoCalculating) return;
    _recentEditedFields.remove(edited);
    _recentEditedFields.add(edited);
    if (_recentEditedFields.length > 2) {
      _recentEditedFields.removeAt(0);
    }

    final double? liters = TrFormatters.parseDecimal(_litersCtrl.text);
    final double? price = TrFormatters.parseDecimal(_unitPriceCtrl.text);
    final double? total = TrFormatters.parseDecimal(_totalCostCtrl.text);

    _isAutoCalculating = true;
    try {
      if (_recentEditedFields.contains(_FuelField.liters) &&
          _recentEditedFields.contains(_FuelField.unitPrice) &&
          liters != null &&
          liters > 0 &&
          price != null &&
          price > 0) {
        _totalCostCtrl.text = TrFormatters.decimal(liters * price);
      } else if (_recentEditedFields.contains(_FuelField.liters) &&
          _recentEditedFields.contains(_FuelField.totalCost) &&
          liters != null &&
          liters > 0 &&
          total != null &&
          total > 0) {
        _unitPriceCtrl.text = TrFormatters.decimal(total / liters);
      } else if (_recentEditedFields.contains(_FuelField.unitPrice) &&
          _recentEditedFields.contains(_FuelField.totalCost) &&
          price != null &&
          price > 0 &&
          total != null &&
          total > 0) {
        _litersCtrl.text = TrFormatters.decimal(total / price);
      }
    } finally {
      _isAutoCalculating = false;
    }
    setState(() {});
  }

  Future<void> _pickOdometerOrReceiptImage(
    ImageSource source,
    int minExpectedKm,
  ) async {
    setState(() => _isScanningOcr = true);
    try {
      final OdometerScanOutcome? outcome = await ref
          .read(odometerOcrServiceProvider)
          .pickAndScanOdometer(
            source: source,
            minimumExpectedKm: minExpectedKm,
          );
      if (!mounted || outcome == null) return;

      final ReceiptFuelSuggestion rec = outcome.receiptSuggestion;
      setState(() {
        _odometerImagePath = outcome.savedImagePath;
        _imageCapturedAt = outcome.imageCapturedAt;
        _ocrCandidates = outcome.candidates;
        if (outcome.candidates.isNotEmpty && _kmCtrl.text.trim().isEmpty) {
          _kmCtrl.text = TrFormatters.integer(
            outcome.candidates.first.kilometer,
          );
        } else if (outcome.candidates.isNotEmpty && !_isEditing) {
          _kmCtrl.text = TrFormatters.integer(
            outcome.candidates.first.kilometer,
          );
        }
        if (rec.liters != null && _litersCtrl.text.trim().isEmpty) {
          _litersCtrl.text = TrFormatters.decimal(rec.liters!);
        }
        if (rec.unitPrice != null && _unitPriceCtrl.text.trim().isEmpty) {
          _unitPriceCtrl.text = TrFormatters.decimal(rec.unitPrice!);
        }
        if (rec.totalCost != null && _totalCostCtrl.text.trim().isEmpty) {
          _totalCostCtrl.text = TrFormatters.decimal(rec.totalCost!);
        }
      });

      if (rec.hasAny) {
        _onTripleFieldEdited(
          rec.liters != null ? _FuelField.liters : _FuelField.totalCost,
        );
      }

      if (outcome.candidates.isEmpty && !rec.hasAny && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Görüntü eklendi. Değerleri aşağıdan elle girebilirsiniz.',
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Görsel seçilirken bir sorun oluştu, elle giriş yapabilirsiniz.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isScanningOcr = false);
    }
  }

  Future<void> _pickDateTime() async {
    final DateTime? date = await showDatePicker(
      context: context,
      initialDate: _recordedAt,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (date == null || !mounted) return;

    final TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_recordedAt),
    );
    if (!mounted) return;

    setState(() {
      _recordedAt = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? _recordedAt.hour,
        time?.minute ?? _recordedAt.minute,
      );
    });
  }

  Future<bool> _confirmWarnings(List<String> warnings) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) {
        return AlertDialog(
          title: const Text('Değerleri Onaylayın'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: warnings
                .map(
                  (String w) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '• $w',
                      style: const TextStyle(fontSize: 13.5, height: 1.4),
                    ),
                  ),
                )
                .toList(growable: false),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Düzelt'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Doğru, Kaydet'),
            ),
          ],
        );
      },
    );
    return confirmed ?? false;
  }

  Future<void> _submit(List<FuelEntry> currentEntries) async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final ChronologicalNeighbors neighbors = _neighbors(currentEntries);
    final int? km = TrFormatters.parseInteger(_kmCtrl.text);
    final double? liters = TrFormatters.parseDecimal(_litersCtrl.text);
    final double? price = TrFormatters.parseDecimal(_unitPriceCtrl.text);
    final double? total = TrFormatters.parseDecimal(_totalCostCtrl.text);

    final FuelEntryValidationSummary validation =
        AppValidators.validateFuelEntry(
      odometerKm: km,
      liters: liters,
      pricePerLiter: price,
      totalCost: total,
      previousKm: neighbors.previous?.odometerKm,
      nextKm: neighbors.next?.odometerKm,
      vehicleTankCapacityLiters: widget.vehicle.tankCapacityLiters,
    );

    if (!validation.isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(validation.hardErrors.first)),
      );
      return;
    }

    if (validation.requiresConfirmation) {
      final bool proceed = await _confirmWarnings(validation.softWarnings);
      if (!proceed || !mounted) return;
    }

    setState(() => _isSubmitting = true);
    try {
      if (_isEditing) {
        await ref.read(fleetControllerProvider.notifier).updateFuelEntry(
              entryId: widget.existingEntry!.id,
              vehicleId: widget.vehicle.id,
              odometerKm: km!,
              liters: liters!,
              pricePerLiter: price!,
              totalCost: total!,
              isFullTank: _isFullTank,
              isReserveLightOn: !_isFullTank && _isReserveLightOn,
              isUttsVerified: _isUttsVerified,
              drivingCondition: _drivingCondition,
              imageCapturedAt: _imageCapturedAt,
              recordedAt: _recordedAt,
              fuelSubType:
                  widget.vehicle.fuelType.isDualFuel ? _fuelSubType : null,
              driverId: _selectedDriverId,
              stationName: _stationCtrl.text,
              notes: _notesCtrl.text,
              odometerImagePath: _odometerImagePath,
            );
      } else {
        await ref.read(fleetControllerProvider.notifier).addFuelEntry(
              vehicleId: widget.vehicle.id,
              odometerKm: km!,
              liters: liters!,
              pricePerLiter: price!,
              totalCost: total!,
              isFullTank: _isFullTank,
              isReserveLightOn: !_isFullTank && _isReserveLightOn,
              isUttsVerified: _isUttsVerified,
              drivingCondition: _drivingCondition,
              imageCapturedAt: _imageCapturedAt,
              recordedAt: _recordedAt,
              fuelSubType:
                  widget.vehicle.fuelType.isDualFuel ? _fuelSubType : null,
              driverId: _selectedDriverId,
              stationName: _stationCtrl.text,
              notes: _notesCtrl.text,
              odometerImagePath: _odometerImagePath,
            );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final FleetState fleetState = ref.watch(fleetControllerProvider);
    final ChronologicalNeighbors neighbors = _neighbors(fleetState.entries);
    final FuelEntry? prev = neighbors.previous;
    final int minExpectedKm = prev?.odometerKm ?? widget.vehicle.initialKm;
    final String unitSymbol = widget.vehicle.fuelType.unitSymbol;

    final int? typedKm = TrFormatters.parseInteger(_kmCtrl.text);
    final double? typedLiters = TrFormatters.parseDecimal(_litersCtrl.text);
    final double? typedTotal = TrFormatters.parseDecimal(_totalCostCtrl.text);

    final int? liveDeltaKm =
        (prev != null && typedKm != null) ? (typedKm - prev.odometerKm) : null;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              _isEditing ? 'Yakıt Kaydını Düzenle' : 'Yakıt & Kadran Kaydı',
            ),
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
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // 1. KADRAN VEYA FİŞ GÖRÜNTÜSÜ & OCR
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Row(
                          children: <Widget>[
                            Icon(
                              Icons.document_scanner_outlined,
                              size: 19,
                              color: AppColors.fuelAmber,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Kadran veya Yakıt Fişi Okuyucu (OCR)',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Kadran ekran görüntüsü veya akaryakıt fişi yükleyin; kilometre, litre ve tutar otomatik algılanır ya da aşağıdan elle girilir.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.inkSecondary,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _isScanningOcr
                                    ? null
                                    : () => _pickOdometerOrReceiptImage(
                                          ImageSource.camera,
                                          minExpectedKm,
                                        ),
                                icon: const Icon(
                                  Icons.camera_alt_outlined,
                                  size: 18,
                                ),
                                label: const Text('Kamera'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _isScanningOcr
                                    ? null
                                    : () => _pickOdometerOrReceiptImage(
                                          ImageSource.gallery,
                                          minExpectedKm,
                                        ),
                                icon: const Icon(
                                  Icons.photo_library_outlined,
                                  size: 18,
                                ),
                                label: const Text('Galeri / Ekran'),
                              ),
                            ),
                          ],
                        ),
                        if (_isScanningOcr) ...<Widget>[
                          const SizedBox(height: 12),
                          const LinearProgressIndicator(),
                          const SizedBox(height: 6),
                          const Text(
                            'Görüntü üzerindeki kadran / fiş verileri okunuyor...',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.inkSecondary,
                            ),
                          ),
                        ],
                        if (_odometerImagePath != null &&
                            File(_odometerImagePath!).existsSync()) ...<Widget>[
                          const SizedBox(height: 12),
                          Stack(
                            children: <Widget>[
                              InkWell(
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => OdometerPhotoViewer(
                                        imagePath: _odometerImagePath!,
                                        odometerKm: typedKm ?? 0,
                                        recordedAt: _recordedAt,
                                      ),
                                    ),
                                  );
                                },
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(9),
                                  child: Image.file(
                                    File(_odometerImagePath!),
                                    height: 145,
                                    width: double.infinity,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 8,
                                right: 8,
                                child: Material(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(20),
                                  child: IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Görseli Kaldır',
                                    onPressed: () {
                                      setState(() {
                                        _odometerImagePath = null;
                                        _ocrCandidates =
                                            const <OdometerCandidate>[];
                                      });
                                    },
                                    icon: const Icon(
                                      Icons.close,
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (_imageCapturedAt != null &&
                            _recordedAt
                                    .difference(_imageCapturedAt!)
                                    .inHours >
                                48) ...<Widget>[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.dangerSoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: <Widget>[
                                const Icon(
                                  Icons.gpp_maybe_outlined,
                                  size: 18,
                                  color: AppColors.danger,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Suistimal Kontrolü: Yüklenen fotoğraf ${TrFormatters.dateTime(_imageCapturedAt!)} tarihinde çekilmiş (kayıt tarihinden eski).',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.danger,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (_ocrCandidates.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 10),
                          const Text(
                            'Okunan kadran önerileri (dokunarak seçin):',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: _ocrCandidates
                                .map(
                                  (OdometerCandidate c) => ActionChip(
                                    backgroundColor: AppColors.fuelAmberSoft,
                                    label: Text(
                                      TrFormatters.km(c.kilometer),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.fuelAmber,
                                        fontFeatures: AppTheme.tabularNums,
                                      ),
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        _kmCtrl.text =
                                            TrFormatters.integer(c.kilometer);
                                      });
                                    },
                                  ),
                                )
                                .toList(growable: false),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 2. KADRAN KİLOMETRESİ & CANLI FARK
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        TextFormField(
                          controller: _kmCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [TrIntegerInputFormatter()],
                          onChanged: (_) => setState(() {}),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            fontFeatures: AppTheme.tabularNums,
                          ),
                          validator: (String? v) =>
                              AppValidators.validateOdometerInput(
                            v,
                            previousKm: prev?.odometerKm,
                            nextKm: neighbors.next?.odometerKm,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Kadran Kilometresi',
                            hintText: 'Örn. 143.050',
                            suffixText: 'km',
                            prefixIcon: Icon(Icons.pin_outlined, size: 20),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _LiveKmComparisonBanner(
                          previousEntry: prev,
                          typedKm: typedKm,
                          liveDeltaKm: liveDeltaKm,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 3. ÇİFT YAKIT (LPG+BENZİN) SEÇİMİ + MİKTAR VE TUTAR
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        const Text(
                          'Alınan Yakıt ve Ödeme Bilgisi',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (widget.vehicle.fuelType.isDualFuel) ...<Widget>[
                          const SizedBox(height: 10),
                          SegmentedButton<String>(
                            segments: const <ButtonSegment<String>>[
                              ButtonSegment<String>(
                                value: 'lpg',
                                label: Text('LPG Dolumu'),
                                icon: Icon(Icons.propane_tank_outlined, size: 17),
                              ),
                              ButtonSegment<String>(
                                value: 'gasoline',
                                label: Text('Benzin Dolumu'),
                                icon: Icon(
                                  Icons.local_gas_station_outlined,
                                  size: 17,
                                ),
                              ),
                            ],
                            selected: <String>{_fuelSubType ?? 'lpg'},
                            onSelectionChanged: (Set<String> s) {
                              setState(() => _fuelSubType = s.first);
                            },
                          ),
                        ],
                        const SizedBox(height: 6),
                        const Text(
                          'Herhangi iki alanı girdiğinizde üçüncüsü otomatik hesaplanır.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(
                              child: TextFormField(
                                controller: _litersCtrl,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                inputFormatters: [
                                  TrDecimalInputFormatter(maxIntegerDigits: 4),
                                ],
                                onChanged: (_) =>
                                    _onTripleFieldEdited(_FuelField.liters),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: AppTheme.tabularNums,
                                ),
                                validator: AppValidators.validateLitersInput,
                                decoration: InputDecoration(
                                  labelText: 'Miktar ($unitSymbol)',
                                  hintText: '45,50',
                                  suffixText: unitSymbol,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextFormField(
                                controller: _unitPriceCtrl,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                inputFormatters: [
                                  TrDecimalInputFormatter(maxIntegerDigits: 4),
                                ],
                                onChanged: (_) =>
                                    _onTripleFieldEdited(_FuelField.unitPrice),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: AppTheme.tabularNums,
                                ),
                                validator: AppValidators.validateUnitPriceInput,
                                decoration: InputDecoration(
                                  labelText: 'Birim Fiyat',
                                  hintText: '46,90',
                                  suffixText: '₺/$unitSymbol',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _totalCostCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [
                            TrDecimalInputFormatter(maxIntegerDigits: 8),
                          ],
                          onChanged: (_) =>
                              _onTripleFieldEdited(_FuelField.totalCost),
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            fontFeatures: AppTheme.tabularNums,
                          ),
                          validator: AppValidators.validateTotalCostInput,
                          decoration: const InputDecoration(
                            labelText: 'Toplam Ödenen Tutar',
                            hintText: '2.133,95',
                            suffixText: '₺',
                            prefixIcon:
                                Icon(Icons.payments_outlined, size: 20),
                          ),
                        ),
                        if (liveDeltaKm != null &&
                            liveDeltaKm > 0 &&
                            typedLiters != null &&
                            typedLiters > 0) ...<Widget>[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceMuted,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: <Widget>[
                                Text(
                                  'Ort. Tüketim: ${TrFormatters.decimal((typedLiters / liveDeltaKm) * 100)} $unitSymbol/100 km',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                    fontFeatures: AppTheme.tabularNums,
                                  ),
                                ),
                                if (typedTotal != null && typedTotal > 0)
                                  Text(
                                    TrFormatters.costPerKm(
                                      typedTotal / liveDeltaKm,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.fuelAmber,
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

                // 4. DOLUM DURUMU, ŞOFÖR, TARİH VE NOTLAR
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _isFullTank,
                          activeThumbColor: AppColors.fuelAmber,
                          title: const Text(
                            'Depo Tam Dolduruldu',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: const Text(
                            'Kısmi alımlarda işaret kaldırılırsa sonraki tam depoda birleştirilir.',
                            style: TextStyle(fontSize: 12),
                          ),
                          onChanged: (bool v) => setState(() {
                            _isFullTank = v;
                            if (v) _isReserveLightOn = false;
                          }),
                        ),
                        if (!_isFullTank) ...<Widget>[
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _isReserveLightOn,
                            activeThumbColor: AppColors.fuelAmber,
                            title: const Text(
                              'Yakıt Işığı Yandığında Aldım (Yedek Depo)',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: const Text(
                              'Depoyu fullemeseniz bile iki ışık yanması arasında tüketimi %100 doğru hesaplar.',
                              style: TextStyle(fontSize: 12),
                            ),
                            onChanged: (bool v) =>
                                setState(() => _isReserveLightOn = v),
                          ),
                        ],
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _isUttsVerified,
                          activeThumbColor: AppColors.positive,
                          title: const Text(
                            'UTTS Doğrulanmış Ticari Gider Fişi (%20 KDV)',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: const Text(
                            'İşletme/şirket araçlarında KDV indirim raporuna dahil edilir.',
                            style: TextStyle(fontSize: 12),
                          ),
                          onChanged: (bool v) =>
                              setState(() => _isUttsVerified = v),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Sürüş Koşulu',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SegmentedButton<DrivingCondition>(
                          segments: DrivingCondition.values
                              .map(
                                (DrivingCondition c) =>
                                    ButtonSegment<DrivingCondition>(
                                  value: c,
                                  label: Text(c.label),
                                ),
                              )
                              .toList(growable: false),
                          selected: <DrivingCondition>{_drivingCondition},
                          onSelectionChanged: (Set<DrivingCondition> next) {
                            setState(() => _drivingCondition = next.first);
                          },
                        ),
                        const Divider(height: 18),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.calendar_today_outlined,
                            size: 20,
                          ),
                          title: const Text(
                            'Alım Tarihi ve Saati',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.inkSecondary,
                            ),
                          ),
                          subtitle: Text(
                            TrFormatters.dateTime(_recordedAt),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          trailing: TextButton(
                            onPressed: _pickDateTime,
                            child: const Text('Değiştir'),
                          ),
                        ),
                        if (fleetState.drivers.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String?>(
                            initialValue: _selectedDriverId,
                            decoration: const InputDecoration(
                              labelText: 'Yakıtı Alan Sürücü / Şoför',
                              prefixIcon: Icon(Icons.badge_outlined, size: 20),
                            ),
                            items: <DropdownMenuItem<String?>>[
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('Kendim (Şahsi Kullanım)'),
                              ),
                              ...fleetState.drivers.map(
                                (Driver d) => DropdownMenuItem<String?>(
                                  value: d.id,
                                  child: Text(d.fullName),
                                ),
                              ),
                            ],
                            onChanged: (String? v) =>
                                setState(() => _selectedDriverId = v),
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _stationCtrl,
                          textInputAction: TextInputAction.next,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'İstasyon (Opsiyonel)',
                            hintText: 'Örn. Opet Maslak',
                            prefixIcon: Icon(
                              Icons.local_gas_station_outlined,
                              size: 20,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _notesCtrl,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Not (Opsiyonel)',
                            hintText: 'Şehir dışı güzergah, fiş no vb.',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _isSubmitting
                      ? null
                      : () => _submit(fleetState.entries),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.fuelAmber,
                  ),
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_rounded),
                  label: Text(
                    _isEditing
                        ? 'Değişiklikleri Kaydet'
                        : 'Yakıt ve Kadran Kaydını Kaydet',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LiveKmComparisonBanner extends StatelessWidget {
  const _LiveKmComparisonBanner({
    required this.previousEntry,
    required this.typedKm,
    required this.liveDeltaKm,
  });

  final FuelEntry? previousEntry;
  final int? typedKm;
  final int? liveDeltaKm;

  @override
  Widget build(BuildContext context) {
    if (previousEntry == null) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Text(
          'Bu aracın ilk yakıt/kadran kaydı. Bundan sonraki alımlarda yapılan kilometre bu kayda göre hesaplanacaktır.',
          style: TextStyle(fontSize: 12.5, color: AppColors.inkSecondary),
        ),
      );
    }

    if (typedKm == null) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'Önceki kayıtlı kadran: ${TrFormatters.km(previousEntry!.odometerKm)} (${TrFormatters.shortDate(previousEntry!.recordedAt)})',
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.inkSecondary,
            fontFeatures: AppTheme.tabularNums,
          ),
        ),
      );
    }

    final int? delta = liveDeltaKm;
    if (delta == null || delta <= 0) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.dangerSoft,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'Önceki kadran ${TrFormatters.km(previousEntry!.odometerKm)} idi. Yeni kadran bundan büyük olmalıdır.',
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.danger,
            fontFeatures: AppTheme.tabularNums,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.positiveSoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(
            'Önceki: ${TrFormatters.km(previousEntry!.odometerKm)}',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.positive,
              fontWeight: FontWeight.w600,
              fontFeatures: AppTheme.tabularNums,
            ),
          ),
          Text(
            'Yapılan Yol: ${TrFormatters.km(delta, showPlusSign: true)}',
            style: const TextStyle(
              fontSize: 13.5,
              color: AppColors.positive,
              fontWeight: FontWeight.w800,
              fontFeatures: AppTheme.tabularNums,
            ),
          ),
        ],
      ),
    );
  }
}
