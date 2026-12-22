import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yakit_takip/core/formatters/tr_formatters.dart';
import 'package:yakit_takip/core/theme/app_theme.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/presentation/providers/auth_provider.dart';
import 'package:yakit_takip/presentation/providers/fleet_provider.dart';
import 'package:yakit_takip/presentation/screens/analytics/calculator_view.dart';
import 'package:yakit_takip/presentation/widgets/fuel_entry_row.dart';
import 'package:yakit_takip/presentation/widgets/kontak_widgets.dart';

ServiceReminder _reminder(String id, {int? km, int? days}) => ServiceReminder(
  id: id,
  vehicleId: 'v',
  ownerId: 'o',
  type: ReminderType.custom,
  title: id,
  targetKm: km,
  targetDate: days == null ? null : DateTime.now().add(Duration(days: days)),
  isCompleted: false,
  createdAt: DateTime(2026),
);

Vehicle _vehicle(String id, {double? tank, FuelType type = FuelType.diesel}) =>
    Vehicle(
      id: id,
      ownerId: 'o',
      name: 'Test',
      plate: '34ABC123',
      fuelType: type,
      initialKm: 1000,
      tankCapacityLiters: tank,
      createdAt: DateTime(2026),
    );

Widget _app(Widget child, {ThemeData? theme}) => MaterialApp(
  theme: theme ?? AppTheme.light(),
  home: Scaffold(body: child),
);

