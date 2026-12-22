import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../data/services/pdf_report_service.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/services/fleet_report_builder.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/kontak_widgets.dart';

final Provider<PdfReportService> pdfReportServiceProvider =
    Provider<PdfReportService>((Ref ref) => PdfReportService());

enum _PeriodChoice { thisMonth, lastMonth, yearToDate }

/// V8 — Tek tuşla muhasebe & filo PDF raporu (WhatsApp / E-posta / Drive paylaşımı).
class PdfReportSection extends ConsumerStatefulWidget {
  const PdfReportSection({super.key, required this.vehicleCount});

  final int vehicleCount;

  @override
  ConsumerState<PdfReportSection> createState() => _PdfReportSectionState();
}

class _PdfReportSectionState extends ConsumerState<PdfReportSection> {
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
          SnackBar(content: Text(tr('Bu dönemde kayıt yok.'))),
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
          subject: tr('Yakıt ve Masraf Raporu {0} – {1}', <Object?>[
            TrFormatters.shortDate(period.from),
            TrFormatters.shortDate(period.to),
          ]),
          text: tr('Genel toplam: {0} • UTTS indirilebilir KDV: {1}', <Object?>[
            PdfReportService.tl(data.grandTotal),
            PdfReportService.tl(data.totalUttsVat),
          ]),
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
        SnackBar(content: Text(tr('PDF raporu oluşturulamadı.'))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isFleet = widget.vehicleCount > 1;
    return Section(
      title: tr('PDF rapor'),
      divided: false,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
          child: KontakTrackTabs<_PeriodChoice>(
            selected: _period,
            onChanged: (_PeriodChoice p) => setState(() => _period = p),
            options: <KontakTabOption<_PeriodChoice>>[
              KontakTabOption<_PeriodChoice>(
                value: _PeriodChoice.thisMonth,
                label: tr('Bu ay'),
              ),
              KontakTabOption<_PeriodChoice>(
                value: _PeriodChoice.lastMonth,
                label: tr('Geçen ay'),
              ),
              KontakTabOption<_PeriodChoice>(
                value: _PeriodChoice.yearToDate,
                label: tr('Bu yıl'),
              ),
            ],
          ),
        ),
        if (isFleet)
          SwitchRow(
            label: tr('Tüm araçlar'),
            value: _allVehicles,
            onChanged: (bool v) => setState(() => _allVehicles = v),
          ),
        SwitchRow(
          label: tr('Dolumları tek tek listele'),
          value: _includeLines,
          onChanged: (bool v) => setState(() => _includeLines = v),
        ),
        SwitchRow(
          label: tr('Plakayı gizle'),
          value: _maskPlates,
          onChanged: (bool v) => setState(() => _maskPlates = v),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
          child: BusyButton(
            label: tr('PDF paylaş'),
            busy: _busy,
            onPressed: _generateAndShare,
          ),
        ),
      ],
    );
  }
}
