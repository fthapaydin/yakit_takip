import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/core/config/app_config.dart';

void main() {
  group('V7 Güvenlik sertleştirmesi', () {
    test(
      'uzak sunucu adresi HTTPS olmalı (yalnızca yerel/emülatör için HTTP)',
      () {
        expect(
          AppConfig.validateApiBaseUrl('https://api.ornek.com/api/v1'),
          isNull,
        );
        expect(
          AppConfig.validateApiBaseUrl('http://10.0.2.2:4000/api/v1'),
          isNull,
        );
        expect(
          AppConfig.validateApiBaseUrl('http://api.ornek.com/api/v1'),
          isNotNull,
        );
        expect(AppConfig.validateApiBaseUrl('api.ornek.com'), isNotNull);
        expect(AppConfig.validateApiBaseUrl(''), isNotNull);
      },
    );

    test('mağaza sürümü sunucu seçeneğini ancak adres yazılıysa gösterir', () {
      bool shown({required bool release, required bool address}) =>
          AppConfig.offersServer(releaseMode: release, addressBuiltIn: address);
      expect(shown(release: true, address: false), isFalse);
      expect(shown(release: true, address: true), isTrue);
      expect(shown(release: false, address: false), isTrue);
    });
  });
}
