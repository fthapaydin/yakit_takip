import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/core/theme/app_theme.dart';
import 'package:yakit_takip/data/services/odometer_ocr_service.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/odometer_ocr_parser.dart';
import 'package:yakit_takip/presentation/providers/fleet_provider.dart';
import 'package:yakit_takip/presentation/screens/fuel/add_fuel_entry_screen.dart';

/// Kamera ve ML Kit yerine hazır metin verir; ayrıştırma gerçektir.
class _FakeOcr extends OdometerOcrService {
  _FakeOcr(this.texts);

  final List<String> texts;

  @override
  Future<OdometerScanOutcome?> pickAndScanOdometer({
    required ImageSource source,
    int? minimumExpectedKm,
  }) async {
    final String text = texts.removeAt(0);
    return OdometerScanOutcome(
      savedImagePath: 'yok.jpg',
      rawText: text,
      candidates: OdometerOcrParser.extractCandidates(
        text,
        minimumExpectedKm: minimumExpectedKm,
      ),
      receiptSuggestion: OdometerOcrParser.extractReceiptSuggestion(text),
    );
  }
}

class _FakeFleet extends FleetController {
  _FakeFleet(this.initial);

  final FleetState initial;

  @override
  FleetState build() => initial;
}

void main() {
  final Vehicle vehicle = Vehicle(
    id: 'v',
    ownerId: 'o',
    name: 'Test',
    plate: '34 ABC 123',
    fuelType: FuelType.diesel,
    initialKm: 140000,
    createdAt: DateTime(2026),
  );

  Future<void> open(WidgetTester tester, List<String> texts) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          odometerOcrServiceProvider.overrideWithValue(_FakeOcr(texts)),
          fleetControllerProvider.overrideWith(
            () => _FakeFleet(
              FleetState(vehicles: <Vehicle>[vehicle], selectedVehicleId: 'v'),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: AddFuelEntryScreen(vehicle: vehicle),
        ),
      ),
    );
  }

  Future<void> scan(WidgetTester tester) async {
    await tester.tap(find.text('Fişi çek'));
    await tester.pumpAndSettle();
  }

  String field(WidgetTester tester, String label) => tester
      .widget<TextField>(find.widgetWithText(TextField, label))
      .controller!
      .text;

  testWidgets('düzgün fiş alanları doldurur, km alanına dokunmaz', (
    WidgetTester tester,
  ) async {
    await open(tester, <String>[
      'OPET\nTARİH 22.12.26\n42,500 LT X 46,90\nTOPKDV *332,21\nTOPLAM *1.993,25',
    ]);
    await scan(tester);
    expect(field(tester, 'Miktar'), '42,50');
    expect(field(tester, 'Birim fiyat'), '46,90');
    expect(field(tester, 'Tutar'), '1.993,25');
    expect(field(tester, 'Sayaç'), isEmpty);
    expect(find.textContaining('hesaplandı'), findsNothing);
  });

  testWidgets('indirimli tutar korunur', (WidgetTester tester) async {
    await open(tester, <String>[
      '42,500 LT X 46,90\nİNDİRİM 50,00\nTOPLAM KDV 323,88\nTOPLAM 1.943,25',
    ]);
    await scan(tester);
    expect(field(tester, 'Tutar'), '1.943,25');
  });

  testWidgets('tutmayan değerlerde uyarır, düzeltince uyarı kalkar', (
    WidgetTester tester,
  ) async {
    await open(tester, <String>['12,500 LT X 46,90\nTOPLAM *1.993,25']);
    await scan(tester);
    expect(find.textContaining('birbirini tutmuyor'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Miktar'), '42,50');
    await tester.pump();
    expect(find.textContaining('birbirini tutmuyor'), findsNothing);
  });

  testWidgets('fiş olmayan görselde alanlar boş kalır ve bilgi verilir', (
    WidgetTester tester,
  ) async {
    await open(tester, <String>['Wi-Fi şifresi: abc12345']);
    await scan(tester);
    for (final String f in <String>[
      'Sayaç',
      'Miktar',
      'Birim fiyat',
      'Tutar',
    ]) {
      expect(field(tester, f), isEmpty, reason: f);
    }
    expect(find.textContaining('değer okunamadı'), findsOneWidget);
  });

  testWidgets(
    'elle yazılan km fotoğrafla ezilmez, fotoğraftan gelen yenilenir',
    (WidgetTester tester) async {
      await open(tester, <String>['140500 km', '140800 km', '140900 km']);
      await scan(tester);
      expect(field(tester, 'Sayaç'), '140.500');
      await scan(tester);
      expect(field(tester, 'Sayaç'), '140.800');
      await tester.enterText(
        find.widgetWithText(TextField, 'Sayaç'),
        '141.000',
      );
      await scan(tester);
      expect(field(tester, 'Sayaç'), '141.000');
    },
  );

  testWidgets('sterlin fişinde litre dolar, tutar boş kalır ve sorulur', (
    WidgetTester tester,
  ) async {
    await open(tester, <String>[
      'SHELL\n42.50 L @ 146.9p/L\nTOTAL £62.43\nVAT £10.41',
    ]);
    await scan(tester);
    expect(field(tester, 'Miktar'), '42,50');
    expect(field(tester, 'Birim fiyat'), isEmpty);
    expect(field(tester, 'Tutar'), isEmpty);
    expect(find.textContaining('£62,43'), findsOneWidget);

    // ₺ tutarı yazılınca birim fiyat litreden hesaplanır, not durur
    await tester.enterText(find.widgetWithText(TextField, 'Tutar'), '3400');
    await tester.pump();
    expect(field(tester, 'Miktar'), '42,50');
    expect(field(tester, 'Birim fiyat'), '80,00');
    expect(find.textContaining('£62,43'), findsOneWidget);
  });

  testWidgets('galon litreye çevrilir ve bildirilir', (
    WidgetTester tester,
  ) async {
    await open(tester, <String>[
      'GALLONS 12.345\nPRICE/GAL \$3.459\nTOTAL \$42.70',
    ]);
    await scan(tester);
    expect(field(tester, 'Miktar'), '46,73');
    expect(find.textContaining('galon'), findsOneWidget);
  });

  testWidgets('İngilizce uygulamada ₺ fiş İngilizce biçimle dolar', (
    WidgetTester tester,
  ) async {
    L10n.current = AppLanguage.english;
    addTearDown(() => L10n.current = AppLanguage.turkish);
    await open(tester, <String>[
      '42.500 L X 46.90\nVAT 20% 332.21\nTOTAL TL 1,993.25',
    ]);
    await tester.tap(find.text(tr('Fişi çek')));
    await tester.pumpAndSettle();
    expect(field(tester, tr('Miktar')), '42.50');
    expect(field(tester, tr('Birim fiyat')), '46.90');
    expect(field(tester, tr('Tutar')), '1,993.25');
  });
}
