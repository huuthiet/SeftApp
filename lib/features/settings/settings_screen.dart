import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../data/backup.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/settings.dart';
import '../lock/app_lock.dart';
import '../reminders/reminder_service.dart';

final backupServiceProvider = Provider((ref) => BackupService(ref.watch(databaseProvider)));

/// Settings: appearance, reminders, app lock, backup & export.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final habitsWithTime =
        (ref.watch(habitsProvider).value ?? const <Habit>[]).where((h) => h.active && h.reminderMinutes != null).length;
    final remindersOn = s.notificationsEnabled && ReminderService.supported;

    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          // ---------------------------------------------------- appearance
          const _GroupTitle('Giao diện'),
          _Group(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: ThemeMode.system, label: Text('Theo máy')),
                  ButtonSegment(value: ThemeMode.light, label: Text('Sáng')),
                  ButtonSegment(value: ThemeMode.dark, label: Text('Tối')),
                ],
                selected: {s.themeMode},
                onSelectionChanged: (v) => notifier.update((x) => x.copyWith(themeMode: v.first)),
              ),
            ),
          ]),

          // ---------------------------------------------------- reminders
          const _GroupTitle('Nhắc nhở'),
          _Group(children: [
            SwitchListTile(
              title: const Text('Bật thông báo'),
              subtitle: Text(ReminderService.supported
                  ? 'Thông báo được hẹn sẵn trên máy, không cần mạng'
                  : 'Chỉ có trên app Android / iOS (trình duyệt không hẹn giờ được)'),
              value: remindersOn,
              onChanged: ReminderService.supported ? (v) => _toggleNotifications(context, ref, v) : null,
            ),
            if (remindersOn) ...[
              const _Divider(),
              SwitchListTile(
                title: const Text('Việc có giờ'),
                value: s.taskReminders,
                onChanged: (v) => notifier.update((x) => x.copyWith(taskReminders: v)),
              ),
              if (s.taskReminders)
                _ChoiceTile<int>(
                  title: 'Nhắc trước',
                  value: s.taskLeadMinutes,
                  options: const [(0, 'Đúng giờ'), (5, '5 phút'), (15, '15 phút'), (30, '30 phút'), (60, '1 giờ')],
                  onChanged: (v) => notifier.update((x) => x.copyWith(taskLeadMinutes: v)),
                ),
              const _Divider(),
              SwitchListTile(
                title: const Text('Tóm tắt việc buổi sáng'),
                subtitle: const Text('Số việc trong ngày, gửi khi có việc'),
                value: s.dailyDigest,
                onChanged: (v) => notifier.update((x) => x.copyWith(dailyDigest: v)),
              ),
              if (s.dailyDigest)
                _TimeTile(
                  title: 'Gửi lúc',
                  minutes: s.digestMinutes,
                  onChanged: (m) => notifier.update((x) => x.copyWith(digestMinutes: m)),
                ),
              const _Divider(),
              SwitchListTile(
                title: const Text('Thói quen'),
                subtitle: Text(habitsWithTime == 0
                    ? 'Đặt giờ nhắc trong từng thói quen (Sửa thói quen → Nhắc nhở)'
                    : '$habitsWithTime thói quen có giờ nhắc · im nếu đã xong'),
                value: s.habitReminders,
                onChanged: (v) => notifier.update((x) => x.copyWith(habitReminders: v)),
              ),
              const _Divider(),
              SwitchListTile(
                title: const Text('Hoá đơn sắp đến hạn'),
                value: s.billReminders,
                onChanged: (v) => notifier.update((x) => x.copyWith(billReminders: v)),
              ),
              if (s.billReminders) ...[
                _ChoiceTile<int>(
                  title: 'Báo trước',
                  value: s.billDaysBefore,
                  options: const [(0, 'Ngày đến hạn'), (1, '1 ngày'), (2, '2 ngày'), (3, '3 ngày'), (7, '1 tuần')],
                  onChanged: (v) => notifier.update((x) => x.copyWith(billDaysBefore: v)),
                ),
                _TimeTile(
                  title: 'Lúc',
                  minutes: s.billMinutes,
                  onChanged: (m) => notifier.update((x) => x.copyWith(billMinutes: m)),
                ),
              ],
              const _Divider(),
              SwitchListTile(
                title: const Text('Nhắc review'),
                subtitle: const Text('Tối Chủ nhật 20:00 và tối cuối tháng'),
                value: s.reviewReminder,
                onChanged: (v) => notifier.update((x) => x.copyWith(reviewReminder: v)),
              ),
            ],
          ]),

          // ---------------------------------------------------- security
          const _GroupTitle('Bảo mật'),
          _Group(children: [
            SwitchListTile(
              title: const Text('Khoá bằng mã PIN'),
              subtitle: const Text('Hỏi mã khi mở app'),
              value: s.lockEnabled,
              onChanged: (v) => _openPin(context, v ? PinFlow.create : PinFlow.disable),
            ),
            if (s.lockEnabled) ...[
              const _Divider(),
              ListTile(
                title: const Text('Đổi mã PIN'),
                trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
                onTap: () => _openPin(context, PinFlow.change),
              ),
              if (Biometrics.platformSupported)
                FutureBuilder<bool>(
                  future: ref.read(biometricsProvider).available(),
                  builder: (context, snap) => snap.data != true
                      ? const SizedBox.shrink()
                      : SwitchListTile(
                          title: const Text('Mở bằng vân tay / khuôn mặt'),
                          value: s.biometric,
                          onChanged: (v) async {
                            if (v && !await ref.read(biometricsProvider).authenticate('Xác nhận để bật mở khoá sinh trắc học')) {
                              return;
                            }
                            await notifier.update((x) => x.copyWith(biometric: v));
                          },
                        ),
                ),
              _ChoiceTile<int>(
                title: 'Khoá lại khi rời app',
                value: s.lockAfterSeconds,
                options: const [(0, 'Ngay lập tức'), (60, 'Sau 1 phút'), (300, 'Sau 5 phút'), (900, 'Sau 15 phút')],
                onChanged: (v) => notifier.update((x) => x.copyWith(lockAfterSeconds: v)),
              ),
            ],
          ]),

          // ---------------------------------------------------- data
          const _GroupTitle('Dữ liệu'),
          _Group(children: [
            ListTile(
              leading: Icon(Icons.save_alt_rounded, color: c.primary),
              title: const Text('Sao lưu (JSON)'),
              subtitle: const Text('Toàn bộ việc, thói quen, tài chính, ghi chú'),
              onTap: () => _backup(context, ref),
            ),
            const _Divider(),
            ListTile(
              leading: Icon(Icons.restore_rounded, color: c.primary),
              title: const Text('Khôi phục từ bản sao lưu'),
              subtitle: const Text('Thay thế dữ liệu hiện tại'),
              onTap: () => _restore(context, ref),
            ),
            const _Divider(),
            ListTile(
              leading: Icon(Icons.table_chart_outlined, color: c.primary),
              title: const Text('Xuất giao dịch (CSV)'),
              subtitle: const Text('Mở được bằng Excel / Google Sheets'),
              onTap: () => _exportCsv(context, ref),
            ),
          ]),
          const SizedBox(height: 16),
          Text(
            'Dữ liệu chỉ lưu trên máy này. Hãy sao lưu định kỳ và giữ tệp ở nơi an toàn — tệp sao lưu không được mã hoá.',
            style: AppText.caption.copyWith(color: c.textMuted),
          ),
        ],
      ),
    );
  }

  static Future<void> _toggleNotifications(BuildContext context, WidgetRef ref, bool on) async {
    final notifier = ref.read(settingsProvider.notifier);
    if (!on) return notifier.update((x) => x.copyWith(notificationsEnabled: false));
    final messenger = ScaffoldMessenger.of(context);
    final granted = await AppLock.runExternal(() => ref.read(reminderServiceProvider).requestPermission());
    if (!granted) {
      messenger.showSnackBar(const SnackBar(content: Text('Chưa được cấp quyền thông báo — hãy bật trong cài đặt của máy')));
      return;
    }
    await notifier.update((x) => x.copyWith(notificationsEnabled: true));
  }

  static Future<void> _openPin(BuildContext context, PinFlow flow) async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => PinSetupScreen(flow: flow)));
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(switch (flow) {
          PinFlow.create => 'Đã bật khoá ứng dụng',
          PinFlow.change => 'Đã đổi mã PIN',
          PinFlow.disable => 'Đã tắt khoá ứng dụng',
        }),
      ));
    }
  }

  static String _stamp(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Future<void> _save(BuildContext context, String name, String content, String mime, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final uri = await AppLock.runExternal(
        () => FilePicker.saveFile(fileName: name, bytes: utf8.encode(content), mimeType: mime),
      );
      if (uri != null) messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Không lưu được tệp: $e')));
    }
  }

  static Future<void> _backup(BuildContext context, WidgetRef ref) async {
    final json = await ref.read(backupServiceProvider).exportJson();
    if (!context.mounted) return;
    await _save(context, 'seftapp-backup-${_stamp(DateTime.now())}.json', json, 'application/json', 'Đã lưu bản sao lưu');
  }

  static Future<void> _exportCsv(BuildContext context, WidgetRef ref) async {
    final csv = await ref.read(backupServiceProvider).exportTransactionsCsv();
    if (!context.mounted) return;
    await _save(context, 'seftapp-giao-dich-${_stamp(DateTime.now())}.csv', csv, 'text/csv', 'Đã xuất giao dịch');
  }

  static Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final service = ref.read(backupServiceProvider);
    try {
      final files = await AppLock.runExternal(
        () => FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['json']),
      );
      if (files.isEmpty) return;
      final text = utf8.decode(await files.first.xFile.readAsBytes()).replaceFirst('﻿', '');
      final summary = service.inspect(text);
      if (!context.mounted) return;
      final when = summary.exportedAt == null ? '' : ' ngày ${_stamp(summary.exportedAt!)}';
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Khôi phục dữ liệu?'),
          content: Text(
            'Bản sao lưu$when gồm ${summary.count('tasks')} việc, ${summary.count('habits')} thói quen, '
            '${summary.count('transactions')} giao dịch, ${summary.count('notes')} ghi chú.\n\n'
            'Toàn bộ dữ liệu hiện tại sẽ bị thay thế và không hoàn tác được.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Huỷ')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Khôi phục')),
          ],
        ),
      );
      if (ok != true) return;
      await service.restoreJson(text);
      messenger.showSnackBar(const SnackBar(content: Text('Đã khôi phục dữ liệu')));
    } on BackupException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Không đọc được tệp: $e')));
    }
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Text(text.toUpperCase(), style: AppText.label.copyWith(color: context.colors.textMuted)),
      );
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      );
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Divider(height: 1, indent: 16, color: context.colors.border);
}

