import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/data/datasources/local/app_database.dart';
import 'package:yakit_takip/data/datasources/local/secure_session_vault.dart';
import 'package:yakit_takip/data/repositories/hybrid_auth_repository.dart';
import 'package:yakit_takip/data/repositories/hybrid_fleet_repository.dart';
import 'package:yakit_takip/data/services/auto_backup_store.dart';
import 'package:yakit_takip/data/services/demo_account.dart';
import 'package:yakit_takip/domain/entities/app_user.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/backup_codec.dart';
import 'package:yakit_takip/domain/services/review_prompt.dart';
import 'package:yakit_takip/presentation/providers/auth_provider.dart';
import 'package:yakit_takip/presentation/providers/auto_backup_provider.dart';

const AppConfig _config = AppConfig();
const String _password = 'Guclu#Sifre94';

class _User extends AuthController {
  _User(this.user);
  final AppUser user;
  @override
  AuthState build() => AuthState(isInitializing: false, user: user);
}

/// Bir kurulum: kendi veritabanı ve kasası vardır, [files] telefon yedeğiyle
/// sonraki kuruluma geçebilir.
class _Phone {
  _Phone(this.files) {
    addTearDown(() async {
      c?.dispose();
      await db.close();
      await _own.delete(recursive: true);
    });
  }

  final Directory files;
  // Bellekteki veritabanı bağlantılar arasında ortaktır, dosya değildir
  final Directory _own = Directory.systemTemp.createTempSync('kontak_tel');
  late final AppDatabase db = AppDatabase(
    factory: databaseFactoryFfiNoIsolate,
    customPath: p.join(_own.path, 'kayit.db'),
  );
  final InMemorySessionVault vault = InMemorySessionVault();
  ProviderContainer? c;

  late final HybridAuthRepository auth = HybridAuthRepository(
    database: db,
    sessionVault: vault,
    config: _config,
    pbkdf2Iterations: 500,
  );
  late final HybridFleetRepository fleet = HybridFleetRepository(
    database: db,
    sessionVault: vault,
    config: _config,
  );
  late final AutoBackupStore store = AutoBackupStore(base: () async => files);

  AutoBackupController as(AppUser user) {
    c?.dispose();
    c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sessionVaultProvider.overrideWithValue(vault),
        autoBackupStoreProvider.overrideWithValue(store),
        authControllerProvider.overrideWith(() => _User(user)),
      ],
    )..listen(autoBackupProvider, (_, _) {});
    return c!.read(autoBackupProvider.notifier);
  }

  Future<AutoBackupState> get state => c!.read(autoBackupProvider.future);

  Future<Vehicle> addBike(AppUser user, {int fills = 2}) async {
    final Vehicle v = await fleet.createVehicle(
      ownerId: user.id,
      name: 'Honda Activa',
      plate: '34 MOT 34',
      kind: VehicleKind.motorcycle,
      fuelType: FuelType.gasoline,
      initialKm: 0,
      tankCapacityLiters: 3.7,
    );
    for (int i = 1; i <= fills; i++) {
      await fleet.addFuelEntry(
        ownerId: user.id,
        vehicleId: v.id,
        odometerKm: i * 200,
        liters: 4,
        pricePerLiter: 50,
        totalCost: 200,
        isFullTank: true,
        recordedAt: DateTime(2026, 11, i),
      );
    }
    return v;
  }
}

