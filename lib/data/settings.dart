import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Overridden in `main` (and tests) with a loaded instance.
final sharedPreferencesProvider = Provider<SharedPreferences>((_) => throw UnimplementedError('override in main'));

/// App preferences stored in shared_preferences (not in the DB, so they
/// survive a backup restore and are readable before the DB opens).
@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.notificationsEnabled = false,
    this.taskReminders = true,
    this.taskLeadMinutes = 0,
    this.dailyDigest = true,
    this.digestMinutes = 8 * 60,
    this.habitReminders = true,
    this.billReminders = true,
    this.billDaysBefore = 1,
    this.billMinutes = 9 * 60,
    this.reviewReminder = true,
    this.reminderSound = true,
    this.snoozeMinutes = 10,
    this.gamification = true,
    this.confirmActions = true,
    this.modules = const {},
    this.focusMinutes = 25,
    this.breakMinutes = 5,
    this.pinHash,
    this.pinSalt,
    this.pinLength = 4,
    this.biometric = false,
    this.lockAfterSeconds = 0,
  });

  final ThemeMode themeMode;

  // Notifications. [notificationsEnabled] is the master switch.
  final bool notificationsEnabled;
  final bool taskReminders;

  /// Minutes before a timed task's due time (0 = at due time).
  final int taskLeadMinutes;

  /// Morning summary of today's tasks.
  final bool dailyDigest;
  final int digestMinutes;

  /// Per-habit times live on the habit; this switches them all on/off.
  final bool habitReminders;
  final bool billReminders;
  final int billDaysBefore;
  final int billMinutes;

  /// Sunday 20:00 (weekly) and last day of the month 20:00 (monthly).
  final bool reviewReminder;

  /// Reminders ring and vibrate (off: they still pop up, silently).
  final bool reminderSound;

  /// "Để sau" button on a reminder: ask again after this many minutes.
  final int snoozeMinutes;

  /// XP, levels and badges (can be turned off).
  final bool gamification;

  /// Ask before delete / complete / pay, then show a "done" popup.
  final bool confirmActions;

  /// Enabled optional modules, see `AppModule`.
  final Set<String> modules;

  /// Pomodoro lengths in minutes.
  final int focusMinutes;
  final int breakMinutes;

  bool hasModule(String id) => modules.contains(id);

  // App lock. Locked when a PIN is set.
  final String? pinHash;
  final String? pinSalt;

  /// 4 or 6 digits.
  final int pinLength;
  final bool biometric;

  /// Lock again after the app was in the background this long (0 = at once).
  final int lockAfterSeconds;

  bool get lockEnabled => pinHash != null;

  bool checkPin(String pin) => pinHash != null && pinSalt != null && hashPin(pin, pinSalt!) == pinHash;

  static String hashPin(String pin, String salt) => sha256.convert(utf8.encode('$salt:$pin')).toString();

  AppSettings copyWith({
    ThemeMode? themeMode,
    bool? notificationsEnabled,
    bool? taskReminders,
    int? taskLeadMinutes,
    bool? dailyDigest,
    int? digestMinutes,
    bool? habitReminders,
    bool? billReminders,
    int? billDaysBefore,
    int? billMinutes,
    bool? reviewReminder,
    bool? reminderSound,
    int? snoozeMinutes,
    bool? gamification,
    bool? confirmActions,
    Set<String>? modules,
    int? focusMinutes,
    int? breakMinutes,
    bool? biometric,
    int? lockAfterSeconds,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
        taskReminders: taskReminders ?? this.taskReminders,
        taskLeadMinutes: taskLeadMinutes ?? this.taskLeadMinutes,
        dailyDigest: dailyDigest ?? this.dailyDigest,
        digestMinutes: digestMinutes ?? this.digestMinutes,
        habitReminders: habitReminders ?? this.habitReminders,
        billReminders: billReminders ?? this.billReminders,
        billDaysBefore: billDaysBefore ?? this.billDaysBefore,
        billMinutes: billMinutes ?? this.billMinutes,
        reviewReminder: reviewReminder ?? this.reviewReminder,
        reminderSound: reminderSound ?? this.reminderSound,
        snoozeMinutes: snoozeMinutes ?? this.snoozeMinutes,
        gamification: gamification ?? this.gamification,
        confirmActions: confirmActions ?? this.confirmActions,
        modules: modules ?? this.modules,
        focusMinutes: focusMinutes ?? this.focusMinutes,
        breakMinutes: breakMinutes ?? this.breakMinutes,
        pinHash: pinHash,
        pinSalt: pinSalt,
        pinLength: pinLength,
        biometric: biometric ?? this.biometric,
        lockAfterSeconds: lockAfterSeconds ?? this.lockAfterSeconds,
      );

  AppSettings withPin(String? pin) {
    final salt = pin == null ? null : _randomSalt();
    return AppSettings(
      themeMode: themeMode,
      notificationsEnabled: notificationsEnabled,
      taskReminders: taskReminders,
      taskLeadMinutes: taskLeadMinutes,
      dailyDigest: dailyDigest,
      digestMinutes: digestMinutes,
      habitReminders: habitReminders,
      billReminders: billReminders,
      billDaysBefore: billDaysBefore,
      billMinutes: billMinutes,
      reviewReminder: reviewReminder,
      reminderSound: reminderSound,
      snoozeMinutes: snoozeMinutes,
      gamification: gamification,
      confirmActions: confirmActions,
      modules: modules,
      focusMinutes: focusMinutes,
      breakMinutes: breakMinutes,
      pinHash: pin == null ? null : hashPin(pin, salt!),
      pinSalt: salt,
      pinLength: pin?.length ?? 4,
      biometric: pin == null ? false : biometric,
      lockAfterSeconds: lockAfterSeconds,
    );
  }

  static String _randomSalt() {
    final r = Random.secure();
    return base64Url.encode(List.generate(16, (_) => r.nextInt(256)));
  }

  Map<String, Object?> toJson() => {
        'themeMode': themeMode.name,
        'notificationsEnabled': notificationsEnabled,
        'taskReminders': taskReminders,
        'taskLeadMinutes': taskLeadMinutes,
        'dailyDigest': dailyDigest,
        'digestMinutes': digestMinutes,
        'habitReminders': habitReminders,
        'billReminders': billReminders,
        'billDaysBefore': billDaysBefore,
        'billMinutes': billMinutes,
        'reviewReminder': reviewReminder,
        'reminderSound': reminderSound,
        'snoozeMinutes': snoozeMinutes,
        'gamification': gamification,
        'confirmActions': confirmActions,
        'modules': modules.toList()..sort(),
        'focusMinutes': focusMinutes,
        'breakMinutes': breakMinutes,
        'pinHash': pinHash,
        'pinSalt': pinSalt,
        'pinLength': pinLength,
        'biometric': biometric,
        'lockAfterSeconds': lockAfterSeconds,
      };

  factory AppSettings.fromJson(Map<String, Object?> j) {
    const d = AppSettings();
    T v<T>(String k, T fallback) => j[k] is T ? j[k] as T : fallback;
    return AppSettings(
      themeMode: ThemeMode.values.where((m) => m.name == j['themeMode']).firstOrNull ?? d.themeMode,
      notificationsEnabled: v('notificationsEnabled', d.notificationsEnabled),
      taskReminders: v('taskReminders', d.taskReminders),
      taskLeadMinutes: v('taskLeadMinutes', d.taskLeadMinutes),
      dailyDigest: v('dailyDigest', d.dailyDigest),
      digestMinutes: v('digestMinutes', d.digestMinutes),
      habitReminders: v('habitReminders', d.habitReminders),
      billReminders: v('billReminders', d.billReminders),
      billDaysBefore: v('billDaysBefore', d.billDaysBefore),
      billMinutes: v('billMinutes', d.billMinutes),
      reviewReminder: v('reviewReminder', d.reviewReminder),
      reminderSound: v('reminderSound', d.reminderSound),
      snoozeMinutes: v('snoozeMinutes', d.snoozeMinutes),
      gamification: v('gamification', d.gamification),
      confirmActions: v('confirmActions', d.confirmActions),
      modules: j['modules'] is List ? (j['modules'] as List).whereType<String>().toSet() : d.modules,
      focusMinutes: v('focusMinutes', d.focusMinutes),
      breakMinutes: v('breakMinutes', d.breakMinutes),
      pinHash: j['pinHash'] as String?,
      pinSalt: j['pinSalt'] as String?,
      pinLength: v('pinLength', d.pinLength),
      biometric: v('biometric', d.biometric),
      lockAfterSeconds: v('lockAfterSeconds', d.lockAfterSeconds),
    );
  }
}

