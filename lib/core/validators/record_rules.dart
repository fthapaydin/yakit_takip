import '../../domain/entities/app_user.dart';
import '../../domain/entities/vehicle.dart';
import '../l10n/l10n.dart';
import 'input_limits.dart';

/// Hesabın kayıt sayısı sınırı doldu. İçe aktarma bu hatada durur.
class RecordLimitException extends AppException {
  RecordLimitException(super.message);
}

/// Kayıtların kabul kuralları (spec 20 §2). Telefon deposu yazmadan, web
/// göndermeden önce çağırır; sunucu aynı kuralları kendisi uygular. Alan
/// adları sunucunun istek gövdesiyle aynıdır, iletiler de sunucununkilerdir.
abstract final class RecordRules {
  static const int maxKm = 9999999;
  static const double maxAmount = 10000000;

  static final RegExp _hidden = RegExp(
    '[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F-\u009F'
    '\u200B\u200E\u200F\u202A-\u202E\u2060-\u2069\uFEFF]',
  );
  static final RegExp _breaks = RegExp('[\r\n\t\u2028\u2029]+');
  static final RegExp _plate = RegExp(
    r'^[\p{L}\p{N}][\p{L}\p{N} -]{2,14}[\p{L}\p{N}]$',
    unicode: true,
  );
  static final RegExp _phone = RegExp(r'^[0-9+()\-./ ]+$');

  /// Görünmeyen denetim ve yazı yönü karakterlerini atar.
  static String clean(String raw, {bool multiline = false}) {
    final String visible = raw.replaceAll(_hidden, '');
    return (multiline
            ? visible.replaceAll('\r\n', '\n')
            : visible.replaceAll(_breaks, ' '))
        .trim();
  }

  /// Temizlenmiş gövdeyi döner, kurala uymazsa [AppException] fırlatır.
  static Map<String, Object?> check(
    String kind,
    Map<String, Object?> body, {
    DateTime? now,
  }) {
    final _Reader r = _Reader(body, now ?? DateTime.now());
    switch (kind) {
      case 'vehicle':
        final String name = r.required('name');
        final String plate = r.required('plate').toUpperCase();
        if (name.length < 2 ||
            name.length > InputLimits.vehicleName ||
            !_plate.hasMatch(plate)) {
          _fail('Araç adı (2-60) ve plaka (4-16 karakter) zorunludur.');
        }
        r.out['plate'] = plate;
        final Object? type = r.out['vehicleType'];
        if (type != null &&
            !VehicleKind.values.any((VehicleKind k) => k.code == type)) {
          _fail('Geçersiz araç türü.');
        }
        r.number(
          'initialKm',
          0,
          maxKm,
          'Başlangıç kilometresi 0 ile 9.999.999 arasında tam sayı olmalıdır.',
          whole: true,
        );
        r.number(
          'tankCapacityLiters',
          2,
          1500,
          'Depo kapasitesi 2 ile 1.500 L arasında olmalıdır.',
          optional: true,
        );
        r.number(
          'monthlyBudget',
          1,
          maxAmount,
          'Aylık bütçe 1,00 ₺ ile 10.000.000,00 ₺ arasında olmalıdır.',
          optional: true,
        );
      case 'driver':
        final int length = r.required('fullName').length;
        if (length < 2 || length > InputLimits.personName) {
          _fail('Şoför adı 2 ile 80 karakter arasında olmalıdır.');
        }
        final String? phone = r.text('phone', InputLimits.phone, 'Telefon');
        if (phone != null && !_phone.hasMatch(phone)) {
          _fail('Telefon yalnızca rakam, boşluk ve + ( ) - . / içerebilir.');
        }
        r.text('note', InputLimits.driverNote, 'Not');
      case 'fuel':
        r.number(
          'odometerKm',
          0,
          maxKm,
          'Kilometre 0 ile 9.999.999 arasında tam sayı olmalıdır.',
          whole: true,
        );
        r.number(
          'liters',
          0.5,
          1500,
          'Yakıt miktarı 0,50 L ile 1.500,00 L arasında olmalıdır.',
        );
        r.number(
          'pricePerLiter',
          1,
          500,
          'Birim fiyat 1,00 ₺ ile 500,00 ₺ arasında olmalıdır.',
        );
        r.number(
          'totalCost',
          1,
          maxAmount,
          'Toplam tutar 1,00 ₺ ile 10.000.000,00 ₺ arasında olmalıdır.',
        );
        final String? type = r.text('fuelSubType', 32, 'Yakıt alt türü');
        if (type != null &&
            !const <String>{'lpg', 'gasoline', 'electric'}.contains(type)) {
          _fail('Geçersiz yakıt türü.');
        }
        r.text('stationName', InputLimits.station, 'İstasyon adı');
        r.text('notes', InputLimits.notes, 'Not', multiline: true);
        r.date('recordedAt', 'Kayıt tarihi');
      case 'expense':
        final int length = r.required('title').length;
        if (length < 1 || length > InputLimits.title) {
          _fail('Masraf başlığı 1-80 karakter olmalıdır.');
        }
        r.number(
          'amount',
          1,
          maxAmount,
          'Tutar 1,00 ₺ ile 10.000.000,00 ₺ arasında olmalıdır.',
        );
        r.integer('odometerKm', 0, maxKm, 'Kilometre');
        r.text('notes', InputLimits.notes, 'Not', multiline: true);
        final DateTime at = r.date('recordedAt', 'Masraf tarihi') ?? r.now;
        if (at.isBefore(r.now.subtract(const Duration(days: 3650)))) {
          _fail('Masraf tarihi en fazla 10 yıl geriye girilebilir.');
        }
      case 'reminder':
        final int length = r.required('title').length;
        final int? km = r.integer('targetKm', 0, maxKm, 'Hedef KM');
        final DateTime? date = r.date(
          'targetDate',
          'Hedef tarih',
          ahead: const Duration(days: 3650),
        );
        if (length < 1 ||
            length > InputLimits.title ||
            (km == null && date == null)) {
          _fail('Hatırlatıcı başlığı ve hedef KM veya tarih zorunludur.');
        }
        r.integer('intervalKm', 100, 500000, 'KM aralığı');
        r.integer('intervalMonths', 1, 120, 'Ay aralığı');
        r.text('notes', InputLimits.notes, 'Not', multiline: true);
      case 'glovebox':
        for (final String key in const <String>[
          'engine_oil_spec',
          'oil_capacity_liters',
          'tire_size_pressure',
          'battery_install_date',
          'insurance_policy_no',
          'kasko_policy_no',
          'roadside_phone',
        ]) {
          r.text(key, InputLimits.glovebox, 'Torpido bilgisi');
        }
        r.text(
          'part_codes_notes',
          InputLimits.gloveboxNotes,
          'Torpido bilgisi',
          multiline: true,
        );
        r.integer('tire_mounted_at_km', 0, maxKm, 'Kilometre');
      default:
        throw ArgumentError(kind);
    }
    return r.out;
  }

