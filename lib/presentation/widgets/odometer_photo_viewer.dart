import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/formatters/tr_formatters.dart';
import '../../core/theme/app_theme.dart';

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
    final File file = File(imagePath);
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
      body: file.existsSync()
          ? InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.5,
              child: Center(child: Image.file(file, fit: BoxFit.contain)),
            )
          : Center(
              child: Text(
                tr('Fotoğraf bulunamadı.'),
                style: TextStyle(color: Colors.white70),
              ),
            ),
    );
  }
}
