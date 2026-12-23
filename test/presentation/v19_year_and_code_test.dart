import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/core/theme/app_theme.dart';
import 'package:yakit_takip/domain/entities/app_user.dart';
import 'package:yakit_takip/domain/services/year_summary.dart';
import 'package:yakit_takip/presentation/providers/auth_provider.dart';
import 'package:yakit_takip/presentation/screens/auth/verify_email_screen.dart';
import 'package:yakit_takip/presentation/widgets/year_card.dart';

class _Waiting extends AuthController {
  static final List<String> calls = <String>[];
  @override
  AuthState build() => const AuthState(isInitializing: false);
  @override
  Future<bool> verifyEmail({
    required String ticket,
    required String code,
  }) async {
    calls.add('$ticket:$code');
    return false;
  }
}

void main() {
  setUpAll(() async {
    final FontLoader inter = FontLoader('Inter');
    for (final String w in <String>['Regular', 'SemiBold', 'Bold']) {
      inter.addFont(rootBundle.load('assets/fonts/Inter-$w.ttf'));
    }
    await inter.load();
  });
  setUp(() => L10n.current = AppLanguage.turkish);

  testWidgets('yıl görseli uzun ad ve büyük tutarla da çizilir', (
    WidgetTester tester,
  ) async {
    const YearSummary y = YearSummary(
      year: 2026,
      vehicleName:
          'Mercedes-Benz Sprinter 519 CDI Uzun Şasi Yüksek Tavan Panelvan',
      unit: 'L',
      distanceKm: 148250,
      fills: 212,
      liters: 18250.4,
      fuelCost: 9250000.25,
      expenseCost: 740000,
      consumption: 11.4,
      topMonth: 11,
      topMonthCost: 1250000.75,
      topStation: 'Petrol Ofisi Kuzey Marmara Otoyolu Dinlenme Tesisi',
      topStationFills: 31,
    );
    await tester.runAsync(() async {
      final Uint8List png = await renderYearImage(y);
      final ui.Codec codec = await ui.instantiateImageCodec(png);
      final ui.Image image = (await codec.getNextFrame()).image;
      expect(<int>[image.width, image.height], <int>[1080, 1350]);
      final String? shots = Platform.environment['SHOTS'];
      if (shots != null) {
        File('$shots/tel-yil-gorseli.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png);
      }
    });
  });

  testWidgets('kod ekranı: eksik kod gönderilmez, büyük yazıda taşmaz', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authControllerProvider.overrideWith(_Waiting.new)],
        child: MaterialApp(
          theme: AppTheme.light(),
          builder: (BuildContext c, Widget? child) => MediaQuery(
            data: MediaQuery.of(c)
                .copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: const VerifyEmailScreen(
            pending: EmailCodeRequired(
              ticket: 't',
              email: 'uzun.bir.adres@ornek-kurum.com.tr',
              minutes: 15,
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField), '12a3');
    await tester.tap(find.text('Doğrula'));
    await tester.pump();
    expect(find.text('6 haneyi yazın.'), findsOneWidget);
    expect(_Waiting.calls, isEmpty);
    await tester.enterText(find.byType(TextFormField), '1234567');
    await tester.tap(find.text('Doğrula'));
    await tester.pump();
    expect(_Waiting.calls, <String>['t:123456']);
    expect(tester.takeException(), isNull);
  });
}
