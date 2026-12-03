import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../data/icon_registry.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// Create (`id == null`) or edit a habit.
class HabitEditScreen extends ConsumerStatefulWidget {
  const HabitEditScreen({super.key, this.id});
  final int? id;

  @override
  ConsumerState<HabitEditScreen> createState() => _HabitEditScreenState();
}

class _HabitEditScreenState extends ConsumerState<HabitEditScreen> {
  final _name = TextEditingController();
  final _target = TextEditingController(text: '8');
  final _unit = TextEditingController(text: 'ly');
  String _icon = 'check';
  HabitKind _kind = HabitKind.check;
  HabitScheduleKind _scheduleKind = HabitScheduleKind.daily;
  Set<int> _days = {1, 2, 3, 4, 5};
  int _times = 3;
  int? _reminder;
  bool _loaded = false;

  bool get _isNew => widget.id == null;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _unit.dispose();
    super.dispose();
  }

  void _load(Habit h) {
    _loaded = true;
    _name.text = h.name;
    _icon = h.iconKey;
    _kind = h.kind;
    if (h.kind != HabitKind.check) _target.text = '${h.target}';
    if (h.kind == HabitKind.count) _unit.text = h.unit;
    _scheduleKind = h.schedule.kind;
    if (h.schedule.kind == HabitScheduleKind.weekdays) _days = {...h.schedule.days};
    if (h.schedule.isWeekly) _times = h.schedule.times;
    _reminder = h.reminderMinutes;
  }

  Future<void> _pickReminder() async {
    final r = _reminder ?? 20 * 60;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: r ~/ 60, minute: r % 60),
      helpText: 'Giờ nhắc',
    );
    if (t != null) setState(() => _reminder = t.hour * 60 + t.minute);
  }

  HabitSchedule get _schedule => switch (_scheduleKind) {
        HabitScheduleKind.daily => const HabitSchedule.daily(),
        HabitScheduleKind.weekdays => HabitSchedule.weekdays({..._days}),
        HabitScheduleKind.timesPerWeek => HabitSchedule.timesPerWeek(_times),
      };

  String? get _error {
    if (_name.text.trim().isEmpty) return 'Nhập tên thói quen';
    if (_kind != HabitKind.check && (int.tryParse(_target.text) ?? 0) < 1) return 'Mục tiêu phải lớn hơn 0';
    if (_kind == HabitKind.count && _unit.text.trim().isEmpty) return 'Nhập đơn vị (vd: ly, trang)';
    if (_scheduleKind == HabitScheduleKind.weekdays && _days.isEmpty) return 'Chọn ít nhất một ngày';
    return null;
  }

  Future<void> _save() async {
    if (_error != null) return;
    final repo = ref.read(habitRepositoryProvider);
    final router = GoRouter.of(context);
    final target = _kind == HabitKind.check ? 1 : int.parse(_target.text);
    final unit = switch (_kind) {
      HabitKind.check => '',
      HabitKind.duration => habitDurationUnit,
      HabitKind.count => _unit.text.trim(),
    };
    if (_isNew) {
      await repo.add(name: _name.text.trim(), iconKey: _icon, target: target, unit: unit, schedule: _schedule, reminderMinutes: _reminder);
    } else {
      await repo.update(widget.id!, name: _name.text.trim(), iconKey: _icon, target: target, unit: unit, schedule: _schedule, reminderMinutes: _reminder);
    }
    if (router.canPop()) router.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (!_isNew && !_loaded) {
      final h = (ref.watch(habitsProvider).value ?? const <Habit>[]).where((x) => x.id == widget.id).firstOrNull;
      if (h == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
      _load(h);
    }

    return Scaffold(
      appBar: AppBar(title: Text(_isNew ? 'Thói quen mới' : 'Sửa thói quen')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          TextField(
            controller: _name,
            autofocus: _isNew,
            onChanged: (_) => setState(() {}),
            style: AppText.bodyMedium.copyWith(color: c.text),
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(fillColor: c.surface, hintText: 'Tên thói quen (vd: Đọc sách)'),
          ),
          const SizedBox(height: 20),

          const SectionHeader(title: 'Biểu tượng'),
          AppCard(
            padding: const EdgeInsets.all(12),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final key in IconRegistry.habitKeys)
                GestureDetector(
                  onTap: () => setState(() => _icon = key),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: key == _icon ? c.primary : c.surface2,
                    ),
                    child: Icon(IconRegistry.of(key), size: 22, color: key == _icon ? c.onPrimary : c.text),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 20),

          const SectionHeader(title: 'Cách đo'),
          _Segmented<HabitKind>(
            value: _kind,
            options: const [(HabitKind.check, 'Có / không'), (HabitKind.count, 'Số lượng'), (HabitKind.duration, 'Thời gian')],
            onChanged: (k) => setState(() {
              _kind = k;
              if (k == HabitKind.duration && (int.tryParse(_target.text) ?? 0) < 5) _target.text = '30';
            }),
          ),
          if (_kind != HabitKind.check) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _target,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(fillColor: c.surface, labelText: 'Mục tiêu mỗi ngày'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _kind == HabitKind.duration
                    ? InputDecorator(
                        decoration: InputDecoration(fillColor: c.surface2, labelText: 'Đơn vị'),
                        child: Text(habitDurationUnit, style: AppText.body.copyWith(color: c.textMuted)),
                      )
                    : TextField(
                        controller: _unit,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(fillColor: c.surface, labelText: 'Đơn vị (ly, trang…)'),
                      ),
              ),
            ]),
          ],
          const SizedBox(height: 20),

          const SectionHeader(title: 'Tần suất'),
          _Segmented<HabitScheduleKind>(
            value: _scheduleKind,
            options: const [
              (HabitScheduleKind.daily, 'Hằng ngày'),
              (HabitScheduleKind.weekdays, 'Chọn thứ'),
              (HabitScheduleKind.timesPerWeek, 'Số lần/tuần'),
            ],
            onChanged: (k) => setState(() => _scheduleKind = k),
          ),
          const SizedBox(height: 12),
          if (_scheduleKind == HabitScheduleKind.weekdays)
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (var d = 1; d <= 7; d++)
                GestureDetector(
                  onTap: () => setState(() => _days.contains(d) ? _days.remove(d) : _days.add(d)),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: _days.contains(d) ? c.primary : c.surface2),
                    child: Text(weekdayShort[d - 1], style: AppText.label.copyWith(color: _days.contains(d) ? c.onPrimary : c.text)),
                  ),
                ),
            ]),
          if (_scheduleKind == HabitScheduleKind.timesPerWeek)
            AppCard(
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
              child: Row(children: [
                Expanded(child: Text('$_times lần mỗi tuần', style: AppText.bodyMedium.copyWith(color: c.text))),
                IconButton(
                  onPressed: _times > 1 ? () => setState(() => _times--) : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                IconButton(
                  onPressed: _times < 6 ? () => setState(() => _times++) : null,
                  icon: const Icon(Icons.add_rounded),
                ),
              ]),
            ),
          if (_scheduleKind != HabitScheduleKind.daily) ...[
            const SizedBox(height: 8),
            Text(
              _scheduleKind == HabitScheduleKind.weekdays
                  ? 'Ngày không chọn sẽ không bị tính là lỡ.'
                  : 'Làm ngày nào cũng được; chuỗi tính theo tuần đạt đủ số lần.',
              style: AppText.caption.copyWith(color: c.textMuted),
            ),
          ],
          const SizedBox(height: 20),
          const SectionHeader(title: 'Nhắc nhở'),
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
            onTap: _pickReminder,
            child: Row(children: [
              Icon(Icons.notifications_none_rounded, color: c.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _reminder == null
                      ? 'Không nhắc'
                      : 'Nhắc lúc ${(_reminder! ~/ 60).toString().padLeft(2, '0')}:${(_reminder! % 60).toString().padLeft(2, '0')}',
                  style: AppText.bodyMedium.copyWith(color: c.text),
                ),
              ),
              if (_reminder != null)
                IconButton(
                  tooltip: 'Tắt nhắc',
                  onPressed: () => setState(() => _reminder = null),
                  icon: Icon(Icons.close_rounded, color: c.textMuted),
                )
              else
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text('Đặt giờ', style: AppText.label.copyWith(color: c.primary)),
                ),
            ]),
          ),
          const SizedBox(height: 8),
          Text('Không nhắc nếu đã xong hoặc bỏ qua trong ngày.', style: AppText.caption.copyWith(color: c.textMuted)),
          const SizedBox(height: 28),
          if (_error != null && _name.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error!, textAlign: TextAlign.center, style: AppText.label.copyWith(color: c.danger)),
            ),
          FilledButton(
            onPressed: _error == null ? _save : null,
            child: Text(_isNew ? 'Tạo thói quen' : 'Lưu thay đổi'),
          ),
        ],
      ),
    );
  }
}

class _Segmented<T> extends StatelessWidget {
  const _Segmented({required this.value, required this.options, required this.onChanged});
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(children: [
        for (final (v, label) in options)
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(v),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 9),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: v == value ? c.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label.copyWith(color: v == value ? c.text : c.textMuted),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
