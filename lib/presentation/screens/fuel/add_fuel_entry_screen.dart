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
import '../../widgets/kontak_widgets.dart';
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

  /// Varsayılan olarak Toplam Tutar alanı Litre × Birim Fiyat çarpımıyla otomatik ve kilitli çalışır.
  bool _isTotalLocked = true;

  /// Diğer ikincil alanlar (istasyon, sürücü, dolum tipi, sürüş koşulu, not) varsayılan olarak kapalıdır.
  bool _showExtraFields = false;

  bool _wasDamagedReceiptMultiplied = false;
  int _redactedSensitiveBlocks = 0;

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
      // Fişteki toplam (indirim/kampanya) Litre × Fiyat'tan farklıysa kilidi aç:
      // "Güncelle" kullanıcının girdiği tutarı sessizce yeniden hesaplamasın.
      _isTotalLocked = (e.totalCost - e.liters * e.pricePerLiter).abs() < 0.01;
    } else {
      _recordedAt = DateTime.now();
      if (widget.vehicle.fuelType.isDualFuel) {
        _fuelSubType = 'lpg';
      }
    }
  }

  /// Bu ekranda çekilip henüz bir kayda bağlanmamış maskelenmiş fotoğraflar.
  /// Kaydedilmeden çıkılırsa veya fotoğraf değiştirilirse cihazdan silinir.
  final Set<String> _unsavedImages = <String>{};

  static void _deleteQuietly(String path) {
    try {
      final File f = File(path);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {
      // Silinemeyen geçici dosya akışı bozmaz
    }
  }

  @override
  void dispose() {
    _unsavedImages.forEach(_deleteQuietly);
    _kmCtrl.dispose();
    _litersCtrl.dispose();
    _unitPriceCtrl.dispose();
    _totalCostCtrl.dispose();
    _stationCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  List<FuelEntry> _vehicleScopedEntries(List<FuelEntry> entries) {
    return entries
        .where((FuelEntry e) => e.vehicleId == widget.vehicle.id)
        .toList(growable: false);
  }

  ChronologicalNeighbors _neighbors(List<FuelEntry> entries) {
    return FuelAnalysisEngine.findNeighbors(
      _vehicleScopedEntries(entries),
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
      // Kilitli modda Litre ve Birim Fiyat girildiğinde daima Litre × Birim Fiyat çarpımı uygulanır
      if (_isTotalLocked) {
        if (liters != null && liters > 0 && price != null && price > 0) {
          _totalCostCtrl.text = TrFormatters.decimal(liters * price);
        } else if (edited != _FuelField.totalCost) {
          _totalCostCtrl.text = '';
        }
      } else if (_recentEditedFields.contains(_FuelField.liters) &&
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
      if (outcome.savedImagePath == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Fotoğraf gizlilik için maskelenemediği için saklanmadı. '
              'Okunan değerler forma aktarıldı.',
            ),
          ),
        );
      }

      final ReceiptFuelSuggestion rec = outcome.receiptSuggestion;
      setState(() {
        if (outcome.savedImagePath != null) {
          _unsavedImages.add(outcome.savedImagePath!);
        }
        _odometerImagePath = outcome.savedImagePath;
        _imageCapturedAt = outcome.imageCapturedAt;
        _ocrCandidates = outcome.candidates;
        _redactedSensitiveBlocks = outcome.redactedSensitiveBlocks;
        _wasDamagedReceiptMultiplied = rec.wasTotalComputedByMultiplication;

        if (outcome.candidates.isNotEmpty &&
            (_kmCtrl.text.trim().isEmpty || !_isEditing)) {
          _kmCtrl.text = TrFormatters.integer(
            outcome.candidates.first.kilometer,
          );
        }
        if (rec.liters != null) {
          _litersCtrl.text = TrFormatters.decimal(rec.liters!);
        }
        if (rec.unitPrice != null) {
          _unitPriceCtrl.text = TrFormatters.decimal(rec.unitPrice!);
        }
        if (rec.liters != null && rec.unitPrice != null) {
          _totalCostCtrl.text = TrFormatters.decimal(
            rec.liters! * rec.unitPrice!,
          );
          _isTotalLocked = true;
        } else if (rec.totalCost != null &&
            _totalCostCtrl.text.trim().isEmpty) {
          _totalCostCtrl.text = TrFormatters.decimal(rec.totalCost!);
        }

        if (rec.stationBrand != null && _stationCtrl.text.trim().isEmpty) {
          _stationCtrl.text = rec.stationBrand!;
        }
        if (rec.isInvoice) {
          _isUttsVerified = true;
        }
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Görsel okunamadı, elle giriniz.')),
      );
    } finally {
      if (mounted) setState(() => _isScanningOcr = false);
    }
  }

  Future<void> _pickDateTime() async {
    final DateTime? date = await showDatePicker(
      context: context,
      initialDate: _recordedAt.isAfter(DateTime.now())
          ? DateTime.now()
          : _recordedAt,
      // Eski kayıtlar düzenlenebilsin (2015 öncesi tarih açılışta hata veriyordu)
      firstDate: DateTime(1990),
      lastDate: DateTime.now(),
    );
    if (date == null || !mounted) return;

    final TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_recordedAt),
    );
    if (!mounted) return;

    setState(() {
      final DateTime picked = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? _recordedAt.hour,
        time?.minute ?? _recordedAt.minute,
      );
      // Gelecek saat seçilemez (aynı gün ileri saat dahil)
      _recordedAt = picked.isAfter(DateTime.now()) ? DateTime.now() : picked;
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
              child: const Text('Onayla'),
            ),
          ],
        );
      },
    );
    return confirmed ?? false;
  }

  Future<void> _submit(List<FuelEntry> currentEntries) async {
    FocusScope.of(context).unfocus();

    // Kaydetmeden önce Litre × Birim Fiyat çarpım tutarlılığını kesinleştir
    final double? preLiters = TrFormatters.parseDecimal(_litersCtrl.text);
    final double? prePrice = TrFormatters.parseDecimal(_unitPriceCtrl.text);
    if (_isTotalLocked &&
        preLiters != null &&
        preLiters > 0 &&
        prePrice != null &&
        prePrice > 0) {
      _totalCostCtrl.text = TrFormatters.decimal(preLiters * prePrice);
    }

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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(validation.hardErrors.first)));
      return;
    }

    if (validation.requiresConfirmation) {
      final bool proceed = await _confirmWarnings(validation.softWarnings);
      if (!proceed || !mounted) return;
    }

    setState(() => _isSubmitting = true);
    try {
      if (_isEditing) {
        await ref
            .read(fleetControllerProvider.notifier)
            .updateFuelEntry(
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
              fuelSubType: widget.vehicle.fuelType.isDualFuel
                  ? _fuelSubType
                  : null,
              driverId: _selectedDriverId,
              stationName: _stationCtrl.text,
              notes: _notesCtrl.text,
              odometerImagePath: _odometerImagePath,
            );
      } else {
        await ref
            .read(fleetControllerProvider.notifier)
            .addFuelEntry(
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
              fuelSubType: widget.vehicle.fuelType.isDualFuel
                  ? _fuelSubType
                  : null,
              driverId: _selectedDriverId,
              stationName: _stationCtrl.text,
              notes: _notesCtrl.text,
              odometerImagePath: _odometerImagePath,
            );
      }
      // Kayda bağlanan fotoğraf korunur; düzenlemede değiştirilen eski
      // fotoğraf artık hiçbir kayda ait olmadığından silinir.
      final String? saved = _odometerImagePath;
      if (saved != null) _unsavedImages.remove(saved);
      final String? previous = widget.existingEntry?.odometerImagePath;
      if (previous != null && previous != saved) _deleteQuietly(previous);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kayıt kaydedilemedi. Lütfen tekrar deneyiniz.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final FleetState fleetState = ref.watch(fleetControllerProvider);
    final KontakTokens t = KontakTokens.of(context);
    final ChronologicalNeighbors neighbors = _neighbors(fleetState.entries);
    final FuelEntry? prev = neighbors.previous;
    final int minExpectedKm = prev?.odometerKm ?? widget.vehicle.initialKm;
    final String unitSymbol = widget.vehicle.fuelType.unitSymbol;

    final int? typedKm = TrFormatters.parseInteger(_kmCtrl.text);
    final double? typedLiters = TrFormatters.parseDecimal(_litersCtrl.text);
    final double? typedTotal = TrFormatters.parseDecimal(_totalCostCtrl.text);

    final int? liveDeltaKm = (prev != null && typedKm != null)
        ? (typedKm - prev.odometerKm)
        : null;

    final String extraSummary = <String>[
      _isFullTank ? 'Tam Depo' : 'Kısmi',
      if (_stationCtrl.text.trim().isNotEmpty) _stationCtrl.text.trim(),
      if (_isUttsVerified) 'UTTS',
    ].join(' • ');

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(_isEditing ? 'Kaydı Düzenle' : 'Yakıt Ekle'),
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
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // 1. FİŞ / FATURA / KADRAN TARAMA + KİLOMETRE & ARADAKİ MESAFE
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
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
                                  Icons.document_scanner_outlined,
                                  size: 18,
                                ),
                                label: const Text('Fiş / Fatura Tara'),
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
                                label: const Text('Galeriden Seç'),
                              ),
                            ),
                          ],
                        ),
                        if (_isScanningOcr) ...<Widget>[
                          const SizedBox(height: 10),
                          const LinearProgressIndicator(),
                        ],
                        if (_odometerImagePath != null &&
                            File(_odometerImagePath!).existsSync()) ...<Widget>[
                          const SizedBox(height: 10),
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
                                    height: 138,
                                    width: double.infinity,
                                    cacheWidth: 640,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 8,
                                bottom: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.72),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      const Icon(
                                        Icons.shield_outlined,
                                        size: 13,
                                        color: AppColors.fuelAmber,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        _redactedSensitiveBlocks > 0
                                            ? 'Dış alan + $_redactedSensitiveBlocks satır blurlu'
                                            : 'Fiş dışı alan blurlu & maskeli',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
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
                                    tooltip: 'Fotoğrafı kaldır',
                                    constraints: const BoxConstraints(
                                      minWidth: 48,
                                      minHeight: 48,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        _odometerImagePath = null;
                                        _ocrCandidates =
                                            const <OdometerCandidate>[];
                                        _redactedSensitiveBlocks = 0;
                                        _wasDamagedReceiptMultiplied = false;
                                      });
                                    },
                                    icon: const Icon(
                                      Icons.close,
                                      size: 17,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (_imageCapturedAt != null &&
                            _recordedAt.difference(_imageCapturedAt!).inHours >
                                48) ...<Widget>[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: t.dangerBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Görsel tarihi eski: ${TrFormatters.dateTime(_imageCapturedAt!)}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: t.danger,
                              ),
                            ),
                          ),
                        ],
                        if (_ocrCandidates.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: _ocrCandidates
                                .map(
                                  (OdometerCandidate c) => ActionChip(
                                    backgroundColor: t.accentBg,
                                    label: Text(
                                      TrFormatters.km(c.kilometer),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: t.accent,
                                        fontFeatures: AppTheme.tabularNums,
                                      ),
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        _kmCtrl.text = TrFormatters.integer(
                                          c.kilometer,
                                        );
                                      });
                                    },
                                  ),
                                )
                                .toList(growable: false),
                          ),
                        ],
                        const SizedBox(height: 12),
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
                            hintText: '143.050',
                            suffixText: 'km',
                            prefixIcon: Icon(Icons.speed_outlined, size: 20),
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
                const SizedBox(height: 12),

                // 2. LİTRE × BİRİM FİYAT -> OTOMATİK KİLİTLİ TOPLAM TUTAR
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (widget.vehicle.fuelType.isDualFuel) ...<Widget>[
                          KontakTrackTabs<String>(
                            selected: _fuelSubType ?? 'lpg',
                            onChanged: (String v) =>
                                setState(() => _fuelSubType = v),
                            options: const <KontakTabOption<String>>[
                              KontakTabOption<String>(
                                value: 'lpg',
                                label: 'LPG',
                              ),
                              KontakTabOption<String>(
                                value: 'gasoline',
                                label: 'Benzin',
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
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
                                  labelText: 'Alınan Miktar',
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
                                  labelText: 'Litre Fiyatı',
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
                          readOnly: _isTotalLocked,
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
                          decoration: InputDecoration(
                            labelText: _isTotalLocked
                                ? 'Toplam Tutar (Litre × Fiyat)'
                                : 'Toplam Tutar',
                            hintText: '2.133,95',
                            suffixText: '₺',
                            prefixIcon: const Icon(
                              Icons.calculate_outlined,
                              size: 20,
                            ),
                            suffixIcon: IconButton(
                              tooltip: _isTotalLocked
                                  ? 'Elle tutar girişini aç'
                                  : 'Otomatik çarpıma kilitle',
                              onPressed: () {
                                setState(() {
                                  _isTotalLocked = !_isTotalLocked;
                                });
                                if (_isTotalLocked) {
                                  _onTripleFieldEdited(_FuelField.liters);
                                }
                              },
                              icon: Icon(
                                _isTotalLocked
                                    ? Icons.lock_outline
                                    : Icons.lock_open_outlined,
                                size: 18,
                                color: _isTotalLocked ? t.accent : t.subInk,
                              ),
                            ),
                          ),
                        ),
                        if (_wasDamagedReceiptMultiplied) ...<Widget>[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: t.accentBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: <Widget>[
                                Icon(
                                  Icons.auto_fix_high_outlined,
                                  size: 15,
                                  color: t.accent,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    'Fiş tutarı Litre × Birim Fiyat çarpımıyla tamamlandı',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: t.accent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (liveDeltaKm != null &&
                            liveDeltaKm > 0 &&
                            typedLiters != null &&
                            typedLiters > 0) ...<Widget>[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: t.muted,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              spacing: 8,
                              children: <Widget>[
                                Text(
                                  '${TrFormatters.decimal((typedLiters / liveDeltaKm) * 100)} $unitSymbol/100 km',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: t.ink,
                                    fontFeatures: AppTheme.tabularNums,
                                  ),
                                ),
                                if (typedTotal != null && typedTotal > 0)
                                  Text(
                                    TrFormatters.costPerKm(
                                      typedTotal / liveDeltaKm,
                                    ),
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: t.accent,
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

                // 3. DİĞER ALANLAR — VARSAYILAN OLARAK KAPALI (EK DETAYLAR)
                Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(
                          () => _showExtraFields = !_showExtraFields,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 13,
                          ),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                Icons.tune_rounded,
                                size: 18,
                                color: t.subInk,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      'Ek Detaylar',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: t.ink,
                                      ),
                                    ),
                                    Text(
                                      extraSummary,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: t.subInk,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                _showExtraFields
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                color: t.subInk,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_showExtraFields)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(15, 0, 15, 15),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              const Divider(height: 12),
                              const SizedBox(height: 6),
                              KontakTrackTabs<bool>(
                                selected: _isFullTank,
                                onChanged: (bool full) => setState(() {
                                  _isFullTank = full;
                                  if (full) _isReserveLightOn = false;
                                }),
                                options: const <KontakTabOption<bool>>[
                                  KontakTabOption<bool>(
                                    value: true,
                                    label: 'Tam Depo',
                                  ),
                                  KontakTabOption<bool>(
                                    value: false,
                                    label: 'Kısmi Alım',
                                  ),
                                ],
                              ),
                              if (!_isFullTank) ...<Widget>[
                                const SizedBox(height: 6),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  value: _isReserveLightOn,
                                  activeThumbColor: t.accent,
                                  title: const Text(
                                    'Yakıt Işığı Yandığında Alındı',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  onChanged: (bool v) =>
                                      setState(() => _isReserveLightOn = v),
                                ),
                              ],
                              const SizedBox(height: 10),
                              KontakTrackTabs<DrivingCondition>(
                                selected: _drivingCondition,
                                onChanged: (DrivingCondition next) =>
                                    setState(() => _drivingCondition = next),
                                options: DrivingCondition.values
                                    .map(
                                      (DrivingCondition c) =>
                                          KontakTabOption<DrivingCondition>(
                                            value: c,
                                            label: c.label,
                                          ),
                                    )
                                    .toList(growable: false),
                              ),
                              const SizedBox(height: 6),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                value: _isUttsVerified,
                                activeThumbColor: t.positive,
                                title: const Text(
                                  'UTTS / Fatura (%20 KDV)',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                onChanged: (bool v) =>
                                    setState(() => _isUttsVerified = v),
                              ),
                              const Divider(height: 12),
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                leading: const Icon(
                                  Icons.calendar_today_outlined,
                                  size: 19,
                                ),
                                title: Text(
                                  TrFormatters.dateTime(_recordedAt),
                                  style: const TextStyle(
                                    fontSize: 13.5,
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
                                  // Silinmiş şoför kimliği listede yoksa assertion çökmesini önle
                                  initialValue:
                                      fleetState.drivers.any(
                                        (Driver d) => d.id == _selectedDriverId,
                                      )
                                      ? _selectedDriverId
                                      : null,
                                  decoration: const InputDecoration(
                                    labelText: 'Sürücü',
                                    prefixIcon: Icon(
                                      Icons.badge_outlined,
                                      size: 19,
                                    ),
                                  ),
                                  items: <DropdownMenuItem<String?>>[
                                    const DropdownMenuItem<String?>(
                                      value: null,
                                      child: Text('Kendim'),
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
                              const SizedBox(height: 10),
                              TextFormField(
                                controller: _stationCtrl,
                                onChanged: (_) => setState(() {}),
                                textInputAction: TextInputAction.next,
                                textCapitalization: TextCapitalization.words,
                                decoration: const InputDecoration(
                                  labelText: 'İstasyon',
                                  hintText: 'Opet, Shell, TP...',
                                  prefixIcon: Icon(
                                    Icons.local_gas_station_outlined,
                                    size: 19,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextFormField(
                                controller: _notesCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Not',
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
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
                  label: Text(_isEditing ? 'Güncelle' : 'Kaydet'),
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
    final KontakTokens t = KontakTokens.of(context);
    if (previousEntry == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: t.muted,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'İlk kadran referans kaydı',
          style: TextStyle(fontSize: 12, color: t.subInk),
        ),
      );
    }

    if (typedKm == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: t.muted,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'Son kadran: ${TrFormatters.km(previousEntry!.odometerKm)} (${TrFormatters.shortDate(previousEntry!.recordedAt)})',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: t.subInk,
            fontFeatures: AppTheme.tabularNums,
          ),
        ),
      );
    }

    final int? delta = liveDeltaKm;
    if (delta == null || delta <= 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: t.dangerBg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'Önceki kayıttan (${TrFormatters.km(previousEntry!.odometerKm)}) büyük olmalı',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: t.danger,
            fontFeatures: AppTheme.tabularNums,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: t.positiveBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(
            'Önceki: ${TrFormatters.km(previousEntry!.odometerKm)}',
            style: TextStyle(
              fontSize: 12,
              color: t.positive,
              fontWeight: FontWeight.w600,
              fontFeatures: AppTheme.tabularNums,
            ),
          ),
          Text(
            'Aradaki Mesafe: ${TrFormatters.km(delta, showPlusSign: true)}',
            style: TextStyle(
              fontSize: 13,
              color: t.positive,
              fontWeight: FontWeight.w800,
              fontFeatures: AppTheme.tabularNums,
            ),
          ),
        ],
      ),
    );
  }
}
