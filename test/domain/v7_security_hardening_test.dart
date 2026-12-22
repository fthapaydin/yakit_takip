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
  });
}
