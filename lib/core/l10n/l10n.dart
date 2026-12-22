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
  final String text = L10n.isEnglish
      ? (kEnglish[source] ?? kEnglishServer[source] ?? source)
      : source;
  if (args.isEmpty) return text;
  return text.replaceAllMapped(_slot, (Match m) {
    final int index = int.parse(m[1]!);
    if (index >= args.length) return m[0]!;
    final String value = '${args[index]}';
    if (m[2] == null) return value;
    return value == '1' ? m[2]! : m[3]!;
  });
}
