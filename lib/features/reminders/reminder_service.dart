import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'reminder_planner.dart';

/// Schedules local notifications. Only Android & iOS can schedule; browsers
/// cannot, so reminders are off on web.
class ReminderService {
  ReminderService({this.onOpen});

  /// Called with the route when a notification is tapped.
  void Function(String route)? onOpen;

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  String _lastSignature = '';

  static bool get supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_notification'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        final route = r.payload;
        if (route != null && route.isNotEmpty) onOpen?.call(route);
      },
    );
    _ready = true;
  }

  /// Route of the notification that launched the app, if any.
  Future<String?> launchRoute() async {
    if (!supported) return null;
    await _init();
    final d = await _plugin.getNotificationAppLaunchDetails();
    return d?.didNotificationLaunchApp == true ? d?.notificationResponse?.payload : null;
  }

  /// Asks the OS for permission. Returns whether notifications may be shown.
  Future<bool> requestPermission() async {
    if (!supported) return false;
    await _init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
  }

  /// Android 12+: whether reminders can fire at the exact minute. Without
  /// the "Alarms & reminders" permission Android may delay them up to ~1 h.
  Future<bool> canScheduleExact() async {
    if (!supported || defaultTargetPlatform != TargetPlatform.android) return true;
    await _init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.canScheduleExactNotifications() ?? true;
  }

  /// Opens the system screen to allow exact alarms; forces a re-schedule.
  Future<bool> requestExact() async {
    await _init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final ok = await android?.requestExactAlarmsPermission() ?? true;
    _lastSignature = '';
    return ok;
  }

  /// Replaces all pending notifications with [plan] (no-op when unchanged).
  Future<void> apply(List<PlannedReminder> plan) async {
    if (!supported) return;
    final signature = plan.map((p) => '${p.at.millisecondsSinceEpoch}|${p.title}|${p.body}|${p.route}').join('\n');
    if (signature == _lastSignature) return;
    await _init();
    await _plugin.cancelAllPendingNotifications();

    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final exact = await android?.canScheduleExactNotifications() ?? true;
    final mode = exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;

    for (final (i, p) in plan.indexed) {
      await _plugin.zonedSchedule(
        id: i + 1,
        title: p.title,
        body: p.body,
        payload: p.route,
        scheduledDate: tz.TZDateTime.from(p.at, tz.local),
        notificationDetails: NotificationDetails(android: _channel(p.channel), iOS: const DarwinNotificationDetails()),
        androidScheduleMode: mode,
      );
    }
    _lastSignature = signature;
  }

  static AndroidNotificationDetails _channel(ReminderChannel c) => switch (c) {
        ReminderChannel.tasks => const AndroidNotificationDetails('tasks', 'Nhắc việc',
            channelDescription: 'Việc đến giờ và tóm tắt việc trong ngày', importance: Importance.high, priority: Priority.high),
        ReminderChannel.habits => const AndroidNotificationDetails('habits', 'Nhắc thói quen',
            channelDescription: 'Nhắc thói quen chưa xong theo giờ đã đặt'),
        ReminderChannel.bills => const AndroidNotificationDetails('bills', 'Hoá đơn',
            channelDescription: 'Hoá đơn và khoản định kỳ sắp đến hạn'),
        ReminderChannel.review => const AndroidNotificationDetails('review', 'Review',
            channelDescription: 'Nhắc review tuần (tối Chủ nhật) và tháng'),
      };
}

final reminderServiceProvider = Provider<ReminderService>((_) => ReminderService());
