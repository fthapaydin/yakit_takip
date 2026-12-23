import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/core/theme/app_theme.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/domain/entities/app_user.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/fleet_overview.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/fuel_analysis_engine.dart';
import 'package:yakit_takip/domain/services/year_summary.dart';
import 'package:yakit_takip/presentation/providers/auth_provider.dart';
import 'package:yakit_takip/presentation/providers/fleet_provider.dart';
import 'package:yakit_takip/presentation/screens/home/home_shell_screen.dart';
import 'package:yakit_takip/presentation/widgets/year_card.dart';

/// Mağaza sayfasının ekran görüntüleri uygulamanın kendi ekranlarından üretilir.
/// `STORE_SHOTS=klasör` yoksa atlanır (magaza/YAYIN.md).
final String? _out = Platform.environment['STORE_SHOTS'];

const Map<String, IconData> _tabs = <String, IconData>{
  'ozet': Icons.speed,
  'gecmis': Icons.receipt_long,
  'bakim': Icons.build_outlined,
  'rapor': Icons.bar_chart,
};

class _SignedIn extends AuthController {
  @override
  AuthState build() => AuthState(
    isInitializing: false,
    user: AppUser(
      id: 'o',
      fullName: 'Ayşe Demir',
      email: 'ornek@kontak.test',
      createdAt: DateTime(2026),
    ),
  );
}

class _Sample extends FleetController {
  _Sample(this._state);
  final FleetState _state;
  @override
  FleetState build() => _state;
}

DateTime _ago(int days) => DateTime.now().subtract(Duration(days: days));

FleetState _state({bool fleetMode = false}) {
  final bool en = L10n.current == AppLanguage.english;
  Vehicle car(String id, String name, String plate, double budget) => Vehicle(
    id: id,
    ownerId: 'o',
    name: name,
    plate: plate,
    fuelType: FuelType.gasoline,
    initialKm: 38000,
    tankCapacityLiters: 45,
    monthlyBudget: budget,
    createdAt: DateTime(2026),
  );
  final List<Vehicle> vehicles = <Vehicle>[
    car('v', en ? 'Family car' : 'Aile arabası', '34ABC123', 9000),
    car('t', en ? 'Work van' : 'Kamyonet', '06KN4521', 20000),
    car('s', en ? 'Second car' : 'İkinci araç', '35EGE90', 6000),
  ];
  final List<String> stations = en
      ? <String>['Ring road', 'Seaside', 'Town centre']
      : <String>['Çevre yolu', 'Sahil', 'Merkez'];
  final List<FuelEntry> entries = <FuelEntry>[
    for (int i = 0; i < 14; i++)
      FuelEntry(
        id: 'f$i',
        vehicleId: 'v',
        ownerId: 'o',
        odometerKm: 38516 + i * 610 + (i % 3) * 25,
        liters: 32 + (i * 7 % 5) * 1.3,
        pricePerLiter: 49.8 + i * 0.35,
        totalCost: (32 + (i * 7 % 5) * 1.3) * (49.8 + i * 0.35),
        isFullTank: true,
        recordedAt: _ago((13 - i) * 13 + 1),
        createdAt: _ago((13 - i) * 13 + 1),
        stationName: stations[i % 3],
      ),
  ];
  VehicleExpense cost(String id, ExpenseCategory c, double amount, int days) =>
      VehicleExpense(
        id: id,
        vehicleId: 'v',
        ownerId: 'o',
        category: c,
        title: c.storedTitle(''),
        amount: amount,
        recordedAt: _ago(days),
        createdAt: _ago(days),
      );
  final List<VehicleExpense> expenses = <VehicleExpense>[
    cost('x1', ExpenseCategory.washParking, 450, 2),
    cost('x2', ExpenseCategory.maintenance, 6850, 36),
    cost('x3', ExpenseCategory.tire, 14800, 70),
    cost('x4', ExpenseCategory.trafficInsurance, 7900, 110),
  ];
  ServiceReminder job(String id, ReminderType type, {int? days, int? km}) =>
      ServiceReminder(
        id: id,
        vehicleId: 'v',
        ownerId: 'o',
        type: type,
        title: type.storedTitle(''),
        targetKm: km,
        intervalKm: km == null ? null : 10000,
        targetDate: days == null ? null : _ago(-days),
        intervalMonths: days == null ? null : 12,
        isCompleted: false,
        createdAt: _ago(200),
      );
  return FleetState(
    vehicles: vehicles,
    selectedVehicleId: 'v',
    isFleetOverviewMode: fleetMode,
    entries: entries,
    analyzedEntries: FuelAnalysisEngine.analyzeEntries(entries),
    expenses: expenses,
    reminders: <ServiceReminder>[
      job('m', ReminderType.tuvturkInspection, days: 6),
      job('y', ReminderType.periodicService, km: 48000, days: 80),
      job('k', ReminderType.kasko, days: 41),
      job('l', ReminderType.tireChange, days: 95),
    ],
    summary: FuelAnalysisEngine.summarize(entries, expenses: expenses),
    fleetOverview: FleetOverviewSummary(
      vehicleMetrics: <VehicleFleetMetric>[
        for (final (int i, int km, double l, double fuel, double other)
            in <(int, int, double, double, double)>[
              (0, 7955, 470, 24440, 30000),
              (1, 14200, 1335, 72090, 21400),
              (2, 3120, 178, 9612, 4300),
            ])
          VehicleFleetMetric(
            vehicle: vehicles[i],
            entryCount: 14,
            latestOdometerKm: <int>[46471, 128340, 71205][i],
            totalDistanceKm: km,
            totalLiters: l,
            totalFuelCost: fuel,
            totalExpenseCost: other,
            averageConsumptionPer100Km: l / km * 100,
            overdueReminderCount: i == 1 ? 1 : 0,
          ),
      ],
    ),
  );
}

