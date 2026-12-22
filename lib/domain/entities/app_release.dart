/// `1.2.0` biçiminde sürüm. Derleme numarası (`+3`) karşılaştırmaya girmez.
class AppVersion implements Comparable<AppVersion> {
  const AppVersion(this.major, this.minor, this.patch);

  final int major;
  final int minor;
  final int patch;

  static final RegExp _format = RegExp(
    r'^(\d{1,4})\.(\d{1,4})\.(\d{1,4})(?:\+\d+)?$',
  );

  static AppVersion? tryParse(Object? raw) {
    if (raw is! String) return null;
    final RegExpMatch? m = _format.firstMatch(raw.trim());
    if (m == null) return null;
    return AppVersion(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  @override
  int compareTo(AppVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  bool operator <(AppVersion other) => compareTo(other) < 0;
  bool operator >(AppVersion other) => compareTo(other) > 0;

  @override
  bool operator ==(Object other) =>
      other is AppVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => '$major.$minor.$patch';
}

/// Bir sürümde kullanıcının göreceği değişiklikler.
class AppRelease {
  const AppRelease({
    required this.version,
    required this.date,
    required this.changes,
  });

  final AppVersion version;
  final DateTime date;

  /// (başlık, tek cümlelik açıklama)
  final List<(String, String)> changes;
}

/// Mağazada bekleyen yeni sürüm.
class AppUpdate {
  const AppUpdate({required this.latest, required this.required});

  final AppVersion latest;

  /// Yüklü sürüm artık desteklenmiyor; güncellemeden devam edilemez.
  final bool required;

  /// Sunucu yanıtını değerlendirir; güncelleme yoksa veya yanıt anlaşılmazsa
  /// null döner.
  static AppUpdate? evaluate(
    Map<String, Object?> json, {
    required AppVersion current,
  }) {
    final AppVersion? minimum = AppVersion.tryParse(json['minimum']);
    AppVersion? latest = AppVersion.tryParse(json['latest']);
    if (minimum != null && (latest == null || latest < minimum)) {
      latest = minimum;
    }
    if (latest == null || !(current < latest)) return null;
    return AppUpdate(
      latest: latest,
      required: minimum != null && current < minimum,
    );
  }
}
