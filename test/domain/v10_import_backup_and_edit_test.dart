import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/domain/entities/app_user.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/analytics_and_export_service.dart';
import 'package:yakit_takip/domain/services/backup_codec.dart';
import 'package:yakit_takip/domain/services/fuel_analysis_engine.dart';

void main() {
  group('V10 CSV içe aktarma', () {
    test(
      'Fuelio dışa aktarımı: yalnız Log bölümü, Price = toplam, Full 0/1',
      () {
        const String fuelio = '''
"## Vehicle"
"Name","Description","DistUnit","FuelUnit"
"Egea","","0","0"
"## Log"
"Data","Odo (km)","Fuel (litres)","Full","Price (optional)","l/100km (optional)","latitude (optional)","longitude (optional)","City (optional)","Notes (optional)","Missed","TankNumber","FuelType","VolumePrice","StationID (optional)"
"2026-11-01 08:15","10000","40.00","1","1800.00","0","0","0","Opet, Kadıköy","","0","1","0","45.00","0"
"2026-11-10 18:40","10500","10.50","0","483.00","0","0","0","Shell","","0","1","0","46.00","0"
"## Costs"
"CostTitle","Date","Odo","CostTypeID","Notes","Cost"
"Yağ","2026-11-05","10200","1","","2500"
''';
        final CsvImportParseResult r =
            AnalyticsAndExportService.parseExternalCsvDetailed(fuelio);
        expect(r.detectedFormat, 'fuelio');
        expect(r.rows, hasLength(2));
        final ImportedFuelRow first = r.rows.first;
        expect(first.odometerKm, 10000);
        expect(first.liters, 40.0);
        expect(first.pricePerLiter, 45.0);
        expect(first.totalCost, 1800.0);
        expect(first.isFullTank, isTrue);
        expect(first.stationName, 'Opet, Kadıköy');
        final ImportedFuelRow second = r.rows.last;
        expect(second.isFullTank, isFalse);
        expect(second.liters, 10.5);
        expect(second.totalCost, 483.0);
      },
    );

    test(
      'Başlıklı TR tablosu: noktalı binlik, virgüllü ondalık, tırnaklı hücre',
      () {
        const String csv = '''
Tarih;Kilometre;Litre;Birim Fiyat (TL/L);Toplam Tutar;Depo Dolu;İstasyon
01.12.2026;142.300;"45,00";46,50;2.092,50;Evet;Opet
05.12.2026;142.800;20,00;47,00;;Hayır;BP
''';
        final CsvImportParseResult r =
            AnalyticsAndExportService.parseExternalCsvDetailed(csv);
        expect(r.detectedFormat, 'header');
        expect(r.rows, hasLength(2));
        expect(r.rows.first.odometerKm, 142300);
        expect(r.rows.first.liters, 45.0);
        expect(r.rows.first.pricePerLiter, 46.5);
        expect(r.rows.first.totalCost, closeTo(2092.5, 0.001));
        expect(r.rows.last.isFullTank, isFalse);
        expect(r.rows.last.totalCost, closeTo(940.0, 0.001));
      },
    );

    test('Başlıksız eski biçim geriye uyumlu; bozuk satırlar sayılır', () {
      const String csv = '''
2026-12-01;142300;45,00;46,50;2092,50;Opet
bozuk satır;;;
2099-01-01;150000;40;45;1800;Gelecek
''';
      final CsvImportParseResult r =
          AnalyticsAndExportService.parseExternalCsvDetailed(csv);
      expect(r.detectedFormat, 'legacy');
      expect(r.rows, hasLength(1));
      expect(r.rows.single.stationName, 'Opet');
      expect(r.skippedLines, 2);
    });

    test('Esnek sayı ayrıştırma', () {
      double? n(String s, {bool dot = true}) =>
          AnalyticsAndExportService.parseFlexibleNumber(s, dotIsDecimal: dot);
      expect(n('1,234.56'), 1234.56);
      expect(n('2.092,50', dot: false), 2092.5);
      expect(n('46.859'), 46.859);
      expect(n('142.300', dot: false), 142300);
      expect(n('1.234.567', dot: false), 1234567);
      expect(n(''), isNull);
    });
  });

  group('V10 CSV dışa aktarma', () {
    final Vehicle vehicle = Vehicle(
      id: 'v1',
      ownerId: 'u1',
      name: 'Egea',
      plate: '34 ABC 12',
      fuelType: FuelType.diesel,
      initialKm: 0,
      createdAt: DateTime(2026, 1, 1),
    );

    test('Masraf satırı başlıkla hizalı ve formül enjeksiyonu etkisiz', () {
      final String csv = AnalyticsAndExportService.buildCsv(
        vehicle: vehicle,
        analyzedEntries: const <AnalyzedFuelEntry>[],
        expenses: <VehicleExpense>[
          VehicleExpense(
            id: 'e1',
            vehicleId: 'v1',
            ownerId: 'u1',
            category: ExpenseCategory.kasko,
            title: '=HYPERLINK("http://x","Fiş")',
            amount: 12500,
            notes: '@SUM(A1)',
            recordedAt: DateTime(2026, 12, 1),
            createdAt: DateTime(2026, 12, 1),
          ),
        ],
      );
      final List<String> lines = csv.trim().split('\n');
      List<String> cells(String l) =>
          l.trim().substring(1, l.trim().length - 1).split('";"');
      final List<String> header = cells(lines.first);
      final List<String> row = cells(lines.last);
      expect(row.length, header.length);
      expect(header[11], startsWith('Toplam Tutar'));
      expect(row[11], '12.500,00');
      expect(row[17], startsWith('Kasko'));
      expect(row[18], "'@SUM(A1)");
      // Başlık içindeki çift tırnak kaçışlanmış olmalı
      expect(lines.last, contains('""http://x""'));
    });
  });

  group('V10 yedek geri yükleme', () {
    test('Yedek JSON okunur; sahip ve fotoğraf alanları yok sayılır', () {
      final Vehicle vehicle = Vehicle(
        id: 'v1',
        ownerId: 'baska-kullanici',
        name: 'Egea',
        plate: '34 ABC 12',
        fuelType: FuelType.diesel,
        initialKm: 1000,
        createdAt: DateTime(2026, 1, 1),
      );
      final FuelEntry entry = FuelEntry(
        id: 'f1',
        vehicleId: 'v1',
        ownerId: 'baska-kullanici',
        odometerKm: 1500,
        liters: 40,
        pricePerLiter: 45,
        totalCost: 1800,
        isFullTank: true,
        odometerImagePath: '/data/user/0/x/evidence.jpg',
        recordedAt: DateTime(2026, 2, 1),
        createdAt: DateTime(2026, 2, 1),
      );
      final String json = BackupFile(
        vehicles: <BackupVehicle>[
          BackupVehicle(
            vehicle: vehicle,
            fuelEntries: <FuelEntry>[entry],
            expenses: const <VehicleExpense>[],
            reminders: const <ServiceReminder>[],
          ),
        ],
      ).encode();
      expect(json, isNot(contains('evidence')));
      final BackupFile file = BackupFile.parse(
        json.replaceFirst('"fuelEntries":[', '"fuelEntries":[42,'),
      );
      final BackupVehicle b = file.vehicles.single;
      expect(b.vehicle.plate, '34 ABC 12');
      expect(b.fuelEntries, hasLength(1));
      expect(b.fuelEntries.single.odometerImagePath, isNull);
      expect(b.fuelEntries.single.ownerId, 'backup');
      expect(file.invalidItems, 1);

      // Tek araçlık eski dosya da açılır
      final BackupFile old = BackupFile.parse(
        jsonEncode(<String, Object?>{
          'schemaVersion': 2,
          'vehicle': vehicle.toJson(),
          'fuelEntries': <Object?>[entry.toJson()],
          'expenses': <Object?>[],
          'reminders': <Object?>[],
        }),
      );
      expect(old.vehicles.single.fuelEntries.single.odometerKm, 1500);
    });

    test('Geçersiz dosya anlaşılır hata verir', () {
      expect(
        () => BackupFile.parse('merhaba'),
        throwsA(isA<AppException>()),
      );
      expect(
        () => BackupFile.parse('{"schemaVersion": 9, "vehicle": {}}'),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('V10 hatırlatıcı ilerletme', () {
    test('Ay taşması ayın son gününe kırpılır', () {
      expect(
        ReminderAdvance.addMonthsClamped(DateTime(2027, 1, 31), 1),
        DateTime(2027, 2, 28),
      );
      expect(
        ReminderAdvance.addMonthsClamped(DateTime(2028, 1, 31), 1),
        DateTime(2028, 2, 29),
      );
      expect(
        ReminderAdvance.addMonthsClamped(DateTime(2026, 11, 15), 14),
        DateTime(2028, 1, 15),
      );
    });

    test('Tekrarsız hatırlatıcı tamamlanır, KM tekrarlı ileri alınır', () {
      final ServiceReminder once = ServiceReminder(
        id: 'r1',
        vehicleId: 'v1',
        ownerId: 'u1',
        type: ReminderType.custom,
        title: 'Tek sefer',
        targetKm: 20000,
        isCompleted: false,
        createdAt: DateTime(2026, 1, 1),
      );
      expect(
        ReminderAdvance.compute(
          reminder: once,
          currentOdometerKm: 19950,
          now: DateTime(2026, 12, 1),
        ).isCompleted,
        isTrue,
      );
      final ServiceReminder periodic = ServiceReminder(
        id: 'r2',
        vehicleId: 'v1',
        ownerId: 'u1',
        type: ReminderType.periodicService,
        title: 'Bakım',
        targetKm: 20000,
        intervalKm: 15000,
        isCompleted: false,
        createdAt: DateTime(2026, 1, 1),
      );
      final ReminderAdvance next = ReminderAdvance.compute(
        reminder: periodic,
        currentOdometerKm: 20100,
        now: DateTime(2026, 12, 1),
      );
      expect(next.isCompleted, isFalse);
      expect(next.targetKm, 35100);
    });
  });

  group('V10 tüketim motoru düzeltmeleri', () {
    FuelEntry fe(
      String id,
      int km,
      double liters, {
      bool full = true,
      String? sub,
      int day = 1,
    }) => FuelEntry(
      id: id,
      vehicleId: 'v1',
      ownerId: 'u1',
      odometerKm: km,
      liters: liters,
      pricePerLiter: 45,
      totalCost: liters * 45,
      isFullTank: full,
      fuelSubType: sub,
      recordedAt: DateTime(2026, 11, day),
      createdAt: DateTime(2026, 11, day),
    );

    test('Kısmi alım satır bazında sahte tüketim üretmez', () {
      final List<AnalyzedFuelEntry> a = FuelAnalysisEngine.analyzeEntries(
        <FuelEntry>[
          fe('a', 10000, 40),
          fe('b', 10500, 10, full: false, day: 5),
          fe('c', 11000, 30, day: 10),
        ],
      );
      expect(a[1].consumptionPer100Km, isNull);
      expect(a[1].costPerKm, isNull);
      // (10 + 30) / 1000 km = 4,0 L/100
      expect(a[2].consumptionPer100Km, closeTo(4.0, 0.001));
    });

    test('Öncesinde tam depo yoksa ilk tam depo yalnızca çapa olur', () {
      final List<AnalyzedFuelEntry> a = FuelAnalysisEngine.analyzeEntries(
        <FuelEntry>[
          fe('a', 10000, 15, full: false),
          fe('b', 10300, 35, day: 3),
          fe('c', 10800, 30, day: 8),
        ],
      );
      expect(a[1].consumptionPer100Km, isNull);
      expect(a[2].consumptionPer100Km, closeTo(6.0, 0.001));
    });

    test('Çift yakıtta LPG ve benzin litreleri karışmaz', () {
      final List<AnalyzedFuelEntry> a = FuelAnalysisEngine.analyzeEntries(
        <FuelEntry>[
          fe('l1', 1000, 40, sub: 'lpg'),
          fe('g1', 1200, 5, full: false, sub: 'gasoline', day: 2),
          fe('l2', 1500, 35, sub: 'lpg', day: 4),
        ],
      );
      expect(a.map((AnalyzedFuelEntry e) => e.entry.id), <String>[
        'l1',
        'g1',
        'l2',
      ]);
      // LPG zinciri: 35 L / 500 km = 7,0 (benzinin 5 L'si katılmaz)
      expect(a[2].consumptionPer100Km, closeTo(7.0, 0.001));
    });
  });
}
