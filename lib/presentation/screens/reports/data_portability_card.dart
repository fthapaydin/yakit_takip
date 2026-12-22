import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/l10n/l10n.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/services/analytics_and_export_service.dart';
import '../../../domain/services/backup_codec.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/kontak_widgets.dart';

/// V10 — Dışa aktarma (paylaşım menüsüyle), dosyadan CSV içe aktarma
/// (Fuelio/Drivvo/genel) ve Kontak yedeğinden geri yükleme.
class DataPortabilitySection extends ConsumerStatefulWidget {
  const DataPortabilitySection({super.key, required this.vehicle});

  final Vehicle vehicle;

  @override
  ConsumerState<DataPortabilitySection> createState() =>
      _DataPortabilitySectionState();
}

class _DataPortabilitySectionState
    extends ConsumerState<DataPortabilitySection> {
  final TextEditingController _pasteCtrl = TextEditingController();
  bool _busy = false;

  static const int _maxFileBytes = 5 * 1024 * 1024;

  @override
  void dispose() {
    _pasteCtrl.dispose();
    super.dispose();
  }

  /// Dosya adında yalnızca güvenli karakterler (yol ayırıcı / "../" engellenir).
  static String safeFileStem(String plate) {
    final String cleaned = plate
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'arac' : cleaned;
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on AppException catch (e) {
      _toast(e.message);
    } on FileSystemException {
      _toast(tr('Dosya yazılamadı/okunamadı. Depolama alanını kontrol edin.'));
    } catch (_) {
      _toast(tr('İşlem tamamlanamadı. Tekrar deneyin.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Dosyayı önbellekteki geçici klasöre yazar (önceki dışa aktarımlar silinir)
  /// ve paylaşım menüsünü açar. Kalıcı kopya cihazda bırakılmaz.
  Future<void> _shareFile({
    required String fileName,
    required List<int> bytes,
    required String mimeType,
    required String subject,
  }) async {
    final Directory dir = Directory(
      p.join((await getTemporaryDirectory()).path, 'exports'),
    );
    if (dir.existsSync()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    final File file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    if (!mounted) return;
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(file.path, mimeType: mimeType)],
        subject: subject,
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Future<void> _exportCsv() => _run(() async {
    final FleetState fleet = ref.read(fleetControllerProvider);
    final String csv = AnalyticsAndExportService.buildCsv(
      vehicle: widget.vehicle,
      analyzedEntries: fleet.analyzedEntries,
      expenses: fleet.expenses,
    );
    await _shareFile(
      fileName: 'kontak_rapor_${safeFileStem(widget.vehicle.plate)}.csv',
      bytes: <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(csv)],
      mimeType: 'text/csv',
      subject: tr('Kontak yakıt ve masraf dökümü'),
    );
  });

  Future<void> _exportBackup() => _run(() async {
    final FleetState fleet = ref.read(fleetControllerProvider);
    final String json = AnalyticsAndExportService.buildFullBackupJson(
      vehicle: widget.vehicle,
      entries: fleet.entries,
      expenses: fleet.expenses,
      reminders: fleet.reminders,
    );
    await _shareFile(
      fileName: 'kontak_yedek_${safeFileStem(widget.vehicle.plate)}.json',
      bytes: utf8.encode(json),
      mimeType: 'application/json',
      subject: tr('Kontak araç yedeği'),
    );
  });

  Future<String?> _pickTextFile() async {
    final PlatformFile? picked = await FilePicker.pickFile(
      dialogTitle: tr('Dosya seçin'),
    );
    if (picked == null) return null;
    final int? size = await picked.length();
    if (size != null && size > _maxFileBytes) {
      throw AppException(tr('Dosya çok büyük (en fazla 5 MB).'));
    }
    final List<int> bytes = await picked.readAsBytes();
    if (bytes.length > _maxFileBytes) {
      throw AppException(tr('Dosya çok büyük (en fazla 5 MB).'));
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  Future<void> _importCsvText(String text) async {
    final ImportReport report = await ref
        .read(fleetControllerProvider.notifier)
        .importFuelCsv(text);
    if (!mounted) return;
    _toast(report.summary);
  }

  Future<void> _importCsvFile() => _run(() async {
    final String? text = await _pickTextFile();
    if (text == null) return;
    await _importCsvText(text);
  });

  Future<void> _openPasteSheet() async {
    final bool? go = await showKontakSheet<bool>(
      context,
      (BuildContext ctx) => SheetBody(
        title: tr('Metinden aktar'),
        submitLabel: tr('Aktar'),
        onSubmit: () => Navigator.of(ctx).pop(true),
        children: <Widget>[
          TextField(
            controller: _pasteCtrl,
            minLines: 5,
            maxLines: 8,
            decoration: InputDecoration(
              hintText: tr('Tarih;Km;Litre;Birim fiyat;Tutar;İstasyon'),
            ),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;
    await _run(() async {
      await _importCsvText(_pasteCtrl.text);
      _pasteCtrl.clear();
    });
  }

  Future<void> _restoreBackup() => _run(() async {
    final String? text = await _pickTextFile();
    if (text == null) return;
    final ImportReport report = await ref
        .read(fleetControllerProvider.notifier)
        .restoreBackupJson(text);
    if (!mounted) return;
    _toast(report.summary);
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_busy) const LinearProgressIndicator(),
        Section(
          title: tr('Dışarı aktar'),
          children: <Widget>[
            LedgerRow(
              label: tr('Excel tablosu'),
              onTap: _busy ? null : _exportCsv,
            ),
            LedgerRow(
              label: tr('Yedek dosyası'),
              onTap: _busy ? null : _exportBackup,
            ),
          ],
        ),
        Section(
          title: tr('İçeri aktar'),
          children: <Widget>[
            LedgerRow(
              label: tr('Fuelio, Drivvo veya Excel (CSV)'),
              onTap: _busy ? null : _importCsvFile,
            ),
            LedgerRow(
              label: tr('Kontak yedeği'),
              onTap: _busy ? null : _restoreBackup,
            ),
            LedgerRow(
              label: tr('Metin yapıştır'),
              onTap: _busy ? null : _openPasteSheet,
            ),
          ],
        ),
      ],
    );
  }
}
