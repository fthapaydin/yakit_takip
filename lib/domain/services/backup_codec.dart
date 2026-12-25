import 'dart:convert';

import '../../core/l10n/l10n.dart';
import '../entities/app_user.dart';
import '../entities/expense_and_reminder.dart';
import '../entities/fuel_entry.dart';
import '../entities/glovebox_profile.dart';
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

/// Hesapta zaten olan kayıtlar. Aynı gün aynı tutarda iki gider olabilir:
/// her biri dosyadaki yalnızca bir kaydı karşılar.
class ExistingKeys {
  ExistingKeys(Iterable<String> keys) {
    for (final String k in keys) {
      _left[k] = (_left[k] ?? 0) + 1;
    }
  }

  final Map<String, int> _left = <String, int>{};

  /// Kayıt zaten varsa true.
  bool take(String key) {
    final int left = _left[key] ?? 0;
    if (left == 0) return false;
    _left[key] = left - 1;
    return true;
  }
}

/// Yedekteki tek araç ve kayıtları.
class BackupVehicle {
  const BackupVehicle({
    required this.vehicle,
    required this.fuelEntries,
    required this.expenses,
    required this.reminders,
    this.glovebox,
  });

  final Vehicle vehicle;
  final List<FuelEntry> fuelEntries;
  final List<VehicleExpense> expenses;
  final List<ServiceReminder> reminders;
  final VehicleGloveboxProfile? glovebox;
}

/// Kontak yedek dosyası: hesaptaki bütün araçlar, kayıtları, torpido bilgileri
/// ve sürücüler. Fotoğraflar girmez (spec 24 §4).
///
/// Bozuk tekil kayıtlar atlanır ve sayılır; dosyanın tamamı geçersizse
/// [AppException] fırlatılır. Tek araçlık eski dosyalar (sürüm 1 ve 2) okunur.
class BackupFile {
  const BackupFile({
    required this.vehicles,
    this.drivers = const <Driver>[],
    this.invalidItems = 0,
  });

  final List<BackupVehicle> vehicles;
  final List<Driver> drivers;
  final int invalidItems;

  static const int schemaVersion = 3;
  static const int maxMegabytes = 20;
  static const int maxBytes = maxMegabytes * 1024 * 1024;
  static const int maxItemsPerList = 20000;

  static String expenseKey(VehicleExpense x) =>
      '${x.category.code}|${x.amount.toStringAsFixed(2)}|'
      '${x.recordedAt.year}-${x.recordedAt.month}-${x.recordedAt.day}';

  static String reminderKey(ServiceReminder r) => '${r.type.code}|${r.title}';

  /// [owner] yalnızca otomatik yedekte yazılır (spec 25 §2).
  String encode({String? owner}) {
    // Sahip, araç ve fotoğraf yolu geri yüklemede kullanılmaz
    const Set<String> skipped = <String>{
      'ownerId',
      'owner_id',
      'vehicleId',
      'vehicle_id',
      'driverName',
      'odometerImagePath',
      'receiptImagePath',
      'updated_at',
    };
    Map<String, Object?> slim(Map<String, Object?> m) => <String, Object?>{
      for (final MapEntry<String, Object?> e in m.entries)
        if (e.value != null && !skipped.contains(e.key)) e.key: e.value,
    };
    return jsonEncode(<String, Object?>{
      'schemaVersion': schemaVersion,
      'owner': ?owner,
      'exportedAt': DateTime.now().toIso8601String(),
      'drivers': <Object?>[for (final Driver d in drivers) slim(d.toJson())],
      'vehicles': <Object?>[
        for (final BackupVehicle v in vehicles)
          <String, Object?>{
            'vehicle': slim(v.vehicle.toJson()),
            'fuelEntries': <Object?>[
              for (final FuelEntry e in v.fuelEntries) slim(e.toJson()),
            ],
            'expenses': <Object?>[
              for (final VehicleExpense x in v.expenses) slim(x.toJson()),
            ],
            'reminders': <Object?>[
              for (final ServiceReminder r in v.reminders) slim(r.toJson()),
            ],
            if (v.glovebox != null) 'glovebox': slim(v.glovebox!.toDbMap()),
          },
      ],
    });
  }

  /// Yedekte araç yok mu?
  static bool isEmpty(String json) {
    final Object? root = jsonDecode(json);
    final Object? list = root is Map<String, Object?> ? root['vehicles'] : null;
    return list is! List || list.isEmpty;
  }

  static BackupFile parse(String raw) {
    if (raw.length > maxBytes) {
      throw AppException(
        tr('Dosya çok büyük (en fazla {0} MB).', <Object?>[maxMegabytes]),
      );
    }
    final Object? root;
    try {
      root = jsonDecode(raw);
    } on FormatException {
      throw AppException(tr('Dosya geçerli bir Kontak yedeği (JSON) değil.'));
    }
    if (root is! Map<String, Object?>) {
      throw AppException(tr('Dosya geçerli bir Kontak yedeği (JSON) değil.'));
    }
    final Object? version = root['schemaVersion'];
    if (version is! int || version < 1 || version > schemaVersion) {
      throw AppException(tr('Desteklenmeyen yedek sürümü.'));
    }

    final DateTime now = DateTime.now();
    int invalid = 0;
    List<T> readList<T>(Object? list, T Function(Map<String, Object?>) read) {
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

    BackupVehicle readVehicle(Map<String, Object?> source) {
      final Object? vehicleRaw = source['vehicle'];
      if (vehicleRaw is! Map<String, Object?>) {
        throw AppException(tr('Yedekte araç bilgisi bulunamadı.'));
      }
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
      final Object? glovebox = source['glovebox'];
      return BackupVehicle(
        vehicle: vehicle,
        fuelEntries: readList(source['fuelEntries'], FuelEntry.fromMap)
          ..sort(
            (FuelEntry a, FuelEntry b) => a.odometerKm.compareTo(b.odometerKm),
          ),
        expenses: readList(source['expenses'], VehicleExpense.fromMap),
        reminders: readList(source['reminders'], ServiceReminder.fromMap),
        glovebox: glovebox == null
            ? null
            : readList(
                <Object?>[glovebox],
                (Map<String, Object?> m) =>
                    VehicleGloveboxProfile.fromMap(<String, Object?>{
                      ...m,
                      'vehicle_id': 'backup',
                      'owner_id': 'backup',
                    }),
              ).firstOrNull,
      );
    }

    if (version < 3) {
      return BackupFile(
        vehicles: <BackupVehicle>[readVehicle(root)],
        invalidItems: invalid,
      );
    }
    final List<BackupVehicle> vehicles = <BackupVehicle>[];
    AppException? failure;
    final Object? list = root['vehicles'];
    for (final Object? item
        in list is List ? list.take(maxItemsPerList) : const <Object?>[]) {
      try {
        vehicles.add(
          readVehicle(
            item is Map<String, Object?> ? item : const <String, Object?>{},
          ),
        );
      } on AppException catch (e) {
        failure = e;
        invalid++;
      }
    }
    if (vehicles.isEmpty) {
      throw failure ?? AppException(tr('Yedekte araç bilgisi bulunamadı.'));
    }
    return BackupFile(
      vehicles: vehicles,
      drivers: readList(root['drivers'], Driver.fromMap),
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
