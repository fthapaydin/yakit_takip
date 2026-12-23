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
import 'package:yakit_takip/presentation/providers/auth_provider.dart';
import 'package:yakit_takip/presentation/providers/fleet_provider.dart';
import 'package:yakit_takip/presentation/screens/home/home_shell_screen.dart';
import 'package:yakit_takip/presentation/widgets/cards.dart';

/// SHOTS=klasör verilirse ekranlar PNG olarak da yazılır.
final String? _shots = Platform.environment['SHOTS'];

const List<String> _tabs = <String>[
  'ozet',
  'gecmis',
  'bakim',
  'rapor',
  'garaj',
];
const List<IconData> _icons = <IconData>[
  Icons.speed,
  Icons.receipt_long,
  Icons.build_outlined,
  Icons.bar_chart,
  Icons.garage_outlined,
];

class _SignedIn extends AuthController {
  @override
  AuthState build() => AuthState(
    isInitializing: false,
    user: AppUser(
      id: 'o',
      fullName: 'Örnek Kullanıcı',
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

FleetState _state({bool fleetMode = false, bool empty = false}) {
  Vehicle car(String id, String name, String plate) => Vehicle(
    id: id,
    ownerId: 'o',
    name: name,
    plate: plate,
    fuelType: FuelType.gasoline,
    initialKm: 38000,
    tankCapacityLiters: 45,
    monthlyBudget: 5000,
    createdAt: DateTime(2026),
  );
  final Vehicle clio = car('v', 'Renault Clio', '34ABC123');
  if (empty) {
    return FleetState(vehicles: <Vehicle>[clio], selectedVehicleId: 'v');
  }
  final List<Vehicle> vehicles = <Vehicle>[
    clio,
    car('t', 'Ford Transit', '06KN4521'),
  ];
  const List<String> stations = <String>[
    'Petrol Ofisi Sanayi',
    'BP Sahil',
    'Opet Çevre Yolu',
  ];
  final List<FuelEntry> entries = <FuelEntry>[
    for (int i = 0; i < 12; i++)
      FuelEntry(
        id: 'f$i',
        vehicleId: 'v',
        ownerId: 'o',
        odometerKm: 38516 + i * 640,
        liters: 32 + (i % 4) * 1.4,
        pricePerLiter: 52 + i * 0.4,
        totalCost: (32 + (i % 4) * 1.4) * (52 + i * 0.4),
        isFullTank: i != 11,
        recordedAt: _ago((11 - i) * 14 + 1),
        createdAt: _ago((11 - i) * 14 + 1),
        stationName: stations[i % 3],
        driverId: 'd',
        driverName: 'Ayşe Demir',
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
    cost('x1', ExpenseCategory.washParking, 450, 0),
    cost('x2', ExpenseCategory.maintenance, 6850, 20),
    cost('x3', ExpenseCategory.tire, 14800, 48),
    cost('x4', ExpenseCategory.trafficInsurance, 7900, 100),
  ];
  ServiceReminder job(
    String id,
    ReminderType type, {
    int? days,
    int? km,
    bool done = false,
  }) => ServiceReminder(
    id: id,
    vehicleId: 'v',
    ownerId: 'o',
    type: type,
    title: 'Hatırlatıcı $id',
    targetKm: km,
    intervalKm: km == null ? null : 10000,
    targetDate: days == null ? null : _ago(-days),
    intervalMonths: days == null ? null : 12,
    isCompleted: done,
    createdAt: _ago(200),
  );
  return FleetState(
    vehicles: vehicles,
    selectedVehicleId: 'v',
    isFleetOverviewMode: fleetMode,
    entries: entries,
    analyzedEntries: FuelAnalysisEngine.analyzeEntries(
      entries,
      vehicleTankCapacityLiters: 45,
    ),
    expenses: expenses,
    reminders: <ServiceReminder>[
      job('muayene', ReminderType.tuvturkInspection, days: 6),
      job('yağ', ReminderType.periodicService, km: 52000, days: 260),
      job('kasko', ReminderType.kasko, days: -4),
      job('lastik', ReminderType.tireChange, days: 90, done: true),
    ],
    drivers: <Driver>[
      Driver(
        id: 'd',
        ownerId: 'o',
        fullName: 'Ayşe Demir',
        phone: '0532 000 00 01',
        createdAt: DateTime(2026),
      ),
    ],
    summary: FuelAnalysisEngine.summarize(
      entries,
      expenses: expenses,
      vehicleTankCapacityLiters: 45,
    ),
    fleetOverview: FleetOverviewSummary(
      vehicleMetrics: <VehicleFleetMetric>[
        for (final Vehicle v in vehicles)
          VehicleFleetMetric(
            vehicle: v,
            entryCount: 6,
            latestOdometerKm: 45556,
            totalDistanceKm: 7040,
            totalLiters: 400,
            totalFuelCost: v.id == 'v' ? 24000 : 16000,
            totalExpenseCost: v.id == 'v' ? 30000 : 0,
            averageConsumptionPer100Km: 5.4,
            lastDriverName: 'Ayşe Demir',
            overdueReminderCount: v.id == 'v' ? 1 : 0,
          ),
      ],
    ),
  );
}

Future<void> _loadFonts() async {
  final FontLoader inter = FontLoader('Inter');
  for (final String w in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    inter.addFont(rootBundle.load('assets/fonts/Inter-$w.ttf'));
  }
  await inter.load();
  if (_shots != null) {
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  }
}

void main() {
  setUpAll(_loadFonts);
  tearDown(() => L10n.current = AppLanguage.turkish);

  Future<void> open(
    WidgetTester tester,
    FleetState state, {
    Size size = const Size(390, 844),
    double text = 1,
    bool dark = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Dil telefondan okunur; test aynı dili konuşan bir telefonda çalışır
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
          theme: dark ? AppTheme.dark() : AppTheme.light(),
          builder: (BuildContext c, Widget? child) => MediaQuery(
            data: MediaQuery.of(c)
                .copyWith(textScaler: TextScaler.linear(text)),
            child: child!,
          ),
          home: const RepaintBoundary(child: HomeShellScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, int i) async {
    await tester.tap(find.byIcon(_icons[i]).last);
    await tester.pumpAndSettle();
  }

  Future<void> shot(WidgetTester tester, String name) async {
    if (_shots == null) return;
    final RenderRepaintBoundary box = tester.renderObject(
      find.byType(RepaintBoundary).first,
    );
    await tester.runAsync(() async {
      final ui.Image image = await box.toImage(pixelRatio: 1.5);
      final ByteData? png = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      File('$_shots/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  for (final (String name, Size size, double text, bool dark)
      in <(String, Size, double, bool)>[
        ('tel', const Size(390, 1500), 1, false),
        ('koyu', const Size(390, 1500), 1, true),
        ('dar', const Size(320, 1700), 1, false),
        ('buyuk-yazi', const Size(320, 2600), 2, false),
        ('genis', const Size(1280, 1000), 1, false),
      ]) {
    for (final AppLanguage language in AppLanguage.values) {
      testWidgets('dolu ekranlar taşmaz: $name ${language.name}', (
        WidgetTester tester,
      ) async {
        L10n.current = language;
        await open(tester, _state(), size: size, text: text, dark: dark);
        for (int i = 0; i < _tabs.length; i++) {
          await tab(tester, i);
          expect(tester.takeException(), isNull, reason: _tabs[i]);
          await shot(tester, '$name-${language.name}-${_tabs[i]}');
        }
      });
    }
  }

  testWidgets('sekme içleri ve filo görünümü taşmaz', (
    WidgetTester tester,
  ) async {
    await open(tester, _state(), size: const Size(320, 1500), text: 1.3);
    await tab(tester, 2);
    await tester.tap(find.text('Giderler'));
    await tester.pumpAndSettle();
    expect(find.text('Dağılım'), findsOneWidget);
    await shot(tester, 'ic-giderler');
    await tab(tester, 3);
    for (final String t in <String>['Hesapla', 'Aktar']) {
      await tester.tap(find.text(t));
      await tester.pumpAndSettle();
      await shot(tester, 'ic-$t');
    }
    expect(tester.takeException(), isNull);

    await open(tester, _state(fleetMode: true), size: const Size(320, 900));
    expect(find.text('Tüm filo, 2 araç'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await shot(tester, 'ic-filo');
  });

  testWidgets('özet: en acil üç iş, bu ay ve gider ekleme', (
    WidgetTester tester,
  ) async {
    await open(tester, _state(), size: const Size(390, 1800));
    final List<ReminderHead> heads = tester
        .widgetList<ReminderHead>(find.byType(ReminderHead))
        .toList();
    expect(heads.first.reminder.id, 'kasko', reason: 'geciken başta');
    expect(heads.length, 3, reason: 'tamamlanan gösterilmez');
    expect(find.text('Bu ay'), findsOneWidget);
    await tester.tap(find.text('Gider ekle').first);
    await tester.pumpAndSettle();
    expect(find.text('Kategori'), findsOneWidget);
  });

  testWidgets('kaydı olmayan araçta sayı uydurulmaz', (
    WidgetTester tester,
  ) async {
    await open(tester, _state(empty: true), size: const Size(390, 1200));
    expect(find.text('İlk dolumu ekleyin'), findsOneWidget);
    expect(find.text('Hatırlatıcı ekle'), findsOneWidget);
    for (final String t in <String>[
      'Ortalama tüketim',
      'Bu ay',
      'Aylık gider',
      'Toplamlar',
    ]) {
      expect(find.text(t), findsNothing, reason: t);
    }
    await shot(tester, 'bos-ozet');
  });

  testWidgets('geçmiş araması km’yi iki dilin ayracıyla da bulur', (
    WidgetTester tester,
  ) async {
    await open(tester, _state(), size: const Size(390, 2400));
    await tab(tester, 1);
    final Finder box = find.byType(TextField);
    for (final String q in <String>['38516', '38.516', '38,516']) {
      await tester.enterText(box, q);
      await tester.pumpAndSettle();
      expect(find.byType(FigureCard), findsOneWidget, reason: q);
      expect(find.text('1'), findsOneWidget, reason: '$q: tek kayıt');
    }
    for (final String q in <String>['.', ',']) {
      await tester.enterText(box, q);
      await tester.pumpAndSettle();
      expect(find.text('Eşleşen kayıt yok'), findsOneWidget, reason: q);
    }
  });
}
