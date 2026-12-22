import 'dart:io';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters/tr_formatters.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/fuel_entry.dart';
import 'odometer_photo_viewer.dart';

class FuelEntryCard extends StatelessWidget {
  const FuelEntryCard({
    super.key,
    required this.analyzed,
    this.onEdit,
    this.onDelete,
  });

  final AnalyzedFuelEntry analyzed;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final FuelEntry entry = analyzed.entry;
    final bool hasPhoto = entry.odometerImagePath != null &&
        entry.odometerImagePath!.isNotEmpty &&
        File(entry.odometerImagePath!).existsSync();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Wrap(
                    spacing: 7,
                    runSpacing: 5,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        TrFormatters.dateTime(entry.recordedAt),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: t.subInk,
                        ),
                      ),
                      if (entry.driverName != null &&
                          entry.driverName!.isNotEmpty)
                        _SmallTag(
                          icon: Icons.person_outline,
                          label: entry.driverName!,
                          bg: t.muted,
                          fg: t.ink,
                        ),
                      if (entry.fuelSubTypeLabel != null)
                        _SmallTag(
                          icon: Icons.local_gas_station_outlined,
                          label: entry.fuelSubTypeLabel!,
                          bg: t.muted,
                          fg: t.ink,
                        ),
                      if (!entry.isFullTank)
                        _SmallTag(
                          icon: entry.isReserveLightOn
                              ? Icons.lightbulb_outline
                              : Icons.opacity,
                          label: analyzed.isReserveToReserveCalc
                              ? 'Işık → Işık'
                              : entry.isReserveLightOn
                                  ? 'Yedek Işık'
                                  : 'Kısmi',
                          bg: t.accentBg,
                          fg: t.accent,
                        ),
                      if (entry.isUttsVerified)
                        _SmallTag(
                          icon: Icons.verified_outlined,
                          label: 'UTTS',
                          bg: t.positiveBg,
                          fg: t.positive,
                        ),
                      if (entry.drivingCondition != DrivingCondition.mixed)
                        _SmallTag(
                          icon: Icons.route_outlined,
                          label: entry.drivingCondition.label,
                          bg: t.muted,
                          fg: t.subInk,
                        ),
                    ],
                  ),
                ),
                if (onEdit != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Düzenle',
                    onPressed: onEdit,
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: t.subInk,
                    ),
                  ),
                if (onDelete != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Sil',
                    onPressed: onDelete,
                    icon: Icon(
                      Icons.delete_outline,
                      size: 18,
                      color: t.hintInk,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            // Kadran ve Yapılan Yol Şeridi
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.slateDark,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text(
                          'KADRAN',
                          style: TextStyle(
                            color: Colors.white60,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                          ),
                        ),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            TrFormatters.km(entry.odometerKm),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              fontFeatures: AppTheme.tabularNums,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (analyzed.isBaseline)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'Başlangıç',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else if (analyzed.distanceDeltaKm != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.fuelAmber,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          const Text(
                            'MESAFE',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                          Text(
                            TrFormatters.km(
                              analyzed.distanceDeltaKm!,
                              showPlusSign: true,
                            ),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              fontFeatures: AppTheme.tabularNums,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (hasPhoto) ...<Widget>[
                    const SizedBox(width: 10),
                    InkWell(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => OdometerPhotoViewer(
                              imagePath: entry.odometerImagePath!,
                              odometerKm: entry.odometerKm,
                              recordedAt: entry.recordedAt,
                              driverName: entry.driverName,
                            ),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(7),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(7),
                        child: Image.file(
                          File(entry.odometerImagePath!),
                          width: 42,
                          height: 42,
                          cacheWidth: 168,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Üçlü Metrik Tablosu
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: _MetricColumn(
                    label: 'Miktar',
                    primaryValue: TrFormatters.liters(entry.liters),
                    subValue: analyzed.litersDelta != null
                        ? TrFormatters.liters(
                            analyzed.litersDelta!,
                            showPlusSign: true,
                          )
                        : TrFormatters.unitPrice(entry.pricePerLiter),
                  ),
                ),
                Container(
                  width: 1,
                  height: 40,
                  color: t.border,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                ),
                Expanded(
                  child: _MetricColumn(
                    label: 'Tutar',
                    primaryValue: TrFormatters.currency(entry.totalCost),
                    subValue: analyzed.costDelta != null
                        ? TrFormatters.currency(
                            analyzed.costDelta!,
                            showPlusSign: true,
                          )
                        : TrFormatters.unitPrice(entry.pricePerLiter),
                  ),
                ),
                if (!analyzed.isBaseline &&
                    analyzed.consumptionPer100Km != null) ...<Widget>[
                  Container(
                    width: 1,
                    height: 40,
                    color: t.border,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  Expanded(
                    child: _MetricColumn(
                      label: 'Tüketim',
                      primaryValue:
                          '${TrFormatters.decimal(analyzed.consumptionPer100Km!)} L/100',
                      subValue: analyzed.costPerKm != null
                          ? TrFormatters.costPerKm(analyzed.costPerKm!)
                          : '',
                    ),
                  ),
                ],
              ],
            ),

            if (analyzed.consumptionDeltaPer100Km != null &&
                analyzed.consumptionDeltaPer100Km!.abs() >= 0.01) ...<Widget>[
              const SizedBox(height: 10),
              _ConsumptionDeltaBanner(delta: analyzed.consumptionDeltaPer100Km!),
            ],

            if (analyzed.anomalies.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              ...analyzed.anomalies.map(
                (FuelAnomalyFlag flag) {
                  final bool crit = flag.severity == AnomalySeverity.critical;
                  final Color fg = crit ? t.danger : t.accent;
                  final Color bg = crit ? t.dangerBg : t.accentBg;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(Icons.gpp_maybe_outlined, size: 16, color: fg),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${flag.title} — ${flag.detail}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: fg,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],

            if ((entry.stationName != null && entry.stationName!.isNotEmpty) ||
                (entry.notes != null && entry.notes!.isNotEmpty)) ...<Widget>[
              const SizedBox(height: 8),
              const Divider(),
              const SizedBox(height: 6),
              Text(
                <String>[
                  if (entry.stationName != null &&
                      entry.stationName!.isNotEmpty)
                    entry.stationName!,
                  if (entry.notes != null && entry.notes!.isNotEmpty)
                    entry.notes!,
                ].join(' • '),
                style: TextStyle(fontSize: 12, color: t.subInk),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetricColumn extends StatelessWidget {
  const _MetricColumn({
    required this.label,
    required this.primaryValue,
    required this.subValue,
  });

  final String label;
  final String primaryValue;
  final String subValue;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: t.hintInk,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            primaryValue,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: t.ink,
              fontFeatures: AppTheme.tabularNums,
            ),
          ),
        ),
        if (subValue.isNotEmpty) ...<Widget>[
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              subValue,
              style: TextStyle(
                fontSize: 11,
                color: t.subInk,
                fontFeatures: AppTheme.tabularNums,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ConsumptionDeltaBanner extends StatelessWidget {
  const _ConsumptionDeltaBanner({required this.delta});

  final double delta;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final bool improved = delta < 0;
    final Color bg = improved ? t.positiveBg : t.dangerBg;
    final Color fg = improved ? t.positive : t.danger;
    final String label = improved
        ? '${TrFormatters.decimal(delta.abs())} L/100 km daha tasarruflu'
        : '+${TrFormatters.decimal(delta)} L/100 km artış';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            improved ? Icons.trending_down : Icons.trending_up,
            size: 15,
            color: fg,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: fg,
                fontFeatures: AppTheme.tabularNums,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SmallTag extends StatelessWidget {
  const _SmallTag({
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
  });

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 3.5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
