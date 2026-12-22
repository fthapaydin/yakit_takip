import 'dart:io' show Platform;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../core/l10n/l10n.dart';
import '../../domain/services/reminder_notification_planner.dart';

/// V10 — Hatırlatıcılar için yalnızca cihaz içi (yerel) bildirimler.
/// Sunucuya hiçbir şey gönderilmez. Eklenti bulunmayan ortamlarda (test,
/// desteklenmeyen platform) tüm çağrılar sessizce etkisiz kalır.
class ReminderNotificationService {
  ReminderNotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  Future<bool>? _ready;

  static const String _channelId = 'kontak_reminders';
  static NotificationDetails get _details => NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      tr('Bakım ve yasal hatırlatıcılar'),
      channelDescription: tr(
        'Muayene, sigorta, MTV ve periyodik bakım tarihleri yaklaşınca',
      ),
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      visibility: NotificationVisibility.private,
    ),
    iOS: const DarwinNotificationDetails(),
  );

  bool get _supported => Platform.isAndroid || Platform.isIOS;

  Future<bool> _ensureReady() {
    return _ready ??= () async {
      if (!_supported) return false;
      try {
        tz_data.initializeTimeZones();
        // Uygulama Türkiye'ye özgüdür; TR 2016'dan beri yaz saati uygulamaz.
        tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
        await _plugin.initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings('@mipmap/ic_launcher'),
            iOS: DarwinInitializationSettings(
              requestAlertPermission: false,
              requestSoundPermission: false,
              requestBadgePermission: false,
            ),
          ),
        );
        return true;
      } catch (_) {
        return false;
      }
    }();
  }

  /// Android 13+ POST_NOTIFICATIONS / iOS izin istemi. Exact alarm izni
  /// istenmez: inexact zamanlama hatırlatıcı için yeterlidir.
  Future<void> requestPermission() async {
    if (!await _ensureReady()) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      await _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, sound: true);
    } catch (_) {
      // İzin reddi uygulama akışını bozmaz
    }
  }

  /// İdempotent: bekleyen tüm bildirimler iptal edilip plan yeniden kurulur.
  Future<void> reschedule(List<PlannedNotification> planned) async {
    if (!await _ensureReady()) return;
    try {
      await _plugin.cancelAllPendingNotifications();
      for (final PlannedNotification n in planned) {
        await _plugin.zonedSchedule(
          id: n.id,
          title: n.title,
          body: n.body,
          scheduledDate: tz.TZDateTime.from(n.when, tz.local),
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (_) {
      // Bildirim kurulamazsa hatırlatıcı ana ekranda görünmeye devam eder
    }
  }

  Future<void> showNow({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!await _ensureReady()) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _details,
      );
    } catch (_) {}
  }

  /// Çıkışta: başka kullanıcının hatırlatıcıları cihazda bildirim vermesin.
  Future<void> cancelAll() async {
    if (!await _ensureReady()) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }
}

final Provider<ReminderNotificationService>
reminderNotificationServiceProvider = Provider<ReminderNotificationService>((
  Ref ref,
) {
  return ReminderNotificationService();
});
