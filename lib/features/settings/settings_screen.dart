import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../data/backup.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/settings.dart';
import '../calendar/google_calendar_sync.dart';
import '../lock/app_lock.dart';
import '../more/more_screen.dart';
import '../reminders/reminder_prompt.dart';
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
            const _Divider(),
            SwitchListTile(
              title: const Text('Hỏi xác nhận & báo đã xong'),
              subtitle: const Text('Hỏi trước khi hoàn thành, trả, lưu trữ… và hiện thông báo giữa màn hình khi xong. '
                  'Khi tắt, thao tác xoá vẫn luôn được hỏi lại.'),
              value: s.confirmActions,
              onChanged: (v) => notifier.update((x) => x.copyWith(confirmActions: v)),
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
              const _ExactAlarmTile(),
              SwitchListTile(
                title: const Text('Âm báo & rung'),
                subtitle: Text(s.reminderSound ? 'Đổ chuông và rung khi đến giờ' : 'Hiện thông báo im lặng'),
                value: s.reminderSound,
                onChanged: (v) => notifier.update((x) => x.copyWith(reminderSound: v)),
              ),
              _ChoiceTile<int>(
                title: 'Nút "Để sau" nhắc lại sau',
                value: s.snoozeMinutes,
                options: const [(5, '5 phút'), (10, '10 phút'), (15, '15 phút'), (30, '30 phút'), (60, '1 giờ')],
                onChanged: (v) => notifier.update((x) => x.copyWith(snoozeMinutes: v)),
              ),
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

          // ---------------------------------------------------- Google Calendar
          const _GroupTitle('Google Calendar'),
          const _GoogleCalendarGroup(),

          // ---------------------------------------------------- focus & extras
          const _GroupTitle('Tập trung & thành tích'),
          _Group(children: [
            _ChoiceTile<int>(
              title: 'Phiên tập trung',
              value: s.focusMinutes,
              options: const [(15, '15 phút'), (20, '20 phút'), (25, '25 phút'), (30, '30 phút'), (45, '45 phút'), (50, '50 phút')],
              onChanged: (v) => notifier.update((x) => x.copyWith(focusMinutes: v)),
            ),
            _ChoiceTile<int>(
              title: 'Nghỉ',
              value: s.breakMinutes,
              options: const [(3, '3 phút'), (5, '5 phút'), (10, '10 phút'), (15, '15 phút')],
              onChanged: (v) => notifier.update((x) => x.copyWith(breakMinutes: v)),
            ),
            const _Divider(),
            SwitchListTile(
              title: const Text('Thành tích (XP, cấp, huy hiệu)'),
              subtitle: const Text('Tắt nếu không muốn yếu tố trò chơi'),
              value: s.gamification,
              onChanged: (v) => notifier.update((x) => x.copyWith(gamification: v)),
            ),
          ]),

          // ---------------------------------------------------- modules
          const _GroupTitle('Module'),
          _Group(children: [
            for (final m in AppModule.values)
              SwitchListTile(
                secondary: Icon(moduleIcon(m), color: c.primary),
                title: Text(m.label),
                subtitle: Text(m.description),
                value: s.hasModule(m.id),
                onChanged: (v) => notifier.update((x) => x.copyWith(modules: v ? {...x.modules, m.id} : ({...x.modules}..remove(m.id)))),
              ),
          ]),
          const SizedBox(height: 6),
          Text('Module bật sẽ hiện trong "Tất cả". Tắt module không xoá dữ liệu.', style: AppText.caption.copyWith(color: c.textMuted)),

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
    if (!on) return ref.read(settingsProvider.notifier).update((x) => x.copyWith(notificationsEnabled: false));
    await ReminderPrompt.enable(ref, ScaffoldMessenger.of(context));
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

/// Connect / sync / disconnect Google Calendar.
class _GoogleCalendarGroup extends ConsumerWidget {
  const _GoogleCalendarGroup();

  Future<void> _editClientId(BuildContext context, WidgetRef ref, String current) async {
    final ctl = TextEditingController(text: current);
    final v = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Web Client ID'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: ctl, autofocus: true, decoration: const InputDecoration(hintText: '…apps.googleusercontent.com')),
          const SizedBox(height: 8),
          Text(
            'Tạo trong Google Cloud Console → Credentials: một OAuth client loại "Web application" (dán vào đây) và một loại '
            '"Android" với package com.seftapp.seft_app + SHA-1 của bản build. Bật Google Calendar API. Xem docs/google-calendar-setup.md.',
            style: AppText.caption.copyWith(color: context.colors.textMuted),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(context, ctl.text), child: const Text('Lưu')),
        ],
      ),
    );
    if (v != null) await ref.read(googleCalendarProvider.notifier).setClientId(v);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final g = ref.watch(googleCalendarProvider);
    final ctl = ref.read(googleCalendarProvider.notifier);
    if (!GoogleCalendarController.supported) {
      return _Group(children: [
        ListTile(
          leading: Icon(Icons.sync_disabled_rounded, color: c.textMuted),
          title: const Text('Chỉ có trên app Android / iOS'),
        ),
      ]);
    }
    return _Group(children: [
      ListTile(
        leading: Icon(g.connected ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, color: g.connected ? c.success : c.textMuted),
        title: Text(g.connected ? g.email! : 'Chưa kết nối'),
        subtitle: Text(
          g.syncing
              ? 'Đang đồng bộ…'
              : g.error ??
                  (g.lastSync == null
                      ? 'Đồng bộ 2 chiều với lịch chính (30 ngày trước → 6 tháng tới)'
                      : 'Lần cuối ${formatDayInSentence(g.lastSync!)} ${formatTime(g.lastSync!)}${g.summary == null ? '' : ' · ${g.summary}'}'),
          style: AppText.caption.copyWith(color: g.error != null ? c.warning : c.textMuted),
        ),
      ),
      const _Divider(),
      ListTile(
        title: const Text('Web Client ID'),
        subtitle: Text(
          g.effectiveClientId.isEmpty ? 'Chưa đặt — cần để đăng nhập trên Android' : g.effectiveClientId,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.caption.copyWith(color: c.textMuted),
        ),
        trailing: Icon(Icons.edit_outlined, color: c.textMuted),
        onTap: () => _editClientId(context, ref, g.clientId),
      ),
      const _Divider(),
      if (!g.connected)
        ListTile(
          leading: Icon(Icons.login_rounded, color: c.primary),
          title: const Text('Kết nối Google Calendar'),
          enabled: !g.syncing,
          onTap: ctl.connect,
        )
      else ...[
        ListTile(
          leading: Icon(Icons.sync_rounded, color: c.primary),
          title: const Text('Đồng bộ ngay'),
          enabled: !g.syncing,
          onTap: () => ctl.sync(interactive: true),
        ),
        ListTile(
          leading: Icon(Icons.link_off_rounded, color: c.danger),
          title: const Text('Ngắt kết nối'),
          subtitle: const Text('Sự kiện vẫn ở trên máy, chỉ thôi đồng bộ'),
          onTap: ctl.disconnect,
        ),
      ],
    ]);
  }
}

