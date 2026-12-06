import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/action_feedback.dart';
import '../../data/settings.dart';
import '../lock/app_lock.dart';
import 'reminder_service.dart';

/// Asks for notification permission at the moment it matters: when the user
/// sets a reminder time while notifications are still off. Asked once; after
/// that the switch lives in Settings → Nhắc nhở.
abstract final class ReminderPrompt {
  static const askedKey = 'reminders.asked.v1';

  /// [what]: the habit / task being reminded about.
  static Future<void> offer(BuildContext context, WidgetRef ref, {required String what}) async {
    if (!ReminderService.supported) return;
    if (ref.read(settingsProvider).notificationsEnabled) return;
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getBool(askedKey) ?? false) return;
    await prefs.setBool(askedKey, true);
    if (!context.mounted) return;
    final fb = ActionFeedback.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final ok = await fb.confirm(
      title: 'Bật nhắc nhở?',
      message: 'SeftApp sẽ gửi thông báo có chuông khi đến giờ "$what". Bấm "✓ Đã xong" hoặc "Để sau" ngay trên thông báo, không cần mở app.',
      confirmLabel: 'Bật thông báo',
      cancelLabel: 'Để sau',
      icon: Icons.notifications_active_outlined,
    );
    if (!ok) return;
    await enable(ref, messenger);
  }

  /// Requests the OS permission and turns the master switch on.
  static Future<bool> enable(WidgetRef ref, ScaffoldMessengerState? messenger) async {
    final granted = await AppLock.runExternal(() => ref.read(reminderServiceProvider).requestPermission());
    if (!granted) {
      messenger?.showSnackBar(const SnackBar(content: Text('Chưa được cấp quyền thông báo — hãy bật trong cài đặt của máy')));
      return false;
    }
    await ref.read(settingsProvider.notifier).update((x) => x.copyWith(notificationsEnabled: true));
    return true;
  }
}