void main() {
  group('V11 biçimleyiciler', () {
    test('plaka okunur aralıkla yazılır, tanınmayan metin bozulmaz', () {
      expect(TrFormatters.plate('34ABC123'), '34 ABC 123');
      expect(TrFormatters.plate('06 A 1234'), '06 A 1234');
      expect(TrFormatters.plate('TEST'), 'TEST');
    });

    test('arama Türkçe İ/I/ı farkını yok sayar', () {
      expect(TrFormatters.searchKey('İSTASYON'), 'istasyon');
      expect(
        TrFormatters.searchKey('Isparta'),
        TrFormatters.searchKey('ısparta'),
      );
    });

    test('elektrikli araçta birim kWh olur', () {
      expect(TrFormatters.liters(20, unit: 'kWh'), '20,00 kWh');
      expect(TrFormatters.unitPrice(9, unit: 'kWh'), '9,00 ₺/kWh');
      expect(TrFormatters.per100(15, unit: 'kWh'), contains('kWh'));
    });
  });

  test('ana ekrandaki hatırlatıcı en acil olandır, son eklenen değil', () {
    final FleetState s = FleetState(
      vehicles: <Vehicle>[_vehicle('v')],
      reminders: <ServiceReminder>[
        _reminder('uzak', days: 700),
        _reminder('km', km: 1400), // 1000 km'deki araca 400 km kaldı
        _reminder('gecikmiş', days: -3),
        _reminder('yakın', days: 60),
      ],
    );
    expect(s.activeReminders.map((ServiceReminder r) => r.id), <String>[
      'gecikmiş',
      'km',
      'yakın',
      'uzak',
    ]);
  });

  test('"Sistem" görünüm seçimi yeniden açılışta korunur', () async {
    final InMemorySessionVault vault = InMemorySessionVault();
    ProviderContainer open() => ProviderContainer(
      overrides: [sessionVaultProvider.overrideWithValue(vault)],
    );
    final ProviderContainer first = open();
    await first.read(themeModeProvider.notifier).setThemeMode(ThemeMode.system);
    first.dispose();

    final ProviderContainer second = open()
      ..listen<ThemeMode>(themeModeProvider, (_, _) {});
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(second.read(themeModeProvider), ThemeMode.system);
    second.dispose();
  });

  testWidgets('sayaç milyonluk km ve büyük yazıda taşmaz', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(
        const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(2)),
          child: HeroPanel(child: OdometerDrums(km: 9999999)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('hata, alt pencerenin içinde görünür', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const SheetBody(
          title: 'Gider ekle',
          error: 'Kaydedilemedi, tekrar deneyin.',
          submitLabel: 'Kaydet',
          children: <Widget>[TextField()],
        ),
      ),
    );
    expect(
      find.descendant(
        of: find.byType(SheetBody),
        matching: find.text('Kaydedilemedi, tekrar deneyin.'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('yakıt satırı dokununca açılır; birim ve ayrıntı doğrudur', (
    WidgetTester tester,
  ) async {
    int edits = 0;
    final FuelEntry e = FuelEntry(
      id: 'e',
      vehicleId: 'v',
      ownerId: 'o',
      odometerKm: 1500,
      liters: 30,
      pricePerLiter: 9,
      totalCost: 270,
      isFullTank: true,
      recordedAt: DateTime(2026, 11, 26),
      createdAt: DateTime(2026, 11, 26),
      stationName: 'Şarj noktası',
    );
    await tester.pumpWidget(
      _app(
        SingleChildScrollView(
          child: FuelEntryRow(
            analyzed: AnalyzedFuelEntry(
              entry: e,
              isBaseline: false,
              distanceDeltaKm: 200,
              consumptionPer100Km: 15,
            ),
            unit: 'kWh',
            onEdit: () => edits++,
          ),
        ),
      ),
    );
    expect(find.text('30,00 kWh, 200 km'), findsOneWidget);
    expect(find.text('Düzenle'), findsNothing);

    await tester.tap(find.text('Şarj noktası'));
    await tester.pumpAndSettle();
    expect(find.text('9,00 ₺/kWh'), findsOneWidget);
    expect(find.text('Saat'), findsNothing, reason: '00:00 yazılmaz');
    await tester.tap(find.text('Düzenle'));
    expect(edits, 1);
  });

  testWidgets('hesaplayıcı örnek rakam göstermez, araç değişince yenilenir', (
    WidgetTester tester,
  ) async {
    Widget view(Vehicle v) => _app(
      CalculatorView(
        fleet: FleetState(vehicles: <Vehicle>[v], selectedVehicleId: v.id),
      ),
    );
    String tank() => tester
        .widget<TextField>(find.widgetWithText(TextField, 'Depo'))
        .controller!
        .text;

    await tester.pumpWidget(view(_vehicle('a', tank: 50)));
    for (final TextField f in tester.widgetList<TextField>(
      find.byType(TextField),
    )) {
      expect(f.controller!.text, isEmpty);
    }
    await tester.tap(find.text('Depo'));
    await tester.pumpAndSettle();
    expect(tank(), '50,00');

    await tester.pumpWidget(view(_vehicle('b', tank: 70)));
    await tester.pumpAndSettle();
    expect(tank(), '70,00');
  });

  test('metin renkleri her iki temada 4,5:1 kontrastı geçer', () {
    double ratio(Color a, Color b) {
      final double x = a.computeLuminance();
      final double y = b.computeLuminance();
      return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
    }

    for (final KontakTokens t in <KontakTokens>[
      KontakTokens.light,
      KontakTokens.dark,
    ]) {
      for (final Color fg in <Color>[
        t.ink,
        t.subInk,
        t.accent,
        t.positive,
        t.warning,
        t.danger,
      ]) {
        expect(ratio(fg, t.bg), greaterThanOrEqualTo(4.5));
        expect(ratio(fg, t.card), greaterThanOrEqualTo(4.5));
      }
      expect(ratio(t.positive, t.positiveBg), greaterThanOrEqualTo(4.5));
      expect(ratio(t.warning, t.warningBg), greaterThanOrEqualTo(4.5));
      expect(ratio(t.danger, t.dangerBg), greaterThanOrEqualTo(4.5));
      expect(ratio(t.onDanger, t.danger), greaterThanOrEqualTo(4.5));
    }
    expect(
      ratio(AppColors.onSignal, AppColors.signal),
      greaterThanOrEqualTo(4.5),
    );
  });
}