Matcher _refused(String text) => throwsA(
  isA<AppException>().having(
    (AppException e) => e.message,
    'message',
    contains(text),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory files;
  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    files = await Directory.systemTemp.createTemp('kontak_yedek');
  });
  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    L10n.current = AppLanguage.turkish;
    await files.delete(recursive: true);
  });
  List<String> names() {
    final Directory d = Directory(p.join(files.path, AutoBackupStore.folder));
    return d.existsSync()
        ? (d.listSync().map((FileSystemEntity f) => p.basename(f.path)).toList()
            ..sort())
        : <String>[];
  }

  group('hesapsız kullanım', () {
    test('tek kullanıcıdır, çıkıp dönünce kayıtları yerindedir', () async {
      final _Phone phone = _Phone(files);
      final AppUser guest = await phone.auth.startAsGuest();
      expect(guest.isGuest, isTrue);
      expect((await phone.auth.restoreSession())?.id, guest.id);
      await phone.addBike(guest);

      await phone.auth.signOut();
      expect(await phone.auth.restoreSession(), isNull);
      expect((await phone.auth.startAsGuest()).id, guest.id);
      expect(await phone.fleet.listVehicles(guest.id), hasLength(1));
    });

    test('şifreyle, boş e-postayla veya anahtarla girilemez', () async {
      final _Phone phone = _Phone(files);
      final AppUser guest = await phone.auth.startAsGuest();
      for (final String email in <String>['', ' ']) {
        await expectLater(
          phone.auth.signIn(email: email, password: 'x'),
          throwsA(isA<AppException>()),
        );
        await expectLater(
          phone.auth.resetPasswordWithRecoveryKey(
            email: email,
            recoveryKey: 'ABCD-EFGH-JKLM',
            newPassword: _password,
          ),
          throwsA(isA<AppException>()),
        );
      }
      await expectLater(
        phone.auth.changePassword(
          userId: guest.id,
          currentPassword: '',
          newPassword: _password,
        ),
        throwsA(isA<AppException>()),
      );
    });

    test('hesap oluşturunca kimlik ve kayıtlar aynı kalır', () async {
      final _Phone phone = _Phone(files);
      final AppUser guest = await phone.auth.startAsGuest();
      await phone.addBike(guest);
      final AppUser user = (await phone.auth.register(
        fullName: 'Deneme Hesap',
        email: 'a@ornek.com',
        password: _password,
        guestId: guest.id,
      )).user;
      expect(user.id, guest.id);
      expect(user.createdAt, guest.createdAt);
      expect(user.isGuest, isFalse);

      await phone.auth.signOut();
      final AppUser again = await phone.auth.signIn(
        email: 'a@ornek.com',
        password: _password,
      );
      expect(await phone.fleet.listVehicles(again.id), hasLength(1));
      // Hesabı olan kullanıcı bu yolla ele geçirilemez
      await expectLater(
        phone.auth.register(
          fullName: 'Baska Kisi',
          email: 'b@ornek.com',
          password: _password,
          guestId: user.id,
        ),
        _refused('bulunamadı'),
      );
      // Yeni hesapsız kullanıcı boş başlar
      final AppUser fresh = await phone.auth.startAsGuest();
      expect(fresh.id, isNot(guest.id));
      expect(await phone.fleet.listVehicles(fresh.id), isEmpty);
    });

    test('silmek için şifre istenmez, hesaplı kullanıcıda istenir', () async {
      final _Phone phone = _Phone(files);
      final AppUser guest = await phone.auth.startAsGuest();
      await phone.addBike(guest);
      final AppUser user = (await phone.auth.register(
        fullName: 'Deneme Hesap',
        email: 'a@ornek.com',
        password: _password,
      )).user;
      await expectLater(
        phone.auth.deleteAccount(userId: user.id, password: ''),
        _refused('Şifre doğrulanamadı'),
      );
      await phone.auth.deleteAccount(userId: guest.id, password: '');
      expect(await phone.fleet.listVehicles(guest.id), isEmpty);
    });

    test('sunucu modunda açılmaz', () async {
      final _Phone phone = _Phone(files);
      final HybridAuthRepository remote = HybridAuthRepository(
        database: phone.db,
        sessionVault: phone.vault,
        config: const AppConfig(
          mode: DataBackendMode.remoteApi,
          apiBaseUrl: 'https://ornek.test/api/v1',
        ),
      );
      await expectLater(remote.startAsGuest(), _refused('hesap gerekir'));
    });
  });

  group('otomatik yedek', () {
    test('yeniden kurulumda önerilir ve eksiksiz geri gelir', () async {
      final _Phone old = _Phone(files);
      final AppUser before = await old.auth.startAsGuest();
      final Vehicle bike = await old.addBike(before, fills: 3);
      await old.fleet.addExpense(
        ownerId: before.id,
        vehicleId: bike.id,
        category: ExpenseCategory.mtv,
        title: '',
        amount: 900,
        recordedAt: DateTime(2026, 7, 1),
      );
      final AutoBackupController first = old.as(before);
      await first.run();
      expect(names(), <String>['hesapsiz.json']);
      // Kendi yazdığı dosya "bulunan yedek" sayılmaz
      expect((await old.state).found, isNull);

      final _Phone fresh = _Phone(files);
      final AppUser after = await fresh.auth.startAsGuest();
      final AutoBackupController next = fresh.as(after);
      final FoundBackup found = (await fresh.state).found!;
      expect((found.vehicles, found.records), (1, 4));
      // Boş hesap arka plana geçince yedeğe dokunmaz
      await next.run();
      expect((await fresh.state).found, isNotNull);

      final ImportReport report = await next.restore();
      expect((report.imported, report.rejected), (4, 0));
      final Vehicle v = (await fresh.fleet.listVehicles(after.id)).single;
      expect(v.kind, VehicleKind.motorcycle);
      expect(v.tankCapacityLiters, 3.7);
      expect((await fresh.state).found, isNull);
      expect(names(), <String>['hesapsiz.json']);
      expect(
        (jsonDecode(
          await File(
            p.join(files.path, AutoBackupStore.folder, 'hesapsiz.json'),
          ).readAsString(),
        ) as Map<String, Object?>)['owner'],
        after.id,
      );
    });

    test('öneri geçilip yeni kayıt girilince eski yedek durur', () async {
      final _Phone old = _Phone(files);
      final AppUser before = await old.auth.startAsGuest();
      await old.addBike(before, fills: 5);
      await old.as(before).run();

      final _Phone fresh = _Phone(files);
      final AppUser after = await fresh.auth.startAsGuest();
      await fresh.addBike(after, fills: 1);
      await fresh.as(after).run();
      expect(names(), <String>['hesapsiz.json', 'hesapsiz.onceki.json']);
      expect((await fresh.state).found?.records, 5);

      // Bir kez daha kuruldu: kaydı çok olan eski yedek kaybolmaz
      final _Phone third = _Phone(files);
      final AppUser last = await third.auth.startAsGuest();
      await third.addBike(last, fills: 2);
      await third.as(last).run();
      expect((await third.state).found?.records, 5);
    });

    test('hesaplı yedek yalnızca aynı e-postaya önerilir', () async {
      Future<AppUser> account(_Phone phone, String email) async =>
          (await phone.auth.register(
            fullName: 'Deneme Hesap',
            email: email,
            password: _password,
          )).user;
      final _Phone old = _Phone(files);
      final AppUser before = await account(old, 'a@ornek.com');
      await old.addBike(before);
      await old.as(before).run();
      expect(names().single, isNot(contains('ornek')));
      // Aynı telefondaki hesapsız kullanıcıya söylenmez
      old.as(await old.auth.startAsGuest());
      expect((await old.state).otherAccount, isFalse);

      final _Phone fresh = _Phone(files);
      fresh.as(await fresh.auth.startAsGuest());
      expect((await fresh.state).found, isNull);
      expect((await fresh.state).otherAccount, isTrue);
      fresh.as(await account(fresh, 'b@ornek.com'));
      expect((await fresh.state).found, isNull);
      fresh.as(await account(fresh, 'A@ornek.com'));
      expect((await fresh.state).found?.records, 2);
    });

    test('kapatınca, araçlar veya hesap silinince dosya kalkar', () async {
      final _Phone phone = _Phone(files);
      final AppUser guest = await phone.auth.startAsGuest();
      final Vehicle bike = await phone.addBike(guest);
      final AutoBackupController backup = phone.as(guest);
      await backup.run();
      await backup.setEnabled(false);
      expect(names(), isEmpty);
      await backup.run();
      expect(names(), isEmpty);
      await backup.setEnabled(true);
      expect(names(), hasLength(1));

      // Hesaba çevrilince eski adlı dosya kalmaz
      final AppUser user = (await phone.auth.register(
        fullName: 'Deneme Hesap',
        email: 'a@ornek.com',
        password: _password,
        guestId: guest.id,
      )).user;
      await phone.as(user).run();
      expect(names(), hasLength(1));
      expect(names().single, isNot('hesapsiz.json'));

      await phone.fleet.deleteVehicle(ownerId: user.id, vehicleId: bike.id);
      await phone.as(user).run();
      expect(names(), isEmpty);
    });

    test(
      'dosyada şifre ve fotoğraf yolu yoktur, bozuk dosya atlanır',
      () async {
        final _Phone phone = _Phone(files);
        final AppUser guest = await phone.auth.startAsGuest();
        await phone.addBike(guest);
        await phone.as(guest).run();
        final File f = File(
          p.join(files.path, AutoBackupStore.folder, 'hesapsiz.json'),
        );
        expect(await f.readAsString(), isNot(contains('hash')));
        expect(await f.readAsString(), isNot(contains('ImagePath')));

        await f.writeAsString('{"vehicles": [');
        final _Phone fresh = _Phone(files);
        fresh.as(await fresh.auth.startAsGuest());
        expect((await fresh.state).found, isNull);
        expect((await fresh.state).enabled, isTrue);
      },
    );

    test('demo hesap ve iPhone kapsam dışıdır', () async {
      final _Phone phone = _Phone(files);
      phone.as(
        await phone.auth.signIn(
          email: DemoAccount.email,
          password: DemoAccount.password,
        ),
      );
      expect((await phone.state).available, isFalse);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      phone.as(await phone.auth.startAsGuest());
      expect((await phone.state).available, isFalse);
    });

    test('telefon yedeği yalnızca bu klasörü alır', () {
      const String res = 'android/app/src/main/res/xml';
      for (final (String file, int times) in <(String, int)>[
        ('backup_rules.xml', 1),
        ('data_extraction_rules.xml', 2),
      ]) {
        final String xml = File('$res/$file').readAsStringSync();
        expect(
          RegExp('<include [^>]*>')
              .allMatches(xml)
              .map((RegExpMatch m) => m[0]),
          List<String>.filled(
            times,
            '<include domain="file" path="${AutoBackupStore.folder}/" />',
          ),
        );
      }
    });
  });

  group('araç türü', () {
    test('eski veritabanında araçlar otomobil olur', () async {
      final String path = p.join(files.path, 'eski.db');
      AppDatabase open() =>
          AppDatabase(factory: databaseFactoryFfiNoIsolate, customPath: path);
      AppDatabase db = open();
      final Database raw = await db.database;
      await raw.insert('users', <String, Object?>{
        'id': 'u',
        'full_name': '',
        'email': '',
        'password_hash': '',
        'recovery_hash': '',
        'created_at': DateTime(2026).toIso8601String(),
      });
      await raw.execute('ALTER TABLE vehicles DROP COLUMN vehicle_type');
      await raw.execute(
        "INSERT INTO vehicles (id, owner_id, name, plate, fuel_type, initial_km, created_at) VALUES ('v','u','Clio','34 A 1','diesel',0,'2026-01-01')",
      );
      await raw.setVersion(5);
      await db.close();

      db = open();
      final HybridFleetRepository fleet = HybridFleetRepository(
        database: db,
        sessionVault: InMemorySessionVault(),
        config: _config,
      );
      expect((await fleet.listVehicles('u')).single.kind, VehicleKind.car);
      Future<VehicleKind> edit(VehicleKind? kind) async {
        await fleet.updateVehicle(
          ownerId: 'u',
          vehicleId: 'v',
          name: 'Clio',
          plate: '34 A 12',
          kind: kind,
          fuelType: FuelType.gasoline,
          initialKm: 0,
        );
        return (await fleet.listVehicles('u')).single.kind;
      }

      expect(await edit(VehicleKind.commercial), VehicleKind.commercial);
      expect(await edit(null), VehicleKind.commercial);
      await db.close();
    });
  });

  test('puan yeterince kullanınca ve yalnızca bir kez istenir', () {
    final DateTime start = DateTime(2026, 12, 1, 12);
    bool due({int fills = 5, int days = 7, bool asked = false}) =>
        ReviewPrompt.due(
          fills: fills,
          startedAt: start,
          askedBefore: asked,
          now: start.add(Duration(days: days)),
        );
    expect(due(), isTrue);
    expect(due(fills: 4), isFalse);
    expect(due(days: 6), isFalse);
    expect(due(asked: true), isFalse);
  });
}
