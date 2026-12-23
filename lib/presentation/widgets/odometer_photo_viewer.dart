import 'package:material_ui/material_ui.dart';

import '../../core/formatters/tr_formatters.dart';
import '../../core/theme/app_theme.dart';
import 'record_photo.dart';

class OdometerPhotoViewer extends StatelessWidget {
  const OdometerPhotoViewer({
    super.key,
    required this.imagePath,
    required this.recordedAt,
    this.odometerKm,
    this.driverName,
  });

  final String imagePath;

  /// Km bilinmiyorsa başlıkta yazılmaz (eskiden "0 km" görünüyordu).
  final int? odometerKm;
  final DateTime recordedAt;
  final String? driverName;

  @override
  Widget build(BuildContext context) {
    final String driver = (driverName ?? '').trim();
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              TrFormatters.dateTime(recordedAt, includeTime: false),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
              ),
            ),
            if (odometerKm != null || driver.isNotEmpty)
              Text(
                <String>[
                  if (odometerKm != null) TrFormatters.km(odometerKm!),
                  if (driver.isNotEmpty) driver,
                ].join(', '),
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  letterSpacing: 0,
                  fontFeatures: AppTheme.tabularNums,
                ),
              ),
          ],
        ),
      ),
      body: InteractiveViewer(
        minScale: 0.8,
        maxScale: 4.5,
        child: Center(
          child: RecordPhoto(
            imagePath,
            fit: BoxFit.contain,
            missingColor: Colors.white70,
          ),
        ),
      ),
    );
  }
}
