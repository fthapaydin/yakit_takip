import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/core/formatters/tr_formatters.dart';
import 'package:yakit_takip/core/formatters/tr_input_formatters.dart';
import 'package:yakit_takip/core/l10n/en.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';

/// Kaynaktaki tüm `tr('...')` anahtarları.
Set<String> _usedKeys() {
  final RegExp call = RegExp(
    r"""\btr\(\s*((?:(?:'(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*")\s*)+)""",
  );
  final RegExp part = RegExp(
    r"""\x27((?:[^\x27\\]|\\.)*)\x27|\x22((?:[^\x22\\]|\\.)*)\x22""",
  );
  return <String>{
    for (final File f
        in <String>['lib', 'webapp/src']
            .expand((String d) => Directory(d).listSync(recursive: true))
            .whereType<File>()
            .where((File f) => RegExp(r'\.(dart|tsx?)$').hasMatch(f.path)))
      for (final RegExpMatch m in call.allMatches(f.readAsStringSync()))
        part
            .allMatches(m[1]!)
            .map((RegExpMatch p) => p[1] ?? p[2]!)
            .join()
            .replaceAll(r'\n', '\n')
            .replaceAll(r'\$', r'$'),
  };
}

TextEditingValue _type(TextInputFormatter f, String text) {
  TextEditingValue v = TextEditingValue.empty;
  for (final String ch in text.split('')) {
    final String next = v.text + ch;
    v = f.formatEditUpdate(
      v,
      TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      ),
    );
  }
  return v;
}

void main() {
  tearDown(() => L10n.current = AppLanguage.turkish);

  test('koddaki her metnin İngilizcesi var, kullanılmayan çeviri yok', () {
    final Set<String> used = _usedKeys();
    expect(used.length, greaterThan(300));
    expect(used.difference(kEnglish.keys.toSet()), isEmpty);
    // Sabit etiketler (kategori, yakıt türü) enum'dan tr(_label) ile gelir
    final String source = Directory('lib/domain/entities')
        .listSync()
        .whereType<File>()
        .map((File f) => f.readAsStringSync())
        .join();
    expect(
      kEnglish.keys.where(
        (String k) => !used.contains(k) && !source.contains("'$k'"),
      ),
      isEmpty,
    );
  });

  test('yer tutucular çeviride korunur', () {
    final RegExp slot = RegExp(r'\{(\d)');
    Set<String> slots(String s) =>
        slot.allMatches(s).map((RegExpMatch m) => m[1]!).toSet();
    for (final MapEntry<String, String> e in <MapEntry<String, String>>[
      ...kEnglish.entries,
      ...kEnglishServer.entries,
    ]) {
      expect(slots(e.value), slots(e.key), reason: e.key);
      expect(e.value, isNot(matches(RegExp('[çğışÇĞİŞ]'))), reason: e.key);
    }
  });

  test('tekil, çoğul ve bilinmeyen metin', () {
    L10n.current = AppLanguage.english;
    expect(tr('{0} gün kaldı', <Object?>[1]), '1 day left');
    expect(tr('{0} gün kaldı', <Object?>[3]), '3 days left');
    expect(tr('Bilinmeyen sunucu iletisi'), 'Bilinmeyen sunucu iletisi');
    L10n.current = AppLanguage.turkish;
    expect(tr('{0} gün kaldı', <Object?>[3]), '3 gün kaldı');
  });

  test('sunucunun her iletisinin İngilizcesi var', () {
    L10n.current = AppLanguage.english;
    final String server = <String>[
      'app',
      'security',
      'demo',
    ].map((String f) => File('backend/src/$f.ts').readAsStringSync()).join();
    final RegExp call = RegExp(
      r"""(?:HttpError\(\d+,|error:|return)\s*(?:\x27([^\x27\n]+)\x27|`([^`]+)`)""",
    );
    final Set<String> messages = <String>{
      for (final RegExpMatch m in call.allMatches(server))
        if ((m[1] ?? m[2]!).contains(' '))
          (m[1] ?? m[2]!)
              .replaceFirst(r'${field}', 'Not')
              .replaceAll(RegExp(r'\$\{[^}]+\}'), '48516'),
    };
    expect(messages.length, greaterThan(50));
    expect(
      messages.where((String m) => trServer(m) == m),
      isEmpty,
      reason: 'en.dart içindeki kEnglishServer eksik',
    );

    final RegExp field = RegExp(
      r'(?:optText|optInt|parseDate)\([^\n]*?\x27([^\x27\n]+)\x27',
    );
    final Set<String> fields = field
        .allMatches(server)
        .map((RegExpMatch m) => m[1]!)
        .toSet();
    expect(fields.length, greaterThan(10));
    expect(fields.difference(kEnglishServerFields.keys.toSet()), isEmpty);
  });

  test('sayı ve alan adı içeren sunucu iletisi', () {
    const String km =
        'Girilen kilometre (100), önceki kayıttan (48516) büyük olmalıdır.';
    expect(trServer(km), km);
    L10n.current = AppLanguage.english;
    expect(
      trServer(km),
      'The odometer (100) must be higher than the previous record (48516).',
    );
    expect(
      trServer('İstasyon adı en fazla 80 karakter olabilir.'),
      'Station name can be at most 80 characters.',
    );
    expect(trServer('Bilinmeyen 5 ileti'), 'Bilinmeyen 5 ileti');
  });

  group('İngilizce sayı ve tarih', () {
    setUp(() => L10n.current = AppLanguage.english);

    test('gösterim', () {
      expect(TrFormatters.currency(1234567.5), '₺1,234,567.50');
      expect(TrFormatters.currency(-12), '-₺12.00');
      expect(TrFormatters.unitPrice(46.9), '₺46.90/L');
      expect(TrFormatters.costPerKm(3.31), '₺3.31/km');
      expect(TrFormatters.km(48516), '48,516 km');
      expect(TrFormatters.shortDate(DateTime(2026, 12, 2)), '02 Dec 2026');
      expect(TrFormatters.monthYear(DateTime(2026, 8)), 'August 2026');
    });

    test('okuma', () {
      expect(TrFormatters.parseDecimal('1,993.25'), 1993.25);
      expect(TrFormatters.parseDecimal('46.859'), 46.859);
      expect(TrFormatters.parseDecimal('₺12.50'), 12.5);
      expect(TrFormatters.parseInteger('48,516'), 48516);
    });

    test('yazarken', () {
      final TrDecimalInputFormatter f = TrDecimalInputFormatter();
      expect(_type(f, '1993.25').text, '1,993.25');
      expect(_type(TrIntegerInputFormatter(), '48516').text, '48,516');
    });
  });

  test('yazarken Türkçe biçim değişmedi', () {
    final TrDecimalInputFormatter f = TrDecimalInputFormatter();
    expect(_type(f, '1993,25').text, '1.993,25');
    expect(_type(f, '46.9').text, '46,9');
  });

  test('hazır başlık dilden bağımsız saklanır', () {
    const ReminderType type = ReminderType.periodicService;
    final String turkish = type.label;
    L10n.current = AppLanguage.english;
    expect(type.label, 'Oil and filter service');
    expect(type.storedTitle(type.label), turkish);
    expect(type.displayTitle(turkish), 'Oil and filter service');
    expect(type.storedTitle(' My reminder '), 'My reminder');
    expect(type.displayTitle('My reminder'), 'My reminder');
  });
}
