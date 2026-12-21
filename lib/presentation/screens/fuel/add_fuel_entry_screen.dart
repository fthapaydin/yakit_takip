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
  });

  final Vehicle vehicle;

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

  DateTime _recordedAt = DateTime.now();
  bool _isFullTank = true;
  String? _selectedDriverId;
  String? _odometerImagePath;
  List<OdometerCandidate> _ocrCandidates = const <OdometerCandidate>[];
  bool _isScanningOcr = false;
  bool _isSubmitting = false;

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
    return FuelAnalysisEngine.findNeighbors(entries, _recordedAt);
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

  Future<void> _pickOdometerImage(
    ImageSource source,
    int? minimumExpectedKm,
  ) async {
    setState(() => _isScanningOcr = true);
    try {
      final OdometerScanOutcome? outcome = await ref
          .read(odometerOcrServiceProvider)
          .pickAndScanOdometer(
            source: source,
            minimumExpectedKm: minimumExpectedKm,
          );
      if (!mounted || outcome == null) return;

      setState(() {
        _odometerImagePath = outcome.savedImagePath;
        _ocrCandidates = outcome.candidates;
        if (outcome.candidates.isNotEmpty) {
          _kmCtrl.text = TrFormatters.integer(
            outcome.candidates.first.kilometer,
          );
        }
      });

      if (outcome.candidates.isEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Görüntü eklendi. Kadran rakamı net okunamadı, kilometreyi aşağıdan elle girebilirsiniz.',
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Görsel seçilirken bir sorun oluştu, elle giriş yapabilirsiniz.'),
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
      await ref.read(fleetControllerProvider.notifier).addFuelEntry(
            vehicleId: widget.vehicle.id,
            odometerKm: km!,
            liters: liters!,
            pricePerLiter: price!,
            totalCost: total!,
            isFullTank: _isFullTank,
            recordedAt: _recordedAt,
            driverId: _selectedDriverId,
            stationName: _stationCtrl.text,
            notes: _notesCtrl.text,
            odometerImagePath: _odometerImagePath,
          );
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
            const Text('Yakıt & Kadran Kaydı'),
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
                // 1. KADRAN GÖRÜNTÜSÜ & OTOMATİK OCR OKUMA
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Row(
                          children: <Widget>[
                            Icon(
                              Icons.speed_outlined,
                              size: 19,
                              color: AppColors.slateDark,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Kadran Görüntüsü (Opsiyonel • Otomatik Okur)',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Kadran fotoğrafını çekin veya paylaşılan ekran görüntüsünü seçin. Kilometre otomatik okunur ya da aşağıdan elle girilebilir.',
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
                                    : () => _pickOdometerImage(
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
                                    : () => _pickOdometerImage(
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
                            'Kadran üzerindeki kilometre okunuyor...',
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
                        if (_ocrCandidates.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 10),
                          const Text(
                            'Görüntüden okunan kadran önerileri (dokunarak seçin):',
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

                // 2. KADRAN KİLOMETRESİ & CANLI FARK ŞERİDİ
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

                // 3. YAKIT MİKTARI VE TUTAR (ÜÇLÜ AKILLI HESAPLAMA)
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
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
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
                                decoration: const InputDecoration(
                                  labelText: 'Miktar (Litre)',
                                  hintText: '45,50',
                                  suffixText: 'L',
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
                                decoration: const InputDecoration(
                                  labelText: 'Litre Fiyatı',
                                  hintText: '46,90',
                                  suffixText: '₺/L',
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
                                  'Ort. Tüketim: ${TrFormatters.consumption((typedLiters / liveDeltaKm) * 100)}',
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
                          activeThumbColor: AppColors.slateDark,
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
                          onChanged: (bool v) =>
                              setState(() => _isFullTank = v),
                        ),
                        const Divider(height: 16),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.calendar_today_outlined,
                            size: 20,
                            color: AppColors.slateDark,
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
                              color: AppColors.ink,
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
                  label: const Text('Yakıt ve Kadran Kaydını Kaydet'),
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
          'Son kayıtlı kadran: ${TrFormatters.km(previousEntry!.odometerKm)} (${TrFormatters.shortDate(previousEntry!.recordedAt)})',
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