class SettingsNotifier extends Notifier<AppSettings> {
  static const _key = 'settings.v1';

  /// Reads the stored settings (also used by the notification-action
  /// background isolate, which has no Riverpod scope).
  static AppSettings load(SharedPreferences prefs) {
    final raw = prefs.getString(_key);
    if (raw == null) return const AppSettings();
    try {
      return AppSettings.fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
    } catch (_) {
      return const AppSettings();
    }
  }

  @override
  AppSettings build() => load(ref.watch(sharedPreferencesProvider));

  Future<void> update(AppSettings Function(AppSettings s) change) async {
    state = change(state);
    await ref.read(sharedPreferencesProvider).setString(_key, jsonEncode(state.toJson()));
  }

  Future<void> setPin(String? pin) => update((s) => s.withPin(pin));
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

/// "08:00" from minutes after midnight.
String formatMinutes(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

/// Optional modules (turned on in Settings, listed in "Tất cả").
enum AppModule {
  health('health', 'Sức khoẻ', 'Cân nặng, giấc ngủ', '/m/health'),
  gym('gym', 'Gym', 'Set / rep / kg, kỷ lục, hẹn giờ nghỉ', '/m/gym'),
  flashcards('flashcards', 'Flashcard', 'Ôn tập theo lịch lặp lại ngắt quãng', '/m/flashcards'),
  books('books', 'Đọc sách', 'Muốn đọc, đang đọc, đã đọc', '/m/books'),
  shopping('shopping', 'Mua sắm', 'Danh sách đi chợ, ghi chi tiêu khi xong', '/m/shopping'),
  vehicle('vehicle', 'Xe', 'Xăng, bảo dưỡng → tự ghi chi tiêu', '/m/vehicle'),
  split('split', 'Chia tiền', 'Chia hoá đơn nhóm, ai nợ ai', '/m/split'),
  jira('jira', 'Jira', 'Board, sprint, thẻ việc · dữ liệu mẫu', '/jira');

  const AppModule(this.id, this.label, this.description, this.route);
  final String id;
  final String label;
  final String description;
  final String route;
}
