import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/services/analytics_and_export_service.dart';
import '../../../domain/services/backup_codec.dart';
import '../../providers/fleet_provider.dart';

/// V10 — Dışa aktarma (paylaşım menüsüyle), dosyadan CSV içe aktarma
/// (Fuelio/Drivvo/genel) ve Kontak yedeğinden geri yükleme.
class DataPortabilityCard extends ConsumerStatefulWidget {
  const DataPortabilityCard({super.key, required this.vehicle});

  final Vehicle vehicle;

  @override
  ConsumerState<DataPortabilityCard> createState() =>
      _DataPortabilityCardState();
}

class _DataPortabilityCardState extends ConsumerState<DataPortabilityCard> {
  final TextEditingController _pasteCtrl = TextEditingController();
  bool _busy = false;
  String? _lastResult;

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
      _toast('Dosya yazılamadı/okunamadı. Depolama alanını kontrol edin.');
    } catch (_) {
      _toast('İşlem tamamlanamadı. Tekrar deneyin.');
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
    final String csv = AnalyticsAndExportService.buildTurkishCsv(
      vehicle: widget.vehicle,
      analyzedEntries: fleet.analyzedEntries,
      expenses: fleet.expenses,
    );
    await _shareFile(
      fileName: 'kontak_rapor_${safeFileStem(widget.vehicle.plate)}.csv',
      bytes: <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(csv)],
      mimeType: 'text/csv',
      subject: 'Kontak yakıt ve masraf dökümü',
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
      subject: 'Kontak araç yedeği',
    );
  });

  Future<String?> _pickTextFile() async {
    final PlatformFile? picked = await FilePicker.pickFile(
      dialogTitle: 'Dosya seçin',
    );
    if (picked == null) return null;
    final int? size = await picked.length();
    if (size != null && size > _maxFileBytes) {
      throw const AppException('Dosya çok büyük (en fazla 5 MB).');
    }
    final List<int> bytes = await picked.readAsBytes();
    if (bytes.length > _maxFileBytes) {
      throw const AppException('Dosya çok büyük (en fazla 5 MB).');
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  Future<void> _importCsvText(String text) async {
    final ImportReport report = await ref
        .read(fleetControllerProvider.notifier)
        .importFuelCsv(text);
    if (!mounted) return;
    setState(() => _lastResult = report.summary);
    _toast(report.summary);
  }

  Future<void> _importCsvFile() => _run(() async {
    final String? text = await _pickTextFile();
    if (text == null) return;
    await _importCsvText(text);
  });

  Future<void> _importPasted() => _run(() async {
    await _importCsvText(_pasteCtrl.text);
    _pasteCtrl.clear();
  });

  Future<void> _restoreBackup() => _run(() async {
    final String? text = await _pickTextFile();
    if (text == null) return;
    final ImportReport report = await ref
        .read(fleetControllerProvider.notifier)
        .restoreBackupJson(text);
    if (!mounted) return;
    setState(() => _lastResult = report.summary);
    _toast(report.summary);
  });

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final TextStyle titleStyle = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w800,
      color: t.ink,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('Dışa Aktar ve Paylaş', style: titleStyle),
                const SizedBox(height: 4),
                Text(
                  'Dosya paylaşım menüsüyle Drive, e-posta veya WhatsApp\'a '
                  'gönderilir; cihazda kalıcı kopya tutulmaz.',
                  style: TextStyle(fontSize: 12, color: t.subInk),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy ? null : _exportCsv,
                  icon: const Icon(Icons.table_view_outlined, size: 18),
                  label: const Text('Excel (CSV) Paylaş'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _exportBackup,
                  icon: const Icon(Icons.backup_outlined, size: 18),
                  label: const Text('Tam Yedek (JSON) Paylaş'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('Başka Uygulamadan Geçiş', style: titleStyle),
                const SizedBox(height: 4),
                Text(
                  'Fuelio, Drivvo veya Excel tablonuzdaki yakıt kayıtlarını '
                  'seçili araca aktarın. Aynı kilometredeki kayıtlar atlanır.',
                  style: TextStyle(fontSize: 12, color: t.subInk),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy ? null : _importCsvFile,
                  icon: const Icon(Icons.upload_file_outlined, size: 18),
                  label: const Text('CSV Dosyası Seç'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _restoreBackup,
                  icon: const Icon(Icons.settings_backup_restore, size: 18),
                  label: const Text('Kontak Yedeğinden Geri Yükle'),
                ),
                const SizedBox(height: 12),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    'Metin yapıştırarak aktar',
                    style: TextStyle(fontSize: 13, color: t.ink),
                  ),
                  children: <Widget>[
                    TextField(
                      controller: _pasteCtrl,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText:
                            'Tarih;KM;Litre;Birim Fiyat;Tutar;İstasyon\n'
                            '2026-12-01;142.300;45,00;46,50;2.092,50;Opet',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _busy ? null : _importPasted,
                        icon: const Icon(
                          Icons.file_download_outlined,
                          size: 18,
                        ),
                        label: const Text('Kayıtları Aktar'),
                      ),
                    ),
                  ],
                ),
                if (_busy) ...<Widget>[
                  const SizedBox(height: 8),
                  const LinearProgressIndicator(),
                ],
                if (_lastResult != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    _lastResult!,
                    style: TextStyle(fontSize: 12, color: t.positive),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
