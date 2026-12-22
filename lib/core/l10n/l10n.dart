import 'en.dart';

/// Uygulamanın dilleri. Adlar kendi dillerinde gösterilir.
enum AppLanguage {
  turkish('tr', 'Türkçe'),
  english('en', 'English');

  const AppLanguage(this.code, this.nativeName);

  final String code;
  final String nativeName;

  static AppLanguage? fromCode(String? code) {
    for (final AppLanguage l in AppLanguage.values) {
      if (l.code == code) return l;
    }
    return null;
  }
}

/// Seçili dil. Doğrulayıcılar ve rapor üreticileri de metin yazdığı için
/// widget ağacından bağımsızdır; yalnızca `languageProvider` değiştirir.
abstract final class L10n {
  static AppLanguage current = AppLanguage.turkish;

  static bool get isEnglish => current == AppLanguage.english;
}

final RegExp _slot = RegExp(r'\{(\d)(?:\|([^|}]*)\|([^|}]*))?\}');

/// Metnin seçili dildeki karşılığı. Anahtar Türkçe metnin kendisidir.
///
/// `{0}` yerine [args] içindeki değer gelir; `{0|day|days}` sayıya göre
/// tekil veya çoğul biçimi seçer. Karşılığı olmayan metin Türkçe kalır.
String tr(String source, [List<Object?> args = const <Object?>[]]) {
  final String text = L10n.isEnglish ? (kEnglish[source] ?? source) : source;
  return args.isEmpty ? text : _fill(text, args);
}

/// Sunucunun Türkçe iletisinin seçili dildeki karşılığı. İçindeki sayılar
/// `{0}`, `{1}` yuvalarına, baştaki alan adı `{field}` yuvasına ayrılır.
/// Bilinmeyen ileti olduğu gibi kalır.
String trServer(String message) {
  if (!L10n.isEnglish) return message;
  final String? exact = kEnglish[message] ?? kEnglishServer[message];
  if (exact != null) return exact;

  final List<String> numbers = <String>[];
  final String key = message.replaceAllMapped(RegExp(r'\d+'), (Match m) {
    numbers.add(m[0]!);
    return '{${numbers.length - 1}}';
  });
  final String? pattern = kEnglishServer[key];
  if (pattern != null) return _fill(pattern, numbers);

  for (final MapEntry<String, String> f in kEnglishServerFields.entries) {
    if (!key.startsWith('${f.key} ')) continue;
    final String? text =
        kEnglishServer['{field}${key.substring(f.key.length)}'];
    if (text != null) {
      return _fill(text.replaceFirst('{field}', f.value), numbers);
    }
  }
  return message;
}

String _fill(String text, List<Object?> args) {
  return text.replaceAllMapped(_slot, (Match m) {
    final int index = int.parse(m[1]!);
    if (index >= args.length) return m[0]!;
    final String value = '${args[index]}';
    if (m[2] == null) return value;
    return value == '1' ? m[2]! : m[3]!;
  });
}