void main() {
  setUpAll(() async {
    final FontLoader inter = FontLoader('Inter');
    for (final String w in <String>[
      'Regular',
      'Medium',
      'SemiBold',
      'Bold',
      'ExtraBold',
    ]) {
      inter.addFont(rootBundle.load('assets/fonts/Inter-$w.ttf'));
    }
    await inter.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  tearDown(() => L10n.current = AppLanguage.turkish);

  Future<void> write(String name, Uint8List png) async => (File(
    '$_out/$name.png',
  )..createSync(recursive: true)).writeAsBytesSync(png);

  Future<void> open(WidgetTester tester, FleetState state, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.localesTestValue = <Locale>[
      Locale(L10n.current == AppLanguage.english ? 'en' : 'tr'),
    ];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          sessionVaultProvider.overrideWithValue(InMemorySessionVault()),
          authControllerProvider.overrideWith(_SignedIn.new),
          fleetControllerProvider.overrideWith(() => _Sample(state)),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          builder: (_, Widget? child) => RepaintBoundary(child: child),
          home: const HomeShellScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> shot(WidgetTester tester, String name, double ratio) async {
    expect(tester.takeException(), isNull, reason: name);
    final RenderRepaintBoundary box = tester.renderObject(
      find.byType(RepaintBoundary).first,
    );
    await tester.runAsync(() async {
      final ui.Image image = await box.toImage(pixelRatio: ratio);
      final ByteData? png = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      await write(name, png!.buffer.asUint8List());
    });
  }

  const Size phone = Size(390, 738);
  for (final AppLanguage language in AppLanguage.values) {
    final String lang = language == AppLanguage.english ? 'en' : 'tr';
    testWidgets('mağaza görüntüleri: $lang', (WidgetTester tester) async {
      L10n.current = language;
      for (final (String kind, Size size, double ratio)
          in <(String, Size, double)>[
            ('telefon', phone, 2),
            ('tablet', const Size(1280, 720), 1.5),
          ]) {
        await open(tester, _state(), size);
        for (final MapEntry<String, IconData> t in _tabs.entries) {
          await tester.tap(find.byIcon(t.value).last);
          await tester.pumpAndSettle();
          await shot(tester, '$lang/$kind/${t.key}', ratio);
        }
      }
      await open(tester, _state(fleetMode: true), phone);
      await shot(tester, '$lang/telefon/filo', 2);

      final FleetState s = _state();
      await open(tester, s, phone);
      await tester.tap(find.text(tr('Yakıt ekle')).first);
      await tester.pumpAndSettle();
      for (final (String label, String value) in <(String, String)>[
        ('Sayaç', language == AppLanguage.english ? '47,120' : '47.120'),
        ('Miktar', language == AppLanguage.english ? '36.40' : '36,40'),
        ('Birim fiyat', language == AppLanguage.english ? '54.90' : '54,90'),
      ]) {
        await tester.enterText(
          find.widgetWithText(TextField, tr(label)),
          value,
        );
        await tester.pump();
      }
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await shot(tester, '$lang/telefon/dolum', 2);

      await tester.runAsync(() async {
        await write(
          '$lang/telefon/yil',
          await renderYearImage(
            YearSummary(
              year: 2026,
              vehicleName: s.vehicles.first.name,
              unit: 'L',
              distanceKm: 14820,
              fills: 26,
              liters: 874.4,
              fuelCost: 46780,
              expenseCost: 30000,
              consumption: 5.9,
              topMonth: 10,
              topMonthCost: 18240,
              topStation: language == AppLanguage.english
                  ? 'Ring road'
                  : 'Çevre yolu',
              topStationFills: 11,
            ),
          ),
        );
      });
    }, skip: _out == null);
  }
}
