import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/formatters/tr_formatters.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/fuel_entry.dart';
import 'cards.dart';
import 'kontak_widgets.dart';
import '../../data/services/photo_store.dart';
import 'odometer_photo_viewer.dart';
import 'record_photo.dart';
import 'wide_layout.dart';

/// Yakıt defteri satırı. Kapalıyken gün, yer, tutar, tüketim;
/// açılınca önceki dolumla fark ve diğer bilgiler.
class FuelEntryRow extends StatelessWidget {
  const FuelEntryRow({
    super.key,
    required this.analyzed,
    required this.unit,
    this.onEdit,
    this.onDelete,
  });

  final AnalyzedFuelEntry analyzed;

  /// Aracın miktar birimi (L veya kWh).
  final String unit;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  static bool _filled(String? s) => s != null && s.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final FuelEntry e = analyzed.entry;
    final double? cons = analyzed.isBaseline
        ? null
        : analyzed.consumptionPer100Km;
    final double? delta = analyzed.consumptionDeltaPer100Km;
    final bool changed = delta != null && delta.abs() >= 0.01;

    // Büyütülmüş yazıda tutar yana sığmaz, altına geçer
    final bool big = isBigText(context);
    final Widget amount = Column(
      crossAxisAlignment: big
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: <Widget>[
        Text(
          TrFormatters.currency(e.totalCost),
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: t.ink,
            fontFeatures: AppTheme.tabularNums,
          ),
        ),
        const SizedBox(height: 2),
        if (cons != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (changed)
                Icon(
                  delta < 0 ? Icons.arrow_drop_down : Icons.arrow_drop_up,
                  size: 18,
                  color: delta < 0 ? t.positive : t.danger,
                  semanticLabel: delta < 0
                      ? tr('Tüketim azaldı')
                      : tr('Tüketim arttı'),
                ),
              Text(
                TrFormatters.per100(cons, unit: unit),
                style: TextStyle(
                  fontSize: 13,
                  color: t.subInk,
                  fontFeatures: AppTheme.tabularNums,
                ),
              ),
            ],
          )
        else if (!e.isFullTank)
          Text(
            e.isReserveLightOn ? tr('Yedekte') : tr('Kısmi'),
            style: TextStyle(fontSize: 13, color: t.subInk),
          ),
      ],
    );

    return ExpandRow(
      header: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DateStub(e.recordedAt),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        _filled(e.stationName)
                            ? e.stationName!.trim()
                            : TrFormatters.km(e.odometerKm),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: t.ink,
                        ),
                      ),
                    ),
                    if (analyzed.anomalies.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Icon(
                          Icons.error_outline,
                          size: 16,
                          color: t.danger,
                          semanticLabel: tr('Uyarı var'),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  <String>[
                    TrFormatters.liters(e.liters, unit: unit),
                    if (analyzed.isBaseline)
                      tr('ilk kayıt')
                    else if ((analyzed.distanceDeltaKm ?? 0) != 0)
                      TrFormatters.km(analyzed.distanceDeltaKm!),
                  ].join(', '),
                  style: TextStyle(
                    fontSize: 13,
                    color: t.subInk,
                    fontFeatures: AppTheme.tabularNums,
                  ),
                ),
                if (big) amount,
              ],
            ),
          ),
          if (!big) ...<Widget>[const SizedBox(width: 12), amount],
        ],
      ),
      details: _details(context, t),
    );
  }

  Widget _details(BuildContext context, KontakTokens t) {
    final FuelEntry e = analyzed.entry;
    final String? path = e.odometerImagePath;
    final bool hasPhoto = PhotoStore.exists(path);
    // İçe aktarılan kayıtlarda saat bilgisi yoktur; 00:00 yazılmaz.
    final bool hasTime = e.recordedAt.hour != 0 || e.recordedAt.minute != 0;

    Widget row(String label, String value, {Color? color}) =>
        LedgerRow(label: label, value: value, valueColor: color, dense: true);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final FuelAnomalyFlag f in analyzed.anomalies)
          Padding(
            padding: const EdgeInsets.fromLTRB(kPageInset, 0, kPageInset, 8),
            child: NoticeBar(
              f.title,
              level: f.severity == AnomalySeverity.critical
                  ? NoticeLevel.danger
                  : NoticeLevel.warning,
              onTap: () => showDialog<void>(
                context: context,
                builder: (BuildContext ctx) => AlertDialog(
                  title: Text(f.title),
                  content: Text(f.detail),
                  actions: <Widget>[
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: Text(tr('Kapat')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        row(tr('Sayaç'), TrFormatters.km(e.odometerKm)),
        row(
          tr('Birim fiyat'),
          TrFormatters.unitPrice(e.pricePerLiter, unit: unit),
        ),
        if (!analyzed.isBaseline && analyzed.costPerKm != null)
          row(tr('Km maliyeti'), TrFormatters.costPerKm(analyzed.costPerKm!)),
        if (analyzed.costDelta != null)
          row(
            tr('Önceki dolumla fark'),
            TrFormatters.currency(analyzed.costDelta!, showPlusSign: true),
          ),
        if (analyzed.consumptionDeltaPer100Km != null &&
            analyzed.consumptionDeltaPer100Km!.abs() >= 0.01)
          row(
            tr('Tüketim farkı'),
            '${analyzed.consumptionDeltaPer100Km! > 0 ? '+' : ''}'
            '${TrFormatters.per100(analyzed.consumptionDeltaPer100Km!, unit: unit)}',
            color: analyzed.consumptionDeltaPer100Km! < 0
                ? t.positive
                : t.danger,
          ),
        if (e.fuelSubTypeLabel != null) row(tr('Yakıt'), e.fuelSubTypeLabel!),
        if (!e.isFullTank)
          row(
            tr('Dolum'),
            e.isReserveLightOn ? tr('Kısmi, ışık yanıkken') : tr('Kısmi'),
          ),
        if (e.drivingCondition != DrivingCondition.mixed)
          row(tr('Yol'), e.drivingCondition.label),
        if (_filled(e.driverName)) row(tr('Sürücü'), e.driverName!),
        if (e.isUttsVerified) row('UTTS', tr('Var')),
        if (hasTime)
          row(
            tr('Saat'),
            TrFormatters.dateTime(e.recordedAt).split(' • ').last,
          ),
        if (_filled(e.notes)) row(tr('Not'), e.notes!.trim()),
        if (hasPhoto)
          Padding(
            padding: const EdgeInsets.fromLTRB(kPageInset, 8, kPageInset, 4),
            child: InkWell(
              onTap: () => openPage<void>(
                context,
                OdometerPhotoViewer(
                  imagePath: path,
                  odometerKm: e.odometerKm,
                  recordedAt: e.recordedAt,
                  driverName: e.driverName,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppTheme.radius),
                child: RecordPhoto(
                  path!,
                  height: 120,
                  cacheWidth: 640,
                  semanticLabel: tr('Fiş veya sayaç fotoğrafı'),
                ),
              ),
            ),
          ),
        RowActions(
          children: <Widget>[
            if (onEdit != null)
              TextButton(onPressed: onEdit, child: Text(tr('Düzenle'))),
            if (onDelete != null)
              DangerTextButton(label: tr('Sil'), onPressed: onDelete),
          ],
        ),
      ],
    );
  }
}

/// Satır başındaki gün + ay.
class DateStub extends StatelessWidget {
  const DateStub(this.date, {super.key});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return Container(
      width: 40,
      constraints: const BoxConstraints(minHeight: 42),
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        color: t.accentBg,
        borderRadius: BorderRadius.circular(AppTheme.radius),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${date.day}',
              style: TextStyle(
                fontSize: 17,
                height: 1.05,
                fontWeight: FontWeight.w600,
                color: t.accent,
                fontFeatures: AppTheme.tabularNums,
              ),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              TrFormatters.shortMonth(date),
              maxLines: 1,
              style: TextStyle(fontSize: 11.5, height: 1.2, color: t.accent),
            ),
          ),
        ],
      ),
    );
  }
}
