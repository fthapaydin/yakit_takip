import '../../core/l10n/l10n.dart';
import '../../core/formatters/tr_formatters.dart';
import 'photo_ref.dart';

enum ExpenseCategory {
  maintenance('maintenance', 'Periyodik Bakım'),
  repair('repair', 'Tamir & Parça'),
  tire('tire', 'Lastik & Rot-Balans'),
  inspection('inspection', 'TÜVTÜRK Muayene & Egzoz'),
  mtv('mtv', 'MTV (Motorlu Taşıtlar Vergisi)'),
  trafficInsurance('traffic_insurance', 'Zorunlu Trafik Sigortası'),
  kasko('kasko', 'Kasko'),
  toll('toll', 'HGS / Köprü / Otoyol'),
  washParking('wash_parking', 'Otopark & Yıkama'),
  other('other', 'Diğer Masraf');

  const ExpenseCategory(this.code, this._label);

  final String code;
  final String _label;
  String get label => tr(_label);

  /// Hazır başlık her zaman Türkçe saklanır, ekranda seçili dile çevrilir.
  String storedTitle(String title) {
    final String clean = title.trim();
    return clean.isEmpty || clean == label ? _label : clean;
  }

  String displayTitle(String stored) => stored == _label ? label : stored;

  static ExpenseCategory fromCode(String? raw) {
    for (final ExpenseCategory c in ExpenseCategory.values) {
      if (c.code == raw) return c;
    }
    return ExpenseCategory.other;
  }
}

class VehicleExpense {
  const VehicleExpense({
    required this.id,
    required this.vehicleId,
    required this.ownerId,
    required this.category,
    required this.title,
    required this.amount,
    required this.recordedAt,
    required this.createdAt,
    this.odometerKm,
    this.notes,
    this.receiptImagePath,
  });

  final String id;
  final String vehicleId;
  final String ownerId;
  final ExpenseCategory category;
  final String title;
  String get displayTitle => category.displayTitle(title);
  final double amount;
  final int? odometerKm;
  final String? notes;
  final String? receiptImagePath;
  final DateTime recordedAt;
  final DateTime createdAt;

  factory VehicleExpense.fromMap(Map<String, Object?> map) {
    final Object? kmRaw = map['odometer_km'] ?? map['odometerKm'];
    return VehicleExpense(
      id: map['id']! as String,
      vehicleId: (map['vehicle_id'] ?? map['vehicleId'])! as String,
      ownerId: (map['owner_id'] ?? map['ownerId'])! as String,
      category: ExpenseCategory.fromCode(map['category'] as String?),
      title: map['title']! as String,
      amount: (map['amount']! as num).toDouble(),
      odometerKm: kmRaw == null ? null : (kmRaw as num).toInt(),
      notes: map['notes'] as String?,
      receiptImagePath: map['has_image'] == 1
          ? PhotoRef.expense(map['id']! as String)
          : (map['receipt_image_path'] ?? map['receiptImagePath']) as String?,
      recordedAt: DateTime.parse(
        (map['recorded_at'] ?? map['recordedAt'])! as String,
      ).toLocal(),
      createdAt: DateTime.parse(
        (map['created_at'] ?? map['createdAt'])! as String,
      ).toLocal(),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'vehicleId': vehicleId,
    'ownerId': ownerId,
    'category': category.code,
    'title': title,
    'amount': amount,
    'odometerKm': odometerKm,
    'notes': notes,
    'receiptImagePath': receiptImagePath,
    'recordedAt': recordedAt.toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
  };
}

enum ReminderType {
  periodicService(
    'periodic_service',
    'Periyodik Yağ & Filtre Bakımı',
    defaultIntervalKm: 10000,
    defaultIntervalMonths: 12,
  ),
  tuvturkInspection(
    'tuvturk_inspection',
    'TÜVTÜRK Araç Muayenesi',
    defaultIntervalMonths: 24,
  ),
  trafficInsurance(
    'traffic_insurance',
    'Zorunlu Trafik Sigortası',
    defaultIntervalMonths: 12,
  ),
  kasko('kasko', 'Kasko Yenileme', defaultIntervalMonths: 12),
  mtv('mtv', 'MTV Taksit Ödemesi', defaultIntervalMonths: 6),
  timingBelt('timing_belt', 'Triger & Ağır Bakım', defaultIntervalKm: 90000),
  tireChange(
    'tire_change',
    'Lastik Değişimi / Kontrolü',
    defaultIntervalMonths: 6,
  ),
  custom('custom', 'Özel Hatırlatıcı');

