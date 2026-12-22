import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/data/services/pdf_report_service.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/fleet_report_builder.dart';

Vehicle _vehicle(String id, String plate) => Vehicle(
  id: id,
  ownerId: 'u1',
  name: 'Araç $id',
  plate: plate,
  fuelType: FuelType.values.first,
  initialKm: 0,
  createdAt: DateTime(2026, 1, 1),
  tankCapacityLiters: 60,
);

FuelEntry _fill(
  String vehicleId,
  int km,
  double liters,
  double price,
  DateTime at, {
  bool utts = false,
  String station = 'Opet',
}) {
  return FuelEntry(
    id: '$vehicleId-$km',
    vehicleId: vehicleId,
    ownerId: 'u1',
    odometerKm: km,
    liters: liters,
    pricePerLiter: price,
    totalCost: liters * price,
    isFullTank: true,
    recordedAt: at,
    createdAt: at,
    isUttsVerified: utts,
    stationName: station,
  );
}

void main() {
  final Vehicle a = _vehicle('a', '34 ABC 123');
  final Vehicle b = _vehicle('b', '06 FL 402');
  // Kasım 2026 dönemi; Ekim sonundaki kayıt dönem başı mesafesi için referans
  final ReportPeriod november = ReportPeriod(
    from: DateTime(2026, 11, 1),
    to: DateTime(2026, 11, 30, 23, 59),
  );

  final List<VehicleReportInput> inputs = <VehicleReportInput>[
    VehicleReportInput(
      vehicle: a,
      entries: <FuelEntry>[
        _fill('a', 10000, 50, 50, DateTime(2026, 10, 28)),
        _fill('a', 10600, 42, 50, DateTime(2026, 11, 5), utts: true),
        _fill('a', 11200, 48, 52, DateTime(2026, 11, 20), utts: true),
        _fill('a', 11900, 45, 53, DateTime(2026, 12, 3)),
      ],
      expenses: <VehicleExpense>[
        VehicleExpense(
          id: 'e1',
          vehicleId: 'a',
          ownerId: 'u1',
          category: ExpenseCategory.values.first,
          title: 'Bakım',
          amount: 3000,
          recordedAt: DateTime(2026, 11, 10),
          createdAt: DateTime(2026, 11, 10),
        ),
        VehicleExpense(
          id: 'e2',
          vehicleId: 'a',
          ownerId: 'u1',
          category: ExpenseCategory.values.first,
          title: 'Dönem dışı',
          amount: 999,
          recordedAt: DateTime(2026, 12, 2),
          createdAt: DateTime(2026, 12, 2),
        ),
      ],
    ),
    VehicleReportInput(
      vehicle: b,
      entries: <FuelEntry>[
        _fill('b', 50000, 60, 51, DateTime(2026, 11, 2)),
        _fill(
          'b',
          50900,
          70,
          51,
          DateTime(2026, 11, 25),
          station: 'Petrol Ofisi',
        ),
      ],
    ),
  ];

  group('V8 Filo raporu hesapları', () {
    final FleetReportData data = FleetReportBuilder.build(
      vehicles: inputs,
      period: november,
      ownerName: 'Test Lojistik',
      generatedAt: DateTime(2026, 12, 22),
    );

    test('dönem dışı kayıt/masraf hariç; dönem başı mesafesi önceki kayıttan hesaplanır', () {
      final VehicleReportRow ra = data.rows.firstWhere(
        (VehicleReportRow r) => r.vehicle.id == 'a',
      );
      expect(ra.fillCount, 2);
      expect(ra.distanceKm, 1200); // 10.000 → 10.600 → 11.200
      expect(ra.liters, 90);
      expect(ra.fuelCost, closeTo(42 * 50 + 48 * 52, 0.001));
      expect(ra.expenseCost, 3000);
      expect(ra.consumptionPer100Km, closeTo(90 / 1200 * 100, 0.001));
      expect(ra.costPerKm, closeTo((4596 + 3000) / 1200, 0.001));
    });

    test('aracın ilk (taban) kaydı mesafe üretmez', () {
      final VehicleReportRow rb = data.rows.firstWhere(
        (VehicleReportRow r) => r.vehicle.id == 'b',
      );
      expect(rb.fillCount, 2);
      expect(rb.distanceKm, 900);
      expect(rb.consumptionPer100Km, closeTo(70 / 900 * 100, 0.001));
    });

    test('UTTS %20 KDV ayrıştırması ve filo toplamları', () {
      const double utts = 42 * 50 + 48 * 52.0; // 4.596 TL
      expect(data.totalUttsCost, closeTo(utts, 0.001));
      expect(data.totalUttsNetBase, closeTo(utts / 1.2, 0.001));
      expect(data.totalUttsVat, closeTo(utts - utts / 1.2, 0.001));
      expect(data.totalDistanceKm, 2100);
      expect(data.grandTotal, closeTo(4596 + 3000 + 130 * 51, 0.001));
      expect(data.lines.length, 4);
      expect(data.rows.first.totalCost >= data.rows.last.totalCost, isTrue);
    });

    test('geçen ay dönemi takvim ayının tamamını kapsar', () {
      final ReportPeriod p = ReportPeriod.lastMonth(DateTime(2026, 1, 15));
      expect(p.from, DateTime(2025, 12, 1));
      expect(p.contains(DateTime(2025, 12, 31, 23, 59)), isTrue);
      expect(p.contains(DateTime(2026, 1, 1)), isFalse);
    });
  });

  test('V8 PDF Türkçe fontla üretilir ve geçerli bir PDF dosyasıdır', () async {
    final PdfReportService svc = PdfReportService(
      fontLoader: () async => (
        ByteData.sublistView(
          File('assets/fonts/PTSans-Regular.ttf').readAsBytesSync(),
        ),
        ByteData.sublistView(
          File('assets/fonts/PTSans-Bold.ttf').readAsBytesSync(),
        ),
      ),
    );
    final FleetReportData data = FleetReportBuilder.build(
      vehicles: inputs,
      period: november,
      ownerName: 'Şahin Ğüçlü Iğdır Taşımacılık',
    );
    final Uint8List bytes = await svc.buildPdf(data, maskPlates: true);
    expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
    expect(bytes.length, greaterThan(5000));
    final String? out = Platform.environment['KONTAK_PDF_SAMPLE'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });
}
