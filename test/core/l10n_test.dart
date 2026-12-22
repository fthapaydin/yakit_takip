import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/core/formatters/tr_formatters.dart';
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
        in Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((File f) => f.path.endsWith('.dart')))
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
    for (final MapEntry<String, String> e in kEnglish.entries) {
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
