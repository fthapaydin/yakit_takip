import 'package:flutter/widgets.dart' show Locale;
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class DeviceLocation {
  const DeviceLocation({
    required this.lat,
    required this.lng,
    this.provinceName,
    this.districtName,
  });

  final double lat;
  final double lng;

  /// Ters coğrafi kodlamadan il adı (ör. "İstanbul"); bulunamazsa null.
  final String? provinceName;
  final String? districtName;
}

class LocationUnavailableException implements Exception {
  const LocationUnavailableException(
    this.message, {
    this.canOpenSettings = false,
  });
  final String message;
  final bool canOpenSettings;

  @override
  String toString() => message;
}

/// V7 — Yalnızca kullanıcı "Konumumu Kullan" dediğinde, uygulama açıkken (when-in-use)
/// konum alır. Konum cihazda kalır; dış servise yalnızca ~1 km'ye yuvarlanmış hali gider.
class DeviceLocationService {
  const DeviceLocationService();

  Future<DeviceLocation> currentLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationUnavailableException(
        'Cihazınızın konum servisi kapalı. Açıp tekrar deneyiniz.',
        canOpenSettings: true,
      );
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const LocationUnavailableException(
        'Konum izni verilmedi. İli elle seçebilirsiniz.',
      );
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationUnavailableException(
        'Konum izni kalıcı olarak reddedilmiş. Ayarlardan izin verebilir veya ili elle seçebilirsiniz.',
        canOpenSettings: true,
      );
    }

    final Position pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 15),
      ),
    );

    String? province;
    String? district;
    try {
      final List<Placemark> marks = await Geocoding(
        locale: const Locale('tr', 'TR'),
      ).placemarkFromCoordinates(pos.latitude, pos.longitude);
      if (marks.isNotEmpty) {
        province = marks.first.administrativeArea;
        district = marks.first.subAdministrativeArea;
      }
    } catch (_) {
      // Ters kodlama başarısızsa il elle seçilir
    }

    return DeviceLocation(
      lat: pos.latitude,
      lng: pos.longitude,
      provinceName: province,
      districtName: district,
    );
  }

  Future<void> openSettings() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }
}