/// Shown only when Android won't fire reminders at the exact minute.
class _ExactAlarmTile extends ConsumerStatefulWidget {
  const _ExactAlarmTile();

  @override
  ConsumerState<_ExactAlarmTile> createState() => _ExactAlarmTileState();
}

class _ExactAlarmTileState extends ConsumerState<_ExactAlarmTile> with WidgetsBindingObserver {
  bool _exact = true;

  /// The phone's own notification permission (can be turned off there).
  bool _permitted = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from the system settings screen.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    try {
      final p = await ref.read(reminderServiceProvider).permitted();
      if (mounted && p != _permitted) setState(() => _permitted = p);
    } catch (_) {}
    try {
      final v = await ref.read(reminderServiceProvider).canScheduleExact();
      if (mounted && v != _exact) {
        setState(() => _exact = v);
        // Re-plan so existing reminders switch to exact timing.
        if (v) await ref.read(settingsProvider.notifier).update((x) => x.copyWith());
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (!_permitted) {
      return ListTile(
        leading: Icon(Icons.notifications_off_outlined, color: c.danger),
        title: const Text('Thông báo đang bị chặn'),
        subtitle: const Text('Máy đang tắt thông báo của SeftApp nên sẽ không có nhắc nhở. Chạm để cấp quyền lại.'),
        onTap: () async {
          final ok = await ReminderPrompt.enable(ref, ScaffoldMessenger.maybeOf(context));
          if (ok) _check();
        },
      );
    }
    if (_exact) return const SizedBox.shrink();
    return ListTile(
      leading: Icon(Icons.alarm_on_rounded, color: c.warning),
      title: const Text('Cho phép báo đúng giờ'),
      subtitle: const Text('Hiện Android có thể báo trễ tới 1 giờ. Bật "Báo thức và lời nhắc" cho SeftApp.'),
      onTap: () => AppLock.runExternal(() => ref.read(reminderServiceProvider).requestExact()),
    );
  }
}
