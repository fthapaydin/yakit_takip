import 'package:flutter_test/flutter_test.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/services/nearby_fuel_price_engine.dart';
import 'package:yakit_takip/domain/services/reminder_notification_planner.dart';

ServiceReminder _r(
  String id, {
  DateTime? date,
  int? km,
  bool done = false,
  String title = 'TÜVTÜRK Muayene',
}) => ServiceReminder(
  id: id,
  vehicleId: 'v1',
  ownerId: 'u1',
  type: ReminderType.tuvturkInspection,
  title: title,
  targetDate: date,
  targetKm: km,
  isCompleted: done,
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  final DateTime now = DateTime(2026, 12, 22, 14);

  test(
    'Tarihli hatırlatıcı: 7 gün önce ve hedef gün 09:00, plakasız metin',
    () {
      final List<PlannedNotification> plan = ReminderNotificationPlanner.plan(
        <ServiceReminder>[_r('a', date: DateTime(2027, 1, 15))],
        now: now,
      );
      expect(plan, hasLength(2));
      expect(plan.first.when, DateTime(2027, 1, 8, 9));
      expect(plan.last.when, DateTime(2027, 1, 15, 9));
      expect(plan.first.body, contains('7 gün kaldı'));
      expect(plan.last.body, contains('bugün son gün'));
      expect(plan.first.id, isNot(plan.last.id));
    },
  );

  test('Geçmiş zamanlar, tamamlananlar ve yalnız KM olanlar planlanmaz', () {
    final List<PlannedNotification> plan = ReminderNotificationPlanner.plan(
      <ServiceReminder>[
        _r('past', date: DateTime(2026, 12, 1)),
        _r('soon', date: DateTime(2026, 12, 25)), // erken uyarı geçmişte
        _r('done', date: DateTime(2027, 3, 1), done: true),
        _r('km', km: 150000),
      ],
      now: now,
    );
    expect(plan, hasLength(1));
    expect(plan.single.when, DateTime(2026, 12, 25, 9));
  });

  test('Bildirim sayısı iOS sınırının altında tutulur, kimlikler kararlı', () {
    final List<PlannedNotification> plan = ReminderNotificationPlanner.plan(
      List<ServiceReminder>.generate(
        50,
        (int i) => _r('r$i', date: DateTime(2027, 2, 1).add(Duration(days: i))),
      ),
      now: now,
    );
    expect(plan.length, ReminderNotificationPlanner.maxScheduled);
    expect(
      ReminderNotificationPlanner.stableId('abc', 'due'),
      ReminderNotificationPlanner.stableId('abc', 'due'),
    );
    expect(ReminderNotificationPlanner.stableId('abc', 'due'), greaterThan(0));
  });

  test('KM eşiği yalnızca ilk geçişte tetiklenir', () {
    final List<ServiceReminder> rs = <ServiceReminder>[
      _r('bakim', km: 150000, title: 'Periyodik Bakım'),
    ];
    expect(
      ReminderNotificationPlanner.crossedKmThreshold(
        rs,
        previousKm: 149000,
        currentKm: 149600,
      ),
      hasLength(1),
    );
    // Zaten eşiğin içindeyken yeni kayıt tekrar bildirim üretmez
    expect(
      ReminderNotificationPlanner.crossedKmThreshold(
        rs,
        previousKm: 149600,
        currentKm: 149900,
      ),
      isEmpty,
    );
    expect(
      ReminderNotificationPlanner.kmBody(rs.single, 150200),
      contains('200 km gecikti'),
    );
  });

  test('İl seçicide büyük iller üstte, 81 il eksiksiz', () {
    expect(kProvincePickerOrder.take(3), <String>[
      'İstanbul',
      'Ankara',
      'İzmir',
    ]);
    expect(kProvincePickerOrder.toSet().length, kTurkishProvinces.length);
  });
}