  const ReminderType(
    this.code,
    this._label, {
    this.defaultIntervalKm,
    this.defaultIntervalMonths,
  });

  final String code;
  final String _label;
  String get label => tr(_label);

  /// Hazır başlık her zaman Türkçe saklanır, ekranda seçili dile çevrilir.
  String storedTitle(String title) {
    final String clean = title.trim();
    return clean.isEmpty || clean == label ? _label : clean;
  }

  String displayTitle(String stored) => stored == _label ? label : stored;
  final int? defaultIntervalKm;
  final int? defaultIntervalMonths;

  static ReminderType fromCode(String? raw) {
    for (final ReminderType t in ReminderType.values) {
      if (t.code == raw) return t;
    }
    return ReminderType.custom;
  }
}

class ReminderStatus {
  const ReminderStatus({
    required this.isOverdue,
    required this.isDueSoon,
    required this.summaryLabel,
    this.remainingKm,
    this.remainingDays,
  });

  final bool isOverdue;
  final bool isDueSoon;
  final String summaryLabel;
  final int? remainingKm;
  final int? remainingDays;

  /// Yalnızca sıralama içindir: km hedefini günle karşılaştırabilmek için
  /// günde ortalama 40 km varsayılır (yılda ~15.000 km). Ekranda gösterilmez.
  double get urgencyDays {
    final double byDate = remainingDays?.toDouble() ?? double.infinity;
    final double byKm = remainingKm == null
        ? double.infinity
        : remainingKm! / 40;
    return byDate < byKm ? byDate : byKm;
  }
}

class ServiceReminder {
  const ServiceReminder({
    required this.id,
    required this.vehicleId,
    required this.ownerId,
    required this.type,
    required this.title,
    required this.isCompleted,
    required this.createdAt,
    this.targetKm,
    this.targetDate,
    this.intervalKm,
    this.intervalMonths,
    this.notes,
  });

  final String id;
  final String vehicleId;
  final String ownerId;
  final ReminderType type;
  final String title;
  String get displayTitle => type.displayTitle(title);
  final int? targetKm;
  final DateTime? targetDate;
  final int? intervalKm;
  final int? intervalMonths;
  final bool isCompleted;
  final String? notes;
  final DateTime createdAt;

  factory ServiceReminder.fromMap(Map<String, Object?> map) {
    final Object? tKm = map['target_km'] ?? map['targetKm'];
    final Object? tDate = map['target_date'] ?? map['targetDate'];
    final Object? iKm = map['interval_km'] ?? map['intervalKm'];
    final Object? iMonths = map['interval_months'] ?? map['intervalMonths'];
    final Object? comp = map['is_completed'] ?? map['isCompleted'];

    return ServiceReminder(
      id: map['id']! as String,
      vehicleId: (map['vehicle_id'] ?? map['vehicleId'])! as String,
      ownerId: (map['owner_id'] ?? map['ownerId'])! as String,
      type: ReminderType.fromCode(map['type'] as String?),
      title: map['title']! as String,
      targetKm: tKm == null ? null : (tKm as num).toInt(),
      targetDate: (tDate is String && tDate.isNotEmpty)
          ? DateTime.tryParse(tDate)?.toLocal()
          : null,
      intervalKm: iKm == null ? null : (iKm as num).toInt(),
      intervalMonths: iMonths == null ? null : (iMonths as num).toInt(),
      isCompleted: switch (comp) {
        final bool b => b,
        final num n => n != 0,
        _ => false,
      },
      notes: map['notes'] as String?,
      createdAt: DateTime.parse(
        (map['created_at'] ?? map['createdAt'])! as String,
      ).toLocal(),
    );
  }

