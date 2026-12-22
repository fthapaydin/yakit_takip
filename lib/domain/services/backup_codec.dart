import 'dart:convert';

import '../../core/l10n/l10n.dart';
import '../entities/app_user.dart';
import '../entities/expense_and_reminder.dart';
import '../entities/fuel_entry.dart';
import '../entities/vehicle.dart';

/// V10 — İçe aktarma / geri yükleme sonucu.
class ImportReport {
  const ImportReport({
    required this.imported,
    required this.duplicates,
    required this.rejected,
    required this.format,
  });

  final int imported;
  final int duplicates;
  final int rejected;

  /// 'fuelio', 'header', 'legacy' veya 'backup'.
  final String format;

  String get summary {
    final String source = switch (format) {
      'fuelio' => tr('Fuelio dosyası'),
      'header' => tr('Tablo (başlıklı CSV)'),
      'backup' => tr('Kontak yedeği'),
      _ => 'CSV',
    };
    return tr('{0}: {1} kayıt aktarıldı{2}{3}.', <Object?>[
      source,
      imported,
      duplicates > 0 ? tr(', {0} zaten vardı', <Object?>[duplicates]) : '',
      rejected > 0
          ? tr(', {0} satır geçersiz/reddedildi', <Object?>[rejected])
          : '',
    ]);
  }
}

/// V10 — `AnalyticsAndExportService.buildFullBackupJson` çıktısını güvenli
/// biçimde okur. Bozuk tekil kayıtlar atlanır ve sayılır; dosyanın tamamı
/// geçersizse [AppException] fırlatılır.
class BackupPayload {
  const BackupPayload({
    required this.vehicle,
    required this.fuelEntries,
    required this.expenses,
    required this.reminders,
    required this.invalidItems,
  });

  final Vehicle vehicle;
  final List<FuelEntry> fuelEntries;
  final List<VehicleExpense> expenses;
  final List<ServiceReminder> reminders;
  final int invalidItems;

  static const int maxBytes = 5 * 1024 * 1024;
  static const int maxItemsPerList = 20000;

  static String expenseKey(VehicleExpense x) =>
      '${x.category.code}|${x.amount.toStringAsFixed(2)}|'
      '${x.recordedAt.year}-${x.recordedAt.month}-${x.recordedAt.day}';

  static BackupPayload parse(String raw) {
    if (raw.length > maxBytes) {
      throw AppException(tr('Yedek dosyası çok büyük (en fazla 5 MB).'));
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw AppException(tr('Dosya geçerli bir Kontak yedeği (JSON) değil.'));
    }
    if (decoded is! Map<String, Object?>) {
      throw AppException(tr('Dosya geçerli bir Kontak yedeği (JSON) değil.'));
    }
    final Object? version = decoded['schemaVersion'];
    if (version is! int || version < 1 || version > 2) {
      throw AppException(tr('Desteklenmeyen yedek sürümü.'));
    }
    final Map<String, Object?> root = decoded;
    final Object? vehicleRaw = root['vehicle'];
    if (vehicleRaw is! Map<String, Object?>) {
      throw AppException(tr('Yedekte araç bilgisi bulunamadı.'));
    }

    final DateTime now = DateTime.now();
    final Vehicle vehicle;
    try {
      vehicle = Vehicle.fromMap(_withDefaults(vehicleRaw, now));
    } catch (_) {
      throw AppException(tr('Yedekteki araç bilgisi okunamadı.'));
    }
    if (vehicle.name.trim().length < 2 ||
        vehicle.plate.trim().length < 4 ||
        vehicle.plate.length > 16 ||
        vehicle.initialKm < 0) {
      throw AppException(tr('Yedekteki araç adı veya plakası geçersiz.'));
    }

    int invalid = 0;
    List<T> readList<T>(String key, T Function(Map<String, Object?>) read) {
      final Object? list = root[key];
      if (list is! List) return <T>[];
      final List<T> out = <T>[];
      for (final Object? item in list.take(maxItemsPerList)) {
        if (item is! Map<String, Object?>) {
          invalid++;
          continue;
        }
        try {
          out.add(read(_withDefaults(item, now)));
        } catch (_) {
          invalid++;
        }
      }
      return out;
    }

    final List<FuelEntry> entries = readList(
      'fuelEntries',
      FuelEntry.fromMap,
    )..sort((FuelEntry a, FuelEntry b) => a.odometerKm.compareTo(b.odometerKm));
    return BackupPayload(
      vehicle: vehicle,
      fuelEntries: entries,
      expenses: readList('expenses', VehicleExpense.fromMap),
      reminders: readList('reminders', ServiceReminder.fromMap),
      invalidItems: invalid,
    );
  }

  /// Kimlik/sahip alanları geri yüklemede yeniden üretildiği için yalnızca
  /// ayrıştırmanın çalışması adına yer tutucu verilir. Fotoğraf yolları atılır.
  static Map<String, Object?> _withDefaults(
    Map<String, Object?> m,
    DateTime now,
  ) {
    return <String, Object?>{
      ...m,
      'id': m['id'] is String ? m['id'] : 'backup',
      'ownerId': 'backup',
      'owner_id': null,
      'vehicleId': 'backup',
      'vehicle_id': null,
      'createdAt': m['createdAt'] is String
          ? m['createdAt']
          : now.toIso8601String(),
      'odometerImagePath': null,
      'odometer_image_path': null,
      'receiptImagePath': null,
      'receipt_image_path': null,
    };
  }
}