class _TimeTile extends StatelessWidget {
  const _TimeTile({required this.title, required this.minutes, required this.onChanged});
  final String title;
  final int minutes;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(title),
        trailing: Text(formatMinutes(minutes), style: AppText.bodyMedium.copyWith(color: context.colors.primary)),
        onTap: () async {
          final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60));
          if (t != null) onChanged(t.hour * 60 + t.minute);
        },
      );
}

class _ChoiceTile<T> extends StatelessWidget {
  const _ChoiceTile({required this.title, required this.value, required this.options, required this.onChanged});
  final String title;
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final label = options.where((o) => o.$1 == value).firstOrNull?.$2 ?? '';
    return ListTile(
      title: Text(title),
      trailing: Text(label, style: AppText.bodyMedium.copyWith(color: c.primary)),
      onTap: () async {
        final picked = await showModalBottomSheet<T>(
          context: context,
          useSafeArea: true,
          builder: (context) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Align(alignment: Alignment.centerLeft, child: Text(title, style: AppText.title.copyWith(color: c.text))),
              ),
              RadioGroup<T>(
                groupValue: value,
                onChanged: (v) => Navigator.pop(context, v),
                child: Column(children: [
                  for (final (v, l) in options) RadioListTile<T>(value: v, title: Text(l)),
                ]),
              ),
            ]),
          ),
        );
        if (picked != null) onChanged(picked);
      },
    );
  }
}
