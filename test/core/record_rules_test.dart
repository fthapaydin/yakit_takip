import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/core/validators/input_limits.dart';
import 'package:yakit_takip/core/validators/record_rules.dart';
import 'package:yakit_takip/domain/entities/app_user.dart';

/// `$repeat` ve `$days` yer tutucularını açar.
Object? _expand(Object? v) {
  if (v is! Map<String, Object?>) return v;
  if (v[r'$repeat'] case <Object?>[final String text, final int n]) {
    return text * n;
  }
  if (v[r'$days'] case final num days) {
    return DateTime.now()
        .add(Duration(minutes: (days * 1440).round()))
        .toUtc()
        .toIso8601String();
  }
  return v;
}

void main() {
  tearDown(() => L10n.current = AppLanguage.turkish);

  // Aynı dosyayı web ve sunucu testleri de çalıştırır
  final List<Object?> cases = jsonDecode(
    File('specs/cases/record_cases.json').readAsStringSync(),
  ) as List<Object?>;
  for (final Object? raw in cases) {
    final Map<String, Object?> c = raw! as Map<String, Object?>;
    test('${c['kind']}: ${c['name']}', () {
      final Map<String, Object?> body = (c['value']! as Map<String, Object?>)
          .map(
            (String k, Object? v) => MapEntry<String, Object?>(k, _expand(v)),
          );
      Map<String, Object?> run() =>
          RecordRules.check(c['kind']! as String, body);
      if (c['ok']! as bool) {
        final Map<String, Object?> clean = run();
        (c['clean'] as Map<String, Object?>? ?? const <String, Object?>{})
            .forEach((String k, Object? v) => expect(clean[k], v));
        return;
      }
      String message() {
        try {
          run();
        } on AppException catch (e) {
          return e.message;
        }
        fail('kabul edildi');
      }

      final String turkish = message();
      L10n.current = AppLanguage.english;
      expect(message(), isNot(turkish), reason: 'çevirisi yok');
    });
  }

  test('hesap sınırı dolunca hangi sınır olduğu yazılır', () {
    for (final MapEntry<String, int> e in InputLimits.records.entries) {
      RecordRules.checkCount(e.key, e.value - 1);
      expect(
        () => RecordRules.checkCount(e.key, e.value),
        throwsA(
          isA<RecordLimitException>().having(
            (RecordLimitException x) => x.message,
            'ileti',
            contains('${e.value}'),
          ),
        ),
      );
    }
  });
}
