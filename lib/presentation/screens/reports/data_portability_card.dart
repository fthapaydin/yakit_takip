import 'dart:convert';
import 'dart:io' show FileSystemException;

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../data/services/auto_backup_store.dart';
import '../../../data/services/file_export.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/services/analytics_and_export_service.dart';
import '../../../domain/services/backup_codec.dart';
import '../../providers/auto_backup_provider.dart';
import '../../providers/backup_provider.dart';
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

  Future<void> _exportCsv() => _run(() async {
    final FleetState fleet = ref.read(fleetControllerProvider);
    final String csv = AnalyticsAndExportService.buildCsv(
      vehicle: widget.vehicle,
      analyzedEntries: fleet.analyzedEntries,
      expenses: fleet.expenses,
    );
    await FileExport.deliver(
      context,
      fileName: 'kontak_rapor_${safeFileStem(widget.vehicle.plate)}.csv',
      bytes: <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(csv)],
      mimeType: 'text/csv',
      subject: tr('Kontak yakıt ve masraf dökümü'),
    );
  });

  Future<void> _exportBackup() => _run(() async {
    final String json = await ref
        .read(fleetControllerProvider.notifier)
        .buildBackup();
    if (!mounted) return;
    final DateTime now = DateTime.now();
    final bool shared = await FileExport.deliver(
      context,
      fileName: 'kontak_yedek_${now.toIso8601String().substring(0, 10)}.json',
      bytes: utf8.encode(json),
      mimeType: 'application/json',
      subject: tr('Kontak araç yedeği'),
    );
    if (shared) await ref.read(lastBackupProvider.notifier).mark(now);
  });

  Future<String?> _pickTextFile({int megabytes = 5}) async {
    final PlatformFile? picked = await FilePicker.pickFile(
      dialogTitle: tr('Dosya seçin'),
    );
    if (picked == null) return null;
    final AppException tooLarge = AppException(
      tr('Dosya çok büyük (en fazla {0} MB).', <Object?>[megabytes]),
    );
    final int limit = megabytes * 1024 * 1024;
    final int? size = await picked.length();
    if (size != null && size > limit) throw tooLarge;
    final List<int> bytes = await picked.readAsBytes();
    if (bytes.length > limit) throw tooLarge;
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
    final String? text = await _pickTextFile(
      megabytes: BackupFile.maxMegabytes,
    );
    if (text == null) return;
    final ImportReport report = await ref
        .read(fleetControllerProvider.notifier)
        .restoreBackupJson(text);
    if (!mounted) return;
    _toast(report.summary);
  });

  Future<void> _restoreFound() => _run(() async {
    final ImportReport report = await ref
        .read(autoBackupProvider.notifier)
        .restore();
    _toast(report.summary);
  });

  @override
  Widget build(BuildContext context) {
    final FoundBackup? found = ref.watch(autoBackupProvider).value?.found;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_busy) const LinearProgressIndicator(),
        Section(
          title: tr('Dışarı aktar'),
          children: <Widget>[
            LedgerRow(
              icon: Icons.table_chart_outlined,
              label: tr('Excel tablosu'),
              onTap: _busy ? null : _exportCsv,
            ),
            LedgerRow(
              icon: Icons.save_alt,
              label: tr('Yedek dosyası'),
              note: tr('Tüm araçlar, fotoğraflar hariç'),
              onTap: _busy ? null : _exportBackup,
            ),
          ],
        ),
        Section(
          title: tr('İçeri aktar'),
          children: <Widget>[
            LedgerRow(
              icon: Icons.file_upload_outlined,
              label: tr('Fuelio, Drivvo veya Excel (CSV)'),
              onTap: _busy ? null : _importCsvFile,
            ),
            LedgerRow(
              icon: Icons.settings_backup_restore,
              label: tr('Kontak yedeği'),
              onTap: _busy ? null : _restoreBackup,
            ),
            if (found != null)
              LedgerRow(
                icon: Icons.phone_android,
                label: tr('Bu telefonda bulunan yedek'),
                note: tr('{0} araç, {1} kayıt', <Object?>[
                  found.vehicles,
                  found.records,
                ]),
                onTap: _busy ? null : _restoreFound,
              ),
            LedgerRow(
              icon: Icons.content_paste,
              label: tr('Metin yapıştır'),
              onTap: _busy ? null : _openPasteSheet,
            ),
          ],
        ),
      ],
    );
  }
}
