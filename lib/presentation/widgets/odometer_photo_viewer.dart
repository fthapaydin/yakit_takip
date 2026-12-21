import 'dart:io';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters/tr_formatters.dart';
import '../../core/theme/app_theme.dart';

class OdometerPhotoViewer extends StatelessWidget {
  const OdometerPhotoViewer({
    super.key,
    required this.imagePath,
    required this.odometerKm,
    required this.recordedAt,
    this.driverName,
  });

  final String imagePath;
  final int odometerKm;
  final DateTime recordedAt;
  final String? driverName;

  @override
  Widget build(BuildContext context) {
    final File file = File(imagePath);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          'Kadran Görüntüsü • ${TrFormatters.km(odometerKm)}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
            fontFeatures: AppTheme.tabularNums,
          ),
        ),
      ),
      body: Column(
        children: <Widget>[
          Expanded(
            child: file.existsSync()
                ? InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 4.5,
                    child: Center(
                      child: Image.file(
                        file,
                        fit: BoxFit.contain,
                      ),
                    ),
                  )
                : const Center(
                    child: Text(
                      'Görsel dosyasına ulaşılamadı.',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            color: AppColors.slateDark,
            child: SafeArea(
              top: false,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    TrFormatters.dateTime(recordedAt),
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                    ),
                  ),
                  if (driverName != null && driverName!.isNotEmpty)
                    Text(
                      'Sürücü: $driverName',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
