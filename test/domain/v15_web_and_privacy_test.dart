import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/data/datasources/local/app_database.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/data/datasources/remote/remote_api_client.dart';
import 'package:yakit_takip/data/repositories/hybrid_auth_repository.dart';
import 'package:yakit_takip/data/repositories/hybrid_fleet_repository.dart';
import 'package:yakit_takip/domain/entities/app_user.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/glovebox_profile.dart';
import 'package:yakit_takip/domain/entities/photo_ref.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/odometer_ocr_parser.dart';
import 'package:yakit_takip/domain/services/privacy_policy.dart';

void main() {
  sqfliteFfiInit();

  group('Gizlilik politikası', () {
    test('web sayfaları metinle aynıdır', () {
      for (final (AppLanguage language, String file) in <(AppLanguage, String)>[
        (AppLanguage.turkish, 'webapp/public/gizlilik.html'),
        (AppLanguage.english, 'webapp/public/privacy.html'),
      ]) {
        expect(
          File(file).readAsStringSync().replaceAll('\r\n', '\n'),
          privacyPageHtml(language),
          reason: 'dart run tool/build_privacy_pages.dart çalıştırın',
        );
      }
    });

    test('iki dilde aynı bölümler vardır', () {
      final List<PolicySection> tr = privacyPolicy(AppLanguage.turkish);
      final List<PolicySection> en = privacyPolicy(AppLanguage.english);
      expect(en.length, tr.length);
      for (int i = 0; i < tr.length; i++) {
        expect(
          en[i].paragraphs.length,
          tr[i].paragraphs.length,
          reason: tr[i].title,
        );
      }
    });
  });

  group('Fişte net kalan yerler', () {
    List<OcrLine> page(List<String> rows) => <OcrLine>[
      for (int i = 0; i < rows.length; i++)
        OcrLine(
          text: rows[i],
          left: 20,
          top: 30.0 * i,
          right: 20 + 12.0 * rows[i].length,
          bottom: 30.0 * i + 20,
        ),
    ];
    List<String> kept(List<String> rows) =>
        OdometerOcrParser.harmlessLines(page(rows))
            .map((OcrLine l) => l.text)
            .toList();

    test('bozuk okunan kart satırı ve tanınmayan yazı net kalmaz', () {
      for (final String card in <String>[
        '5400 **** **** 1923',
        '5400 Kkkk Fk ok x 1923',
        '5400 **** sees 1923',
        'Sago ster tes 1923',
      ]) {
        expect(
          kept(<String>[
            'OPET PETROLCÜLÜK A.Ş.',
            'MASLAK V.D. 6460028512',
            'TARİH: 22.12.2026 SAAT: 08:15',
            '42,500 LT X 46,90',
            'TOPLAM *1.993,25',
            card,
            'ONAY KODU: 884120',
          ]),
          <String>[
            'OPET PETROLCÜLÜK A.Ş.',
            'TARİH: 22.12.2026 SAAT: 08:15',
            '42,500 LT X 46,90',
            'TOPLAM *1.993,25',
          ],
          reason: card,
        );
      }
    });

    test('faturadaki ad ve adres net kalmaz', () {
      expect(
        kept(<String>[
          'E-ARŞİV FATURA',
          'SAYIN',
          'AYŞE YILMAZ',
          'ÇINAR SOK. NO 5 KADIKÖY',
          'VKN: 7320918273',
          'MİKTAR 50,00 LT',
          'ÖDENECEK TUTAR 2.340,00 TL',
        ]),
        <String>[
          'E-ARŞİV FATURA',
          'MİKTAR 50,00 LT',
          'ÖDENECEK TUTAR 2.340,00 TL',
        ],
      );
    });

    test('yarısı okunan fişteki numara kalıntısı net kalmaz', () {
      expect(kept(<String>['8512', '*1.993,25', 'U: 884120']), <String>[
        '*1.993,25',
      ]);
    });

    test('"@" yerine "©" okunan pompa satırı', () {
      final ReceiptFuelSuggestion r =
          OdometerOcrParser.extractReceiptSuggestion(
            'SHELL\nVAT NO: GB 1\n42.50 L © 146.9p/L\nTOTAL £62.43',
          );
      expect((r.liters, r.unitPrice, r.totalCost), (42.5, 1.47, 62.43));
    });

    test('kadrandaki sayılar net kalır', () {
      expect(kept(<String>['142650 km', 'TRIP 124.3']), hasLength(2));
    });

    test('eğik satırın alanı komşu satırlara taşmaz', () {
      // 400 piksel boyunca 40 piksel inen, 20 piksel yüksekliğinde yazı
      const OcrLine line = OcrLine(
        text: 'TOPLAM *1.993,25',
        left: 0,
        top: 100,
        right: 400,
        bottom: 160,
        angle: 0.0996687,
      );
      final List<OcrNormalizedBox> boxes = OdometerOcrParser.lineBoxes(
        line,
        width: 1000,
        height: 1000,
      );
      expect(boxes.first.top, closeTo(0.1, 0.005));
      expect(boxes.last.bottom, closeTo(0.16, 0.005));
      for (final OcrNormalizedBox b in boxes) {
        expect(b.bottom - b.top, lessThan(0.03));
      }
    });
  });

  test(
    'cihazdaki hesap silinince yalnızca o hesabın kayıtları gider',
    () async {
      final AppDatabase database = AppDatabase(
        factory: databaseFactoryFfi,
        customPath: inMemoryDatabasePath,
      );
      addTearDown(database.close);
      final InMemorySessionVault vault = InMemorySessionVault();
      const AppConfig config = AppConfig(mode: DataBackendMode.localSecure);
      final HybridAuthRepository auth = HybridAuthRepository(
        database: database,
        sessionVault: vault,
        config: config,
        pbkdf2Iterations: 500,
      );
      final HybridFleetRepository fleet = HybridFleetRepository(
        database: database,
        sessionVault: vault,
        config: config,
      );

      Future<String> seed(String email) async {
        final AppUser user = (await auth.register(
          fullName: 'Test Kullanıcı',
          email: email,
          password: 'Guclu#Sifre94',
        )).user;
        final Vehicle v = await fleet.createVehicle(
          ownerId: user.id,
          name: 'Clio',
          plate: '34 ABC 123',
          fuelType: FuelType.diesel,
          initialKm: 1000,
        );
        await fleet.addExpense(
          ownerId: user.id,
          vehicleId: v.id,
          category: ExpenseCategory.maintenance,
          title: 'Yağ',
          amount: 900,
          recordedAt: DateTime(2026, 5, 1),
        );
        await fleet.saveGloveboxProfile(
          VehicleGloveboxProfile(vehicleId: v.id, ownerId: user.id),
        );
        return user.id;
      }

      final String other = await seed('diger@ornek.com');
      final String mine = await seed('ben@ornek.com');

      await expectLater(
        auth.deleteAccount(userId: mine, password: 'yanlis'),
        throwsA(isA<AppException>()),
      );
      expect(await fleet.listVehicles(mine), hasLength(1));

      await auth.deleteAccount(userId: mine, password: 'Guclu#Sifre94');
      expect(await auth.restoreSession(), isNull);
      final Database db = await database.database;
      for (final String table in <String>[
        'vehicles',
        'vehicle_expenses',
        'vehicle_glovebox_profiles',
      ]) {
        final List<Map<String, Object?>> rows = await db.query(table);
        expect(rows.map((r) => r['owner_id']), <String>[other], reason: table);
      }
      expect(await db.query('users'), hasLength(1));
    },
  );

  group('Sunucu kayıtları', () {
    HybridFleetRepository repo(MockClientHandler handler) {
      const String url = 'https://ornek.test/api/v1';
      return HybridFleetRepository(
        database: AppDatabase(
          factory: databaseFactoryFfi,
          customPath: inMemoryDatabasePath,
        ),
        sessionVault: InMemorySessionVault(),
        config: const AppConfig(
          mode: DataBackendMode.remoteApi,
          apiBaseUrl: url,
        ),
        remoteClient: RemoteApiClient(
          baseUrl: url,
          httpClient: MockClient(handler),
        ),
      );
    }

    test('fotoğraf sunucudan okunur', () async {
      final HybridFleetRepository r = repo((http.Request q) async {
        expect(q.url.path, '/api/v1/fuel-entries/e1/image');
        return http.Response(
          jsonEncode(<String, Object?>{
            'imageBase64': base64Encode(<int>[1, 2, 3]),
          }),
          200,
        );
      });
      final Uint8List? photo = await r.loadPhoto(PhotoRef.fuelEntry('e1'));
      expect(photo, <int>[1, 2, 3]);
    });

    test(
      'düzenlemede dokunulmayan fotoğraf korunur, kaldırılan silinir',
      () async {
        final List<Map<String, Object?>> sent = <Map<String, Object?>>[];
        final HybridFleetRepository r = repo((http.Request q) async {
          sent.add(jsonDecode(q.body) as Map<String, Object?>);
          return http.Response('{"updated":true}', 200);
        });
        Future<void> save(String? photo) => r.updateFuelEntry(
          ownerId: 'u',
          entryId: 'e1',
          vehicleId: 'v',
          odometerKm: 1500,
          liters: 40,
          pricePerLiter: 50,
          totalCost: 2000,
          isFullTank: true,
          recordedAt: DateTime(2026, 5, 1),
          odometerImagePath: photo,
        );
        await save(PhotoRef.fuelEntry('e1'));
        await save(null);
        expect(sent[0].containsKey('odometerImageBase64'), isFalse);
        expect(sent[1].containsKey('odometerImageBase64'), isTrue);
        expect(sent[1]['odometerImageBase64'], isNull);
      },
    );

    test('istek sınırına takılan kayıt beklenip yeniden gönderilir', () async {
      int calls = 0;
      final HybridFleetRepository r = repo((http.Request q) async {
        calls++;
        return calls == 1
            ? http.Response(
                '{}',
                429,
                headers: <String, String>{'retry-after': '1'},
              )
            : http.Response('{"vehicles":[]}', 200);
      });
      expect(await r.listVehicles('u'), isEmpty);
      expect(calls, 2);
    });
  });
}
