// ignore_for_file: avoid_print, depend_on_referenced_packages
/// `flutter_test` yerine geçer: telefonun kural testleri web derleyicisiyle
/// JS'e çevrilip çalışır (`npm run test:rules`).
library;

import 'dart:async';

import 'package:matcher/matcher.dart';

export 'package:matcher/matcher.dart';

typedef TestBody = FutureOr<void> Function();
final List<(String, TestBody)> _tests = <(String, TestBody)>[];
final List<TestBody> _setUps = <TestBody>[];
final List<TestBody> _tearDowns = <TestBody>[];
String _group = '';

void test(String name, TestBody body) {
  final List<TestBody> before = List<TestBody>.of(_setUps);
  final List<TestBody> after = List<TestBody>.of(_tearDowns);
  _tests.add((
    '$_group$name',
    () async {
      for (final TestBody f in before) {
        await f();
      }
      try {
        await body();
      } finally {
        for (final TestBody f in after) {
          await f();
        }
      }
    },
  ));
}

void group(String name, void Function() body) {
  final String outer = _group;
  final int before = _setUps.length;
  final int after = _tearDowns.length;
  _group = '$outer$name ';
  body();
  _group = outer;
  _setUps.length = before;
  _tearDowns.length = after;
}

void setUp(TestBody body) => _setUps.add(body);
void tearDown(TestBody body) => _tearDowns.add(body);

void expect(Object? actual, Object? expected, {String? reason}) {
  final Matcher matcher = wrapMatcher(expected);
  final Map<Object?, Object?> state = <Object?, Object?>{};
  if (matcher.matches(actual, state)) return;
  throw StateError(
    'beklenen: ${matcher.describe(StringDescription())}\n'
    'gelen: $actual ${reason ?? ''}',
  );
}

/// Çağrılan işlevin fırlattığı hatayı denetler.
Matcher throwsA(Object? matcher) => _Throws(wrapMatcher(matcher));

class _Throws extends Matcher {
  _Throws(this.inner);
  final Matcher inner;

  @override
  Description describe(Description d) =>
      d.add('hata: ').addDescriptionOf(inner);

  @override
  bool matches(Object? item, Map<Object?, Object?> state) {
    try {
      (item! as Function)();
    } catch (e) {
      return inner.matches(e, state);
    }
    return false;
  }
}

/// Bir test bile düşerse süreç hata koduyla biter.
Future<void> runAll() async {
  int failed = 0;
  for (final (String name, TestBody body) in _tests) {
    try {
      await body();
    } catch (e) {
      failed++;
      print('✖ $name\n$e');
    }
  }
  print('${_tests.length - failed} geçti, $failed kaldı');
  if (failed > 0 || _tests.isEmpty) throw StateError('test');
}