  /// Hesapta [existing] kayıt varken bir yenisi eklenebilir mi?
  static void checkCount(String kind, int existing) {
    final int max = InputLimits.records[kind]!;
    if (existing < max) return;
    throw RecordLimitException(
      trServer(switch (kind) {
        'vehicles' => 'En fazla $max araç eklenebilir.',
        'drivers' => 'En fazla $max sürücü eklenebilir.',
        'fuelEntries' =>
          'En fazla $max yakıt kaydı tutulabilir. Eski kayıtları yedekleyip silin.',
        'expenses' =>
          'En fazla $max gider tutulabilir. Eski kayıtları yedekleyip silin.',
        _ => 'En fazla $max hatırlatıcı tutulabilir. Tamamlananları silin.',
      }),
    );
  }
}

Never _fail(String message) => throw AppException(trServer(message));

class _Reader {
  _Reader(Map<String, Object?> body, this.now)
    : out = Map<String, Object?>.of(body);

  final Map<String, Object?> out;
  final DateTime now;

  String required(String key) => text(key, null, '') ?? '';

  String? text(String key, int? max, String field, {bool multiline = false}) {
    final Object? raw = out[key];
    if (raw == null) return null;
    if (raw is! String) _fail('Geçersiz metin.');
    final String value = RecordRules.clean(raw, multiline: multiline);
    if (max != null && value.length > max) {
      _fail('$field en fazla $max karakter olabilir.');
    }
    out[key] = value.isEmpty ? null : value;
    return out[key] as String?;
  }

  void number(
    String key,
    num min,
    num max,
    String message, {
    bool whole = false,
    bool optional = false,
  }) {
    final Object? raw = out[key];
    if (raw == null && optional) return;
    if (raw is! num ||
        !raw.isFinite ||
        raw < min ||
        raw > max ||
        (whole && raw != raw.roundToDouble())) {
      _fail(message);
    }
  }

  int? integer(String key, int min, int max, String field) {
    number(
      key,
      min,
      max,
      '$field $min ile $max arasında tam sayı olmalıdır.',
      whole: true,
      optional: true,
    );
    return (out[key] as num?)?.toInt();
  }

  DateTime? date(
    String key,
    String field, {
    Duration ahead = const Duration(hours: 24),
  }) {
    final Object? raw = out[key];
    if (raw == null) return null;
    final DateTime? value = raw is String ? DateTime.tryParse(raw) : null;
    if (value == null) _fail('$field geçerli bir tarih değil.');
    if (value.isAfter(now.add(ahead))) _fail('$field gelecekte olamaz.');
    if (value.toUtc().year < 1980) _fail('$field çok eski.');
    return value;
  }
}