  ReminderStatus evaluate({
    required int currentOdometerKm,
    DateTime? referenceDate,
  }) {
    final DateTime now = referenceDate ?? DateTime.now();
    final int? remKm = targetKm != null
        ? (targetKm! - currentOdometerKm)
        : null;
    final int? remDays = targetDate != null
        // UTC: yaz saatine geçilen gün 23 saat sürer ve bir gün eksik sayılırdı
        ? DateTime.utc(
            targetDate!.year,
            targetDate!.month,
            targetDate!.day,
          ).difference(DateTime.utc(now.year, now.month, now.day)).inDays
        : null;

    final bool overdueKm = remKm != null && remKm <= 0;
    final bool overdueDays = remDays != null && remDays < 0;
    final bool isOverdue = overdueKm || overdueDays;

    final bool soonKm = remKm != null && remKm > 0 && remKm <= 1500;
    final bool soonDays = remDays != null && remDays >= 0 && remDays <= 30;
    final bool isDueSoon = !isOverdue && (soonKm || soonDays);

    final List<String> parts = <String>[];
    if (remKm != null) {
      if (remKm < 0) {
        parts.add(tr('{0} gecikti', <Object?>[TrFormatters.km(remKm.abs())]));
      } else if (remKm == 0) {
        parts.add(tr('Hedef KM doldu'));
      } else {
        parts.add(tr('{0} kaldı', <Object?>[TrFormatters.km(remKm)]));
      }
    }
    if (remDays != null) {
      if (remDays < 0) {
        parts.add(tr('{0} gün gecikti', <Object?>[remDays.abs()]));
      } else if (remDays == 0) {
        parts.add(tr('Bugün son gün'));
      } else {
        parts.add(tr('{0} gün kaldı', <Object?>[remDays]));
      }
    }

    return ReminderStatus(
      isOverdue: isOverdue,
      isDueSoon: isDueSoon,
      summaryLabel: parts.isEmpty ? tr('Planlandı') : parts.join(' • '),
      remainingKm: remKm,
      remainingDays: remDays,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'vehicleId': vehicleId,
    'ownerId': ownerId,
    'type': type.code,
    'title': title,
    'targetKm': targetKm,
    'targetDate': targetDate?.toIso8601String(),
    'intervalKm': intervalKm,
    'intervalMonths': intervalMonths,
    'isCompleted': isCompleted,
    'notes': notes,
    'createdAt': createdAt.toIso8601String(),
  };
}

/// V10 — Hatırlatıcı tamamlandığında bir sonraki hedefi hesaplar.
/// Tekrarlı ise yeni KM/tarih hedefi, değilse tamamlandı işareti döner.
class ReminderAdvance {
  const ReminderAdvance({
    required this.targetKm,
    required this.targetDate,
    required this.isCompleted,
  });

  final int? targetKm;
  final DateTime? targetDate;
  final bool isCompleted;

  static ReminderAdvance compute({
    required ServiceReminder reminder,
    required int currentOdometerKm,
    required DateTime now,
  }) {
    final int? intervalKm = reminder.intervalKm;
    final int? intervalMonths = reminder.intervalMonths;
    final bool kmRecurring = intervalKm != null && intervalKm > 0;
    final bool dateRecurring = intervalMonths != null && intervalMonths > 0;

    if (!kmRecurring && !dateRecurring) {
      return ReminderAdvance(
        targetKm: reminder.targetKm,
        targetDate: reminder.targetDate,
        isCompleted: true,
      );
    }

    final int? nextKm = kmRecurring
        ? currentOdometerKm + intervalKm
        : reminder.targetKm;
    DateTime? nextDate = reminder.targetDate;
    if (dateRecurring) {
      final DateTime base =
          reminder.targetDate != null && reminder.targetDate!.isAfter(now)
          ? reminder.targetDate!
          : now;
      nextDate = addMonthsClamped(base, intervalMonths);
    }
    return ReminderAdvance(
      targetKm: nextKm,
      targetDate: nextDate,
      isCompleted: false,
    );
  }

  /// 31 Ocak + 1 ay = 28/29 Şubat (Dart'ın 3 Mart'a taşmasını engeller).
  static DateTime addMonthsClamped(DateTime base, int months) {
    final int totalMonths = base.month - 1 + months;
    final int year = base.year + totalMonths ~/ 12;
    final int month = totalMonths % 12 + 1;
    final int lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(
      year,
      month,
      base.day > lastDay ? lastDay : base.day,
      base.hour,
      base.minute,
    );
  }
}
