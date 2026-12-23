import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/validators/input_limits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../core/formatters/tr_input_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/validators/app_validators.dart';
import '../../../data/services/odometer_ocr_service.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/fuel_entry.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/services/filled_stops.dart';
import '../../../domain/services/fuel_analysis_engine.dart';
import '../../../domain/services/odometer_ocr_parser.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/kontak_widgets.dart';
import '../../../data/services/photo_store.dart';
import '../../widgets/odometer_photo_viewer.dart';
import '../../widgets/record_photo.dart';
import '../../widgets/wide_layout.dart';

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

  /// İkincil alanlar (istasyon, sürücü, yol, UTTS, not) istendiğinde açılır.
  bool _showExtraFields = false;

  /// Fişten gelen değerler için kullanıcının bilmesi gereken durum.
  String? _receiptNote;

  /// Yabancı para birimi veya galon notu; tutar yazılırken de görünür kalır.
  String? _unitNote;

  /// Fotoğraftan yazılan km; kullanıcının elle yazdığı değer ezilmez.
  String? _kmFromPhoto;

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
      // Düzenlenen kayıtta dolu ikincil alan varsa gizli kalmasın
      _showExtraFields =
          (e.stationName ?? '').isNotEmpty ||
          (e.notes ?? '').isNotEmpty ||
          e.driverId != null ||
          e.isUttsVerified ||
          e.drivingCondition != DrivingCondition.mixed;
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

  @override
  void dispose() {
    _unsavedImages.forEach(PhotoStore.delete);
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

  SameStop _sameStop(List<FuelEntry> entries, int? km) => FilledStops(
    _vehicleScopedEntries(entries),
    excludeEntryId: widget.existingEntry?.id,
  ).at(km, _fuelSubType);

  void _onTripleFieldEdited(_FuelField edited) {
    if (_isAutoCalculating) return;
    _receiptNote = null;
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

  /// Fişteki birimler kayıttan farklıysa ne yapıldığı.
  String? _describeUnits(ReceiptFuelSuggestion rec) {
    final ReceiptCurrency? currency = rec.foreignCurrency;
    final List<String> notes = <String>[
      if (rec.gallons != null)
        tr('{0} galon litreye çevrildi.', <Object?>[
          TrFormatters.decimal(rec.gallons!),
        ]),
      if (currency != null)
        rec.totalCost == null
            ? tr('Fiş {0} ile kesilmiş, ₺ tutarını girin.', <Object?>[
                currency.symbol,
              ])
            : tr('Fişte {0}{1} yazıyor, ₺ tutarını girin.', <Object?>[
                currency.symbol,
                TrFormatters.decimal(rec.totalCost!),
              ]),
    ];
    return notes.isEmpty ? null : notes.join(' ');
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
        if (outcome.savedImagePath != null) {
          _unsavedImages.add(outcome.savedImagePath!);
        }
        _odometerImagePath = outcome.savedImagePath;
        _imageCapturedAt = outcome.imageCapturedAt;
        _ocrCandidates = outcome.candidates;
        final ReceiptCurrency? foreign = rec.foreignCurrency;
        _unitNote = _describeUnits(rec);
        _receiptNote = rec.isInconsistent
            ? tr(
                'Litre, fiyat ve tutar birbirini tutmuyor. Fişle karşılaştırın.',
              )
            : rec.wasTotalComputedByMultiplication && foreign == null
            ? tr('Tutar fişte okunamadı, hesaplandı.')
            : null;

        final OdometerCandidate? best = outcome.candidates.firstOrNull;
        if (best != null &&
            best.isReliable &&
            (_kmCtrl.text.trim().isEmpty || _kmCtrl.text == _kmFromPhoto)) {
          _kmFromPhoto = TrFormatters.integer(best.kilometer);
          _kmCtrl.text = _kmFromPhoto!;
        }
        if (rec.liters != null) {
          _litersCtrl.text = TrFormatters.decimal(rec.liters!);
        }
        if (foreign != null) {
          // Kayıtlar ₺'dir: yabancı tutar yazılmaz, eski fişin tutarı da kalmaz
          _unitPriceCtrl.clear();
          _totalCostCtrl.clear();
          _isTotalLocked = false;
          _recentEditedFields
            ..clear()
            ..add(_FuelField.liters);
        }
        if (rec.unitPrice != null && foreign == null) {
          _unitPriceCtrl.text = TrFormatters.decimal(rec.unitPrice!);
        }
        if (rec.totalCost != null && foreign == null) {
          _totalCostCtrl.text = TrFormatters.decimal(rec.totalCost!);
          // İndirim gibi nedenlerle çarpımdan farklıysa fişteki tutar korunur
          _isTotalLocked =
              rec.liters != null &&
              rec.unitPrice != null &&
              (rec.liters! * rec.unitPrice! - rec.totalCost!).abs() < 0.01;
          _recentEditedFields
            ..clear()
            ..add(_FuelField.totalCost);
        }

        if (rec.stationBrand != null && _stationCtrl.text.trim().isEmpty) {
          _stationCtrl.text = rec.stationBrand!;
        }
        if (rec.isInvoice && foreign == null) {
          _isUttsVerified = true;
        }
      });
      final bool nothingRead =
          !rec.hasAny && !outcome.candidates.any((c) => c.isReliable);
      if (!nothingRead && outcome.savedImagePath == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Fotoğraftaki kişisel bilgiler gizlenemedi, fotoğraf saklanmadı.',
              ),
            ),
          ),
        );
      }
      if (nothingRead) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('Fotoğraftan değer okunamadı, elle girin.')),
          ),
        );
      }
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tr('Fotoğraf okunamadı.'))));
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
          title: Text(tr('Bu değerler doğru mu?')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: warnings
                .map(
                  (String w) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(w, style: const TextStyle(height: 1.4)),
                  ),
                )
                .toList(growable: false),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(tr('Düzelt')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(tr('Doğru, kaydet')),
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
          sameStop: _sameStop(currentEntries, km),
          initialKm: widget.vehicle.initialKm,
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
      if (previous != null && previous != saved) PhotoStore.delete(previous);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Kaydedilemedi, tekrar deneyin.'))),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final FleetState fleet = ref.watch(fleetControllerProvider);
    final KontakTokens t = KontakTokens.of(context);
    final ChronologicalNeighbors neighbors = _neighbors(fleet.entries);
    final FuelEntry? prev = neighbors.previous;
    final int minExpectedKm = prev?.odometerKm ?? widget.vehicle.initialKm;
    final String unit = widget.vehicle.fuelType.unitSymbol;
    final int? typedKm = TrFormatters.parseInteger(_kmCtrl.text);
    final int? delta = (prev != null && typedKm != null)
        ? typedKm - prev.odometerKm
        : null;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(_isEditing ? tr('Kaydı düzenle') : tr('Yakıt ekle')),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: kPageInset),
            child: Center(child: PlateBadge(widget.vehicle.plate)),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          // Klavye açıkken düğme alanların üstüne binmesin diye yerinde kalır
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: BusyButton(
            label: _isEditing ? tr('Güncelle') : tr('Kaydet'),
            busy: _isSubmitting,
            onPressed: () => _submit(fleet.entries),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: _photoButton(
                      tr('Fişi çek'),
                      ImageSource.camera,
                      minExpectedKm,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _photoButton(
                      tr('Galeriden al'),
                      ImageSource.gallery,
                      minExpectedKm,
                    ),
                  ),
                ],
              ),
              if (_isScanningOcr)
                Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: LinearProgressIndicator(
                    semanticsLabel: tr('Fotoğraf okunuyor'),
                  ),
                ),
              if (PhotoStore.exists(_odometerImagePath)) _photoPreview(typedKm),
              if (_imageCapturedAt != null &&
                  _recordedAt.difference(_imageCapturedAt!).inHours > 48)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: NoticeBar(
                    tr('Fotoğraf eski: {0}', <Object?>[
                      TrFormatters.shortDate(_imageCapturedAt!),
                    ]),
                    level: NoticeLevel.warning,
                  ),
                ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _kmCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [TrIntegerInputFormatter()],
                onChanged: (_) => setState(() {}),
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.5,
                  fontFeatures: AppTheme.tabularNums,
                ),
                validator: (String? v) => AppValidators.validateOdometerInput(
                  v,
                  previousKm: prev?.odometerKm,
                  nextKm: neighbors.next?.odometerKm,
                  sameStop: _sameStop(
                    fleet.entries,
                    TrFormatters.parseInteger(v),
                  ),
                ),
                decoration: InputDecoration(
                  labelText: tr('Sayaç'),
                  suffixText: 'km',
                ),
              ),
              if (prev != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                  child: Text(
                    (delta != null && delta > 0)
                        ? tr('{0} yol', <Object?>[TrFormatters.km(delta)])
                        : tr('Önceki {0}', <Object?>[
                            TrFormatters.km(prev.odometerKm),
                          ]),
                    style: TextStyle(
                      fontSize: 13.5,
                      color: (delta != null && delta > 0)
                          ? t.positive
                          : t.subInk,
                      fontFeatures: AppTheme.tabularNums,
                    ),
                  ),
                ),
              if (_ocrCandidates.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: KontakModeChips<int?>(
                    selected: typedKm,
                    onChanged: (int? km) => setState(
                      () => _kmCtrl.text = TrFormatters.integer(km!),
                    ),
                    options: <KontakTabOption<int?>>[
                      for (final OdometerCandidate c in _ocrCandidates)
                        KontakTabOption<int?>(
                          value: c.kilometer,
                          label: TrFormatters.km(c.kilometer),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              if (widget.vehicle.fuelType.isDualFuel) ...<Widget>[
                KontakTrackTabs<String>(
                  selected: _fuelSubType ?? 'lpg',
                  onChanged: (String v) => setState(() => _fuelSubType = v),
                  options: <KontakTabOption<String>>[
                    KontakTabOption<String>(value: 'lpg', label: 'LPG'),
                    KontakTabOption<String>(
                      value: 'gasoline',
                      label: tr('Benzin'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: _decimalField(
                      controller: _litersCtrl,
                      field: _FuelField.liters,
                      label: tr('Miktar'),
                      suffix: unit,
                      validator: AppValidators.validateLitersInput,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _decimalField(
                      controller: _unitPriceCtrl,
                      field: _FuelField.unitPrice,
                      label: tr('Birim fiyat'),
                      suffix: '₺/$unit',
                      validator: AppValidators.validateUnitPriceInput,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _decimalField(
                controller: _totalCostCtrl,
                field: _FuelField.totalCost,
                label: tr('Tutar'),
                suffix: '₺',
                maxDigits: 8,
                readOnly: _isTotalLocked,
                validator: AppValidators.validateTotalCostInput,
                suffixIcon: IconButton(
                  tooltip: _isTotalLocked
                      ? tr('Tutarı elle gir')
                      : tr('Otomatik hesapla'),
                  onPressed: () {
                    setState(() => _isTotalLocked = !_isTotalLocked);
                    if (_isTotalLocked) _onTripleFieldEdited(_FuelField.liters);
                  },
                  icon: Icon(
                    _isTotalLocked ? Icons.lock_outline : Icons.lock_open,
                    size: 19,
                    color: t.subInk,
                  ),
                ),
              ),
              for (final String note in <String>[?_unitNote, ?_receiptNote])
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                  child: Text(
                    note,
                    style: TextStyle(fontSize: 13.5, color: t.warning),
                  ),
                ),
              _liveConsumption(prev, delta, unit, t),
              const SizedBox(height: 12),
              KontakTrackTabs<bool>(
                selected: _isFullTank,
                onChanged: (bool full) => setState(() {
                  _isFullTank = full;
                  if (full) _isReserveLightOn = false;
                }),
                options: <KontakTabOption<bool>>[
                  KontakTabOption<bool>(value: true, label: tr('Depo doldu')),
                  KontakTabOption<bool>(value: false, label: tr('Kısmi')),
                ],
              ),
              if (!_isFullTank)
                SwitchRow(
                  label: tr('Yakıt ışığı yanıyordu'),
                  inset: 0,
                  value: _isReserveLightOn,
                  onChanged: (bool v) => setState(() => _isReserveLightOn = v),
                ),
              const SizedBox(height: 12),
              PickerField(
                label: tr('Tarih'),
                value: TrFormatters.dateTime(_recordedAt)
                    .replaceAll(' • ', ', '),
                onTap: _pickDateTime,
              ),
              if (_showExtraFields)
                ..._extraFields(fleet)
              else
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => _showExtraFields = true),
                    child: Text(tr('İstasyon, sürücü, not…')),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _decimalField({
    required TextEditingController controller,
    required _FuelField field,
    required String label,
    required String suffix,
    required String? Function(String?) validator,
    int maxDigits = 4,
    bool readOnly = false,
    Widget? suffixIcon,
  }) => TextFormField(
    controller: controller,
    readOnly: readOnly,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [TrDecimalInputFormatter(maxIntegerDigits: maxDigits)],
    onChanged: (_) => _onTripleFieldEdited(field),
    style: const TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.w600,
      fontFeatures: AppTheme.tabularNums,
    ),
    validator: validator,
    decoration: InputDecoration(
      labelText: label,
      suffixText: suffix,
      suffixIcon: suffixIcon,
    ),
  );

  /// İki tam dolum arasındaysa tüketimi canlı gösterir. Kısmi dolumda
  /// litre / yol oranı gerçek tüketimi vermediği için gösterilmez.
  Widget _liveConsumption(
    FuelEntry? prev,
    int? delta,
    String unit,
    KontakTokens t,
  ) {
    final double? liters = TrFormatters.parseDecimal(_litersCtrl.text);
    final double? total = TrFormatters.parseDecimal(_totalCostCtrl.text);
    if (prev == null ||
        !prev.isFullTank ||
        !_isFullTank ||
        delta == null ||
        delta <= 0 ||
        liters == null ||
        liters <= 0) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      child: Text(
        <String>[
          TrFormatters.per100(liters / delta * 100, unit: unit),
          if (total != null && total > 0) TrFormatters.costPerKm(total / delta),
        ].join(', '),
        style: TextStyle(
          fontSize: 13.5,
          color: t.subInk,
          fontFeatures: AppTheme.tabularNums,
        ),
      ),
    );
  }

  List<Widget> _extraFields(FleetState fleet) => <Widget>[
    const SizedBox(height: 12),
    TextFormField(
      controller: _stationCtrl,
      inputFormatters: limitTo(InputLimits.station),
      textInputAction: TextInputAction.next,
      textCapitalization: TextCapitalization.words,
      decoration: InputDecoration(labelText: tr('İstasyon')),
    ),
    if (fleet.drivers.isNotEmpty) ...<Widget>[
      const SizedBox(height: 12),
      DropdownButtonFormField<String?>(
        // Silinmiş şoför kimliği listede yoksa assertion çökmesini önle
        initialValue: fleet.drivers.any((Driver d) => d.id == _selectedDriverId)
            ? _selectedDriverId
            : null,
        decoration: InputDecoration(labelText: tr('Sürücü')),
        items: <DropdownMenuItem<String?>>[
          DropdownMenuItem<String?>(value: null, child: Text(tr('Kendim'))),
          for (final Driver d in fleet.drivers)
            DropdownMenuItem<String?>(value: d.id, child: Text(d.fullName)),
        ],
        onChanged: (String? v) => setState(() => _selectedDriverId = v),
      ),
    ],
    const SizedBox(height: 12),
    KontakTrackTabs<DrivingCondition>(
      selected: _drivingCondition,
      onChanged: (DrivingCondition c) => setState(() => _drivingCondition = c),
      options: <KontakTabOption<DrivingCondition>>[
        for (final DrivingCondition c in DrivingCondition.values)
          KontakTabOption<DrivingCondition>(value: c, label: c.label),
      ],
    ),
    SwitchRow(
      label: tr('UTTS veya faturalı'),
      inset: 0,
      value: _isUttsVerified,
      onChanged: (bool v) => setState(() => _isUttsVerified = v),
    ),
    TextFormField(
      controller: _notesCtrl,
      inputFormatters: limitTo(InputLimits.notes),
      decoration: InputDecoration(labelText: tr('Not')),
    ),
  ];

  Widget _photoButton(String label, ImageSource source, int minExpectedKm) =>
      OutlinedButton(
        onPressed: _isScanningOcr
            ? null
            : () => _pickOdometerOrReceiptImage(source, minExpectedKm),
        child: Text(label),
      );

  Widget _photoPreview(int? typedKm) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Stack(
      children: <Widget>[
        InkWell(
          onTap: () => openPage<void>(
            context,
            OdometerPhotoViewer(
              imagePath: _odometerImagePath!,
              odometerKm: typedKm,
              recordedAt: _recordedAt,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.radius),
            child: RecordPhoto(
              _odometerImagePath!,
              height: 130,
              cacheWidth: 640,
              semanticLabel: tr('Seçilen fotoğraf, kişisel bilgiler maskeli'),
            ),
          ),
        ),
        Positioned(
          top: 6,
          right: 6,
          child: IconButton.filled(
            tooltip: tr('Fotoğrafı kaldır'),
            style: IconButton.styleFrom(
              backgroundColor: Colors.black54,
              foregroundColor: Colors.white,
            ),
            onPressed: () => setState(() {
              _odometerImagePath = null;
              _imageCapturedAt = null;
              _ocrCandidates = const <OdometerCandidate>[];
              _receiptNote = null;
              _unitNote = null;
            }),
            icon: const Icon(Icons.close, size: 18),
          ),
        ),
      ],
    ),
  );
}
