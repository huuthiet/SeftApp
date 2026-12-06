import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'reminder_actions.dart';
import 'reminder_planner.dart';

/// Schedules local notifications. Only Android & iOS can schedule; browsers
/// cannot, so reminders are off on web.
///
/// Habit and task reminders carry buttons ("✓ Đã xong" / "+1 cốc" and
/// "Để sau"), handled by [reminderActionBackground] without opening the app.
class ReminderService {
  ReminderService({this.onOpen, this.onAction});

  /// Called with the route when a notification is tapped.
  void Function(String route)? onOpen;

  /// A button pressed while the app is in the foreground (iOS; Android
  /// sends buttons to the background handler).
  void Function(String actionId, String? payload)? onAction;

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  String _lastSignature = '';

  static bool get supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  /// iOS: buttons come from a category registered at start-up (fixed labels).
  static const _habitCategory = 'habit';
  static const _taskCategory = 'task';

  Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));
    }
    List<DarwinNotificationAction> buttons(String done) => [
          DarwinNotificationAction.plain(ReminderActions.done, done),
          DarwinNotificationAction.plain(ReminderActions.snooze, 'Để sau'),
        ];
    await _plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('@drawable/ic_notification'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [
            DarwinNotificationCategory(_habitCategory, actions: buttons('✓ Xong')),
            DarwinNotificationCategory(_taskCategory, actions: buttons('✓ Hoàn thành')),
          ],
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        final action = r.actionId;
        if (action != null && action.isNotEmpty) {
          onAction?.call(action, r.payload);
          return;
        }
        final route = r.payload;
        if (route != null && route.isNotEmpty) onOpen?.call(route);
      },
      onDidReceiveBackgroundNotificationResponse: reminderActionBackground,
    );
    _ready = true;
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Route of the notification that launched the app, if any.
  Future<String?> launchRoute() async {
    if (!supported) return null;
    await _init();
    final d = await _plugin.getNotificationAppLaunchDetails();
    final r = d?.notificationResponse;
    if (d?.didNotificationLaunchApp != true || (r?.actionId?.isNotEmpty ?? false)) return null;
    return r?.payload;
  }

  /// Asks the OS for permission. Returns whether notifications may be shown.
  Future<bool> requestPermission() async {
    if (!supported) return false;
    await _init();
    final android = _android;
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
  }

  /// Whether the OS currently lets the app show notifications (the user can
  /// turn them off in the phone's settings at any time).
  Future<bool> permitted() async {
    if (!supported) return false;
    await _init();
    final android = _android;
    if (android != null) return await android.areNotificationsEnabled() ?? true;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    final p = await ios?.checkPermissions();
    return p?.isEnabled ?? true;
  }

  /// Android 12+: whether reminders can fire at the exact minute. Without
  /// the "Alarms & reminders" permission Android may delay them up to ~1 h.
  Future<bool> canScheduleExact() async {
    if (!supported || defaultTargetPlatform != TargetPlatform.android) return true;
    await _init();
    return await _android?.canScheduleExactNotifications() ?? true;
  }

  /// Opens the system screen to allow exact alarms; forces a re-schedule.
  Future<bool> requestExact() async {
    await _init();
    final ok = await _android?.requestExactAlarmsPermission() ?? true;
    _lastSignature = '';
    return ok;
  }

  /// Replaces all pending notifications with [plan] (no-op when unchanged).
  /// [sound] off: reminders still pop up, without ringing or vibrating.
  Future<void> apply(List<PlannedReminder> plan, {bool sound = true, int snoozeMinutes = 10}) async {
    if (!supported) return;
    final signature = '$sound|$snoozeMinutes\n${plan.map((p) => '${p.at.millisecondsSinceEpoch}|${p.title}|${p.body}|${p.route}|${p.doneLabel}').join('\n')}';
    if (signature == _lastSignature) return;
    await _init();
    await _removeOldChannels();
    await _plugin.cancelAllPendingNotifications();

    final exact = await _android?.canScheduleExactNotifications() ?? true;
    final mode = exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;

    for (final (i, p) in plan.indexed) {
      await _plugin.zonedSchedule(
        id: i + 1,
        title: p.title,
        body: p.body,
        payload: p.route,
        scheduledDate: tz.TZDateTime.from(p.at, tz.local),
        notificationDetails: details(p, sound: sound, snoozeMinutes: snoozeMinutes),
        androidScheduleMode: mode,
      );
    }
    _lastSignature = signature;
  }

  /// Short confirmation after a button ("✓ Uống nước · 3/8 cốc"). Quiet,
  /// and gone after a few seconds.
  Future<void> showFeedback(String text) async {
    if (!supported) return;
    await _init();
    await _plugin.show(
      id: ReminderActions.feedbackId,
      title: text,
      body: null,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'feedback',
          'Xác nhận thao tác',
          channelDescription: 'Báo ngắn sau khi bấm nút trên thông báo',
          importance: Importance.low,
          priority: Priority.low,
          playSound: false,
          enableVibration: false,
          timeoutAfter: 4000,
        ),
        iOS: DarwinNotificationDetails(presentSound: false),
      ),
    );
  }

  /// Notification look & buttons for [p]. Public for tests.
  @visibleForTesting
  static NotificationDetails details(PlannedReminder p, {required bool sound, required int snoozeMinutes}) {
    final buttons = p.action == ReminderAction.none || p.doneLabel == null
        ? const <AndroidNotificationAction>[]
        : [
            AndroidNotificationAction(ReminderActions.done, p.doneLabel!, cancelNotification: true),
            AndroidNotificationAction(ReminderActions.snooze, 'Để sau $snoozeMinutes phút', cancelNotification: true),
          ];
    final (id, name, description, importance) = switch (p.channel) {
      ReminderChannel.tasks => ('tasks', 'Nhắc việc', 'Việc đến giờ và tóm tắt việc trong ngày', Importance.high),
      ReminderChannel.habits => ('habits', 'Nhắc thói quen', 'Nhắc thói quen chưa xong theo giờ đã đặt', Importance.high),
      ReminderChannel.bills => ('bills', 'Hoá đơn', 'Hoá đơn và khoản định kỳ sắp đến hạn', Importance.high),
      ReminderChannel.review => ('review', 'Review', 'Nhắc review tuần (tối Chủ nhật) và tháng', Importance.defaultImportance),
    };
    // Android fixes sound & importance when a channel is first created, so
    // the silent variant is a separate channel.
    return NotificationDetails(
      android: AndroidNotificationDetails(
        sound ? '${id}_v2' : '${id}_quiet',
        sound ? name : '$name (im lặng)',
        channelDescription: description,
        importance: importance,
        priority: importance == Importance.high ? Priority.high : Priority.defaultPriority,
        playSound: sound,
        enableVibration: sound,
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.private,
        actions: buttons,
      ),
      iOS: DarwinNotificationDetails(
        presentSound: sound,
        sound: null,
        categoryIdentifier: switch (p.action) {
          ReminderAction.habit => _habitCategory,
          ReminderAction.task => _taskCategory,
          ReminderAction.none => null,
        },
      ),
    );
  }

  bool _channelsCleaned = false;

  /// Channels from before buttons & sound settings (quiet habit reminders).
  Future<void> _removeOldChannels() async {
    if (_channelsCleaned) return;
    _channelsCleaned = true;
    final android = _android;
    if (android == null) return;
    for (final id in ['tasks', 'habits', 'bills', 'review']) {
      try {
        await android.deleteNotificationChannel(channelId: id);
      } catch (_) {}
    }
  }
}

final reminderServiceProvider = Provider<ReminderService>((_) => ReminderService());
