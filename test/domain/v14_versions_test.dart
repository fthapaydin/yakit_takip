import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/domain/entities/app_release.dart';
import 'package:yakit_takip/domain/services/release_notes.dart';

void main() {
  test('pubspec, kAppVersion ve sürüm notları aynı sürümü söyler', () {
    final String pubspec = File('pubspec.yaml').readAsStringSync();
    final String raw = RegExp(
      r'^version:\s*(\S+)',
      multiLine: true,
    ).firstMatch(pubspec)![1]!;
    expect(AppVersion.tryParse(raw), kAppVersion);

    final List<AppRelease> all = appReleases;
    expect(all.first.version, kAppVersion);
    for (int i = 1; i < all.length; i++) {
      expect(all[i].version < all[i - 1].version, isTrue);
    }
    expect(all.every((AppRelease r) => r.changes.isNotEmpty), isTrue);
  });

  test('sürümler sayı olarak karşılaştırılır', () {
    expect(const AppVersion(1, 9, 0) < const AppVersion(1, 10, 0), isTrue);
    expect(AppVersion.tryParse('1.2.3+45'), const AppVersion(1, 2, 3));
    for (final Object? bad in <Object?>[
      null,
      3,
      '',
      '1.2',
      'v1.2.3',
      '1.2.x',
    ]) {
      expect(AppVersion.tryParse(bad), isNull, reason: '$bad');
    }
  });

  test('açılışta hangi ekran', () {
    StartStep step(AppVersion? seen, bool signedIn) =>
        startStep(lastSeen: seen, signedIn: signedIn);
    expect(step(null, false), StartStep.intro);
    expect(step(null, true), StartStep.whatsNew);
    expect(step(const AppVersion(1, 0, 0), true), StartStep.whatsNew);
    expect(step(kAppVersion, false), StartStep.none);
    // Eski sürüme dönen kullanıcıya bir şey gösterilmez
    expect(step(const AppVersion(99, 0, 0), true), StartStep.none);
    expect(releasesAfter(kAppVersion), isEmpty);
    expect(releasesAfter(null).length, appReleases.length);
  });

  group('sunucu yanıtı', () {
    const AppVersion current = AppVersion(1, 1, 0);
    AppUpdate? check(Object? latest, Object? minimum) => AppUpdate.evaluate(
      <String, Object?>{'latest': latest, 'minimum': minimum},
      current: current,
    );

    test('güncel veya bozuk', () {
      expect(check('1.1.0', null), isNull);
      expect(check('1.0.0', '1.0.0'), isNull);
      expect(check(null, null), isNull);
      expect(check('yeni', 7), isNull);
      expect(AppUpdate.evaluate(<String, Object?>{}, current: current), isNull);
    });

    test('isteğe bağlı ve zorunlu', () {
      expect(check('1.2.0', '1.1.0')!.required, isFalse);
      expect(check('1.2.0', null)!.required, isFalse);
      expect(check('1.3.0', '1.2.0')!.required, isTrue);
      // Yalnızca en düşük sürüm verildiyse gösterilecek sürüm odur
      expect(check(null, '1.2.0')!.latest, const AppVersion(1, 2, 0));
    });
  });

  test('adres yoksa kontrol kapalı, düz http kabul edilmez', () {
    expect(const AppConfig().versionCheckUrl, isNull);
    const AppConfig remote = AppConfig(
      mode: DataBackendMode.remoteApi,
      apiBaseUrl: 'https://ornek.test/api/v1',
    );
    expect(remote.versionCheckUrl, 'https://ornek.test/api/v1/app-version');
    expect(
      remote.copyWith(apiBaseUrl: 'http://ornek.test/api/v1').versionCheckUrl,
      isNull,
    );
    expect(AppConfig.storeUrl(isIOS: true), isNull);
    expect(
      '${AppConfig.storeUrl(isIOS: false)}',
      'https://play.google.com/store/apps/details?id=com.yakittakip.yakit_takip',
    );
  });
}
