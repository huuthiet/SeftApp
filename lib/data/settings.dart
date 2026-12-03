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

  @override
  AppSettings build() {
    final raw = ref.watch(sharedPreferencesProvider).getString(_key);
    if (raw == null) return const AppSettings();
    try {
      return AppSettings.fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> update(AppSettings Function(AppSettings s) change) async {
    state = change(state);
    await ref.read(sharedPreferencesProvider).setString(_key, jsonEncode(state.toJson()));
  }

  Future<void> setPin(String? pin) => update((s) => s.withPin(pin));
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

/// "08:00" from minutes after midnight.
String formatMinutes(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
