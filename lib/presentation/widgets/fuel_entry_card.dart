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
    final FuelEntry entry = analyzed.entry;
    final bool hasPhoto = entry.odometerImagePath != null &&
        entry.odometerImagePath!.isNotEmpty &&
        File(entry.odometerImagePath!).existsSync();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Üst bilgi satırı: Tarih, Sürücü ve Silme
            Row(
              children: <Widget>[
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        TrFormatters.dateTime(entry.recordedAt),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.inkSecondary,
                        ),
                      ),
                      if (entry.driverName != null &&
                          entry.driverName!.isNotEmpty)
                        _SmallTag(
                          icon: Icons.person_outline,
                          label: entry.driverName!,
                          bg: AppColors.surfaceMuted,
                          fg: AppColors.ink,
                        ),
                      if (entry.fuelSubTypeLabel != null)
                        _SmallTag(
                          icon: Icons.local_gas_station_outlined,
                          label: entry.fuelSubTypeLabel!,
                          bg: AppColors.surfaceMuted,
                          fg: AppColors.slateDark,
                        ),
                      if (!entry.isFullTank)
                        _SmallTag(
                          icon: entry.isReserveLightOn
                              ? Icons.lightbulb_outline
                              : Icons.opacity,
                          label: analyzed.isReserveToReserveCalc
                              ? 'Işık → Işık Kesin Hesap'
                              : entry.isReserveLightOn
                                  ? 'Yakıt Işığı Referansı'
                                  : 'Kısmi Alım',
                          bg: AppColors.fuelAmberSoft,
                          fg: AppColors.fuelAmber,
                        ),
                      if (entry.isUttsVerified)
                        const _SmallTag(
                          icon: Icons.verified_outlined,
                          label: 'UTTS',
                          bg: AppColors.positiveSoft,
                          fg: AppColors.positive,
                        ),
                      if (entry.drivingCondition != DrivingCondition.mixed)
                        _SmallTag(
                          icon: Icons.route_outlined,
                          label: entry.drivingCondition.label,
                          bg: AppColors.surfaceMuted,
                          fg: AppColors.inkSecondary,
                        ),
                    ],
                  ),
                ),
                if (onEdit != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Kaydı Düzenle',
                    onPressed: onEdit,
                    icon: const Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: AppColors.inkSecondary,
                    ),
                  ),
                if (onDelete != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Kaydı Sil',
                    onPressed: onDelete,
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 19,
                      color: AppColors.inkMuted,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            // Kadran ve Yapılan Yol (KM Farkı) Ana Şeridi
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
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          TrFormatters.km(entry.odometerKm),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            fontFeatures: AppTheme.tabularNums,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (analyzed.isBaseline)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'Başlangıç Kaydı',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else if (analyzed.distanceDeltaKm != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.fuelAmber,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          const Text(
                            'YAPILAN YOL',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.7,
                            ),
                          ),
                          Text(
                            TrFormatters.km(
                              analyzed.distanceDeltaKm!,
                              showPlusSign: true,
                            ),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14.5,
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
                        child: Stack(
                          alignment: Alignment.bottomRight,
                          children: <Widget>[
                            Image.file(
                              File(entry.odometerImagePath!),
                              width: 46,
                              height: 46,
                              fit: BoxFit.cover,
                            ),
                            Container(
                              padding: const EdgeInsets.all(2),
                              color: Colors.black54,
                              child: const Icon(
                                Icons.zoom_in,
                                size: 13,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Üçlü Finansal ve Tüketim Tablosu
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: _MetricColumn(
                    label: 'Alınan Yakıt',
                    primaryValue: TrFormatters.liters(entry.liters),
                    subValue: analyzed.litersDelta != null
                        ? 'Öncekine göre ${TrFormatters.liters(analyzed.litersDelta!, showPlusSign: true)}'
                        : TrFormatters.unitPrice(entry.pricePerLiter),
                  ),
                ),
                Container(
                  width: 1,
                  height: 44,
                  color: AppColors.border,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                ),
                Expanded(
                  child: _MetricColumn(
                    label: 'Ödenen Tutar',
                    primaryValue: TrFormatters.currency(entry.totalCost),
                    subValue: analyzed.costDelta != null
                        ? 'Fark: ${TrFormatters.currency(analyzed.costDelta!, showPlusSign: true)}'
                        : 'Birim: ${TrFormatters.unitPrice(entry.pricePerLiter)}',
                  ),
                ),
                if (!analyzed.isBaseline &&
                    analyzed.consumptionPer100Km != null) ...<Widget>[
                  Container(
                    width: 1,
                    height: 44,
                    color: AppColors.border,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  Expanded(
                    child: _MetricColumn(
                      label: 'Ort. Tüketim',
                      primaryValue: TrFormatters.consumption(
                        analyzed.consumptionPer100Km!,
                      ),
                      subValue: analyzed.costPerKm != null
                          ? TrFormatters.costPerKm(analyzed.costPerKm!)
                          : '',
                      highlightColor: AppColors.ink,
                    ),
                  ),
                ],
              ],
            ),

            // Önceki periyoda göre tüketim değişimi (tasarruf / artış şeridi)
            if (analyzed.consumptionDeltaPer100Km != null &&
                analyzed.consumptionDeltaPer100Km!.abs() >= 0.01) ...<Widget>[
              const SizedBox(height: 10),
              _ConsumptionDeltaBanner(
                delta: analyzed.consumptionDeltaPer100Km!,
                isAccumulated: analyzed.isAccumulatedPartialSpan,
              ),
            ],

            // Suistimal & Anomali Dedektörü Uyarıları
            if (analyzed.anomalies.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              ...analyzed.anomalies.map(
                (FuelAnomalyFlag flag) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: flag.severity == AnomalySeverity.critical
                          ? AppColors.dangerSoft
                          : AppColors.fuelAmberSoft,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: (flag.severity == AnomalySeverity.critical
                                ? AppColors.danger
                                : AppColors.fuelAmber)
                            .withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Icon(
                          Icons.gpp_maybe_outlined,
                          size: 17,
                          color: flag.severity == AnomalySeverity.critical
                              ? AppColors.danger
                              : AppColors.fuelAmber,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                flag.title,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color:
                                      flag.severity == AnomalySeverity.critical
                                          ? AppColors.danger
                                          : AppColors.fuelAmber,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                flag.detail,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.ink,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],

            if ((entry.stationName != null && entry.stationName!.isNotEmpty) ||
                (entry.notes != null && entry.notes!.isNotEmpty)) ...<Widget>[
              const SizedBox(height: 10),
              const Divider(),
              const SizedBox(height: 8),
              Text(
                <String>[
                  if (entry.stationName != null &&
                      entry.stationName!.isNotEmpty)
                    entry.stationName!,
                  if (entry.notes != null && entry.notes!.isNotEmpty)
                    entry.notes!,
                ].join(' • '),
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.inkSecondary,
                ),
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
    this.highlightColor,
  });

  final String label;
  final String primaryValue;
  final String subValue;
  final Color? highlightColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            color: AppColors.inkMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          primaryValue,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: highlightColor ?? AppColors.ink,
            fontFeatures: AppTheme.tabularNums,
          ),
        ),
        if (subValue.isNotEmpty) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            subValue,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.inkSecondary,
              fontFeatures: AppTheme.tabularNums,
            ),
          ),
        ],
      ],
    );
  }
}

class _ConsumptionDeltaBanner extends StatelessWidget {
  const _ConsumptionDeltaBanner({
    required this.delta,
    required this.isAccumulated,
  });

  final double delta;
  final bool isAccumulated;

  @override
  Widget build(BuildContext context) {
    final bool improved = delta < 0;
    final Color bg = improved ? AppColors.positiveSoft : AppColors.dangerSoft;
    final Color fg = improved ? AppColors.positive : AppColors.danger;
    final String label = improved
        ? 'Önceki periyoda göre ${TrFormatters.decimal(delta.abs())} L/100 km daha tasarruflu'
        : 'Önceki periyoda göre +${TrFormatters.decimal(delta)} L/100 km daha yüksek tüketim';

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
            size: 16,
            color: fg,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              isAccumulated ? '$label (kısmi alımlar dahil)' : label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
