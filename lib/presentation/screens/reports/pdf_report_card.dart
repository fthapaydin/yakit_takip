import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/formatters/tr_formatters.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/services/pdf_report_service.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/services/fleet_report_builder.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/kontak_widgets.dart';

final Provider<PdfReportService> pdfReportServiceProvider =
    Provider<PdfReportService>((Ref ref) => PdfReportService());

enum _PeriodChoice { thisMonth, lastMonth, yearToDate }

/// V8 — Tek tuşla muhasebe & filo PDF raporu (WhatsApp / E-posta / Drive paylaşımı).
class PdfReportCard extends ConsumerStatefulWidget {
  const PdfReportCard({super.key, required this.vehicleCount});

  final int vehicleCount;

  @override
  ConsumerState<PdfReportCard> createState() => _PdfReportCardState();
}

class _PdfReportCardState extends ConsumerState<PdfReportCard> {
  _PeriodChoice _period = _PeriodChoice.lastMonth;
  bool _allVehicles = true;
  bool _maskPlates = false;
  bool _includeLines = true;
  bool _busy = false;

  ReportPeriod _resolve(DateTime now) => switch (_period) {
    _PeriodChoice.thisMonth => ReportPeriod.thisMonth(now),
    _PeriodChoice.lastMonth => ReportPeriod.lastMonth(now),
    _PeriodChoice.yearToDate => ReportPeriod.yearToDate(now),
  };

  Future<void> _generateAndShare() async {
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final ReportPeriod period = _resolve(DateTime.now());
      final FleetReportData data = await ref
          .read(fleetControllerProvider.notifier)
          .buildReport(
            period: period,
            allVehicles: _allVehicles && widget.vehicleCount > 1,
          );
      if (data.isEmpty) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Seçilen dönemde kayıt bulunmuyor.')),
        );
        return;
      }
      final PdfReportService svc = ref.read(pdfReportServiceProvider);
      final Uint8List bytes = await svc.buildPdf(
        data,
        maskPlates: _maskPlates,
        includeEntryLines: _includeLines,
      );
      final File file = await svc.writeToTemp(bytes, period: period);
      if (!mounted) return;
      final RenderBox? box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(file.path, mimeType: 'application/pdf')],
          subject:
              'Yakıt ve Masraf Raporu '
              '${TrFormatters.shortDate(period.from)} – ${TrFormatters.shortDate(period.to)}',
          text:
              'Genel toplam: ${PdfReportService.tl(data.grandTotal)} • '
              'UTTS indirilebilir KDV: ${PdfReportService.tl(data.totalUttsVat)}',
          // iPad paylaşım penceresi konumu
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } on AppException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('PDF raporu oluşturulamadı.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final bool isFleet = widget.vehicleCount > 1;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.picture_as_pdf_outlined, size: 20, color: t.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'PDF Muhasebe & Filo Raporu',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: t.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Plaka bazlı yakıt, masraf, km maliyeti ve UTTS %20 KDV tablosu. '
              'WhatsApp, e-posta veya Drive ile paylaşılabilir.',
              style: TextStyle(fontSize: 12, color: t.subInk),
            ),
            const SizedBox(height: 12),
            KontakTrackTabs<_PeriodChoice>(
              selected: _period,
              onChanged: (_PeriodChoice p) => setState(() => _period = p),
              options: const <KontakTabOption<_PeriodChoice>>[
                KontakTabOption<_PeriodChoice>(
                  value: _PeriodChoice.thisMonth,
                  label: 'Bu Ay',
                ),
                KontakTabOption<_PeriodChoice>(
                  value: _PeriodChoice.lastMonth,
                  label: 'Geçen Ay',
                ),
                KontakTabOption<_PeriodChoice>(
                  value: _PeriodChoice.yearToDate,
                  label: 'Yıl Başından',
                ),
              ],
            ),
            if (isFleet)
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _allVehicles,
                onChanged: (bool v) => setState(() => _allVehicles = v),
                title: Text(
                  _allVehicles
                      ? 'Tüm filo (${widget.vehicleCount} araç)'
                      : 'Yalnızca seçili araç',
                  style: const TextStyle(fontSize: 13.5),
                ),
              ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _includeLines,
              onChanged: (bool v) => setState(() => _includeLines = v),
              title: const Text(
                'Yakıt alım dökümünü ekle',
                style: TextStyle(fontSize: 13.5),
              ),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _maskPlates,
              onChanged: (bool v) => setState(() => _maskPlates = v),
              title: const Text(
                'Plakaları maskele (34 *** 23)',
                style: TextStyle(fontSize: 13.5),
              ),
            ),
            const SizedBox(height: 6),
            FilledButton.icon(
              onPressed: _busy ? null : _generateAndShare,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.ios_share, size: 18),
              label: Text(_busy ? 'Hazırlanıyor…' : 'PDF Oluştur ve Paylaş'),
            ),
            const SizedBox(height: 6),
            Text(
              'KDV ayrıştırması yalnızca UTTS işaretli fişler içindir; bilgi amaçlıdır.',
              style: TextStyle(
                fontSize: 11,
                color: t.hintInk,
                fontFeatures: AppTheme.tabularNums,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
