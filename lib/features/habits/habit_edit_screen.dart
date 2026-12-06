import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/utils/navigation.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import '../../data/icon_registry.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../reminders/reminder_prompt.dart';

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
  // Custom "every N days / weeks / months".
  int _every = 2;
  IntervalUnit _unitEvery = IntervalUnit.day;
  DateTime _start = today();
  // Times within the day.
  DaySlotsKind _slotsKind = DaySlotsKind.once;
  int _interval = 120;
  int _from = 8 * 60;
  int _to = 22 * 60;
  List<int> _at = [7 * 60, 12 * 60, 21 * 60];
  bool _slotRemind = true;
  int? _reminder;
  bool _loaded = false;

  /// Interval presets stepped through with −/+ (minutes).
  static const _intervalSteps = [15, 20, 30, 45, 60, 90, 120, 180, 240, 300, 360, 480, 720];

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
    if (h.schedule.isInterval) {
      _every = h.schedule.every;
      _unitEvery = h.schedule.unit;
      _start = h.schedule.start!;
    }
    final slots = h.slots;
    _slotsKind = slots.kind;
    _slotRemind = slots.remind;
    if (slots.kind == DaySlotsKind.every) {
      _interval = slots.intervalMinutes;
      _from = slots.from;
      _to = slots.to;
    }
    if (slots.kind == DaySlotsKind.at) _at = [...slots.minutes];
    // A yes/no habit done several times a day is stored as "N lần".
    if (!slots.isOnce && h.unit == _timesUnit && h.target == slots.count) {
      _kind = HabitKind.check;
      _target.text = '8';
      _unit.text = 'ly';
    }
    _reminder = h.reminderMinutes;
  }

  static const _timesUnit = 'lần';

  DaySlots get _slots => switch (_slotsKind) {
    DaySlotsKind.once => const DaySlots.once(),
    DaySlotsKind.every => DaySlots.every(_interval, _from, _to, remind: _slotRemind),
    DaySlotsKind.at => DaySlots.at(_at, remind: _slotRemind),
  };

  Future<int?> _pickTime(int initial, String help) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
      helpText: help,
    );
    return t == null ? null : t.hour * 60 + t.minute;
  }

  Future<void> _pickStart() async {
    final d = await showDatePicker(context: context, initialDate: _start, firstDate: DateTime(2020), lastDate: DateTime(2100), helpText: 'Bắt đầu từ');
    if (d != null) setState(() => _start = dayOf(d));
  }

  void _stepInterval(int dir) {
    final i = _intervalSteps.indexWhere((m) => m >= _interval);
    final cur = i < 0 ? _intervalSteps.length - 1 : i;
    final exact = i >= 0 && _intervalSteps[i] == _interval;
    final next = dir > 0 ? (exact ? cur + 1 : cur) : cur - 1;
    if (next < 0 || next >= _intervalSteps.length) return;
    setState(() => _interval = _intervalSteps[next]);
  }

  /// Custom interval: hours + minutes.
  Future<void> _customInterval() async {
    final h = TextEditingController(text: '${_interval ~/ 60}');
    final m = TextEditingController(text: '${_interval % 60}');
    final v = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Lặp lại mỗi'),
        content: Row(
          children: [
            Expanded(
              child: TextField(
                controller: h,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Giờ'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: m,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Phút'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(context, (int.tryParse(h.text) ?? 0) * 60 + (int.tryParse(m.text) ?? 0)), child: const Text('Xong')),
        ],
      ),
    );
    if (v == null) return;
    setState(() => _interval = v.clamp(DaySlots.minInterval, 23 * 60 + 45));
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
    HabitScheduleKind.interval => HabitSchedule.interval(_every, _unitEvery, _start),
  };

  String? get _error {
    if (_name.text.trim().isEmpty) return 'Nhập tên thói quen';
    if (_kind != HabitKind.check && (int.tryParse(_target.text) ?? 0) < 1) return 'Mục tiêu phải lớn hơn 0';
    if (_kind == HabitKind.count && _unit.text.trim().isEmpty) return 'Nhập đơn vị (vd: ly, trang)';
    if (_scheduleKind == HabitScheduleKind.weekdays && _days.isEmpty) return 'Chọn ít nhất một ngày';
    if (_slotsKind == DaySlotsKind.every && _to <= _from) return 'Giờ kết thúc phải sau giờ bắt đầu';
    if (_slotsKind == DaySlotsKind.at && _at.isEmpty) return 'Thêm ít nhất một mốc giờ';
    return null;
  }

  Future<void> _save() async {
    if (_error != null) return;
    final repo = ref.read(habitRepositoryProvider);
    final router = GoRouter.of(context);
    final slots = _slots;
    // Yes/no done several times a day → "N lần", one per slot.
    final perSlot = _kind == HabitKind.check && !slots.isOnce;
    final target = perSlot ? slots.count : (_kind == HabitKind.check ? 1 : int.parse(_target.text));
    final unit = perSlot
        ? _timesUnit
        : switch (_kind) {
            HabitKind.check => '',
            HabitKind.duration => habitDurationUnit,
            HabitKind.count => _unit.text.trim(),
          };
    final reminder = slots.isOnce ? _reminder : null;
    final name = _name.text.trim();
    if (reminder != null || (!slots.isOnce && slots.remind)) {
      await ReminderPrompt.offer(context, ref, what: name);
      if (!mounted) return;
    }
    final fb = ActionFeedback.of(context);
    try {
      if (_isNew) {
        await repo.add(name: name, iconKey: _icon, target: target, unit: unit, schedule: _schedule, reminderMinutes: reminder, slots: slots);
      } else {
        await repo.update(widget.id!, name: name, iconKey: _icon, target: target, unit: unit, schedule: _schedule, reminderMinutes: reminder, slots: slots);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Không lưu được thói quen: $e')));
      }
      rethrow;
    }
    router.popOr(_isNew ? '/habits' : '/habit/${widget.id}');
    fb.done(_isNew ? 'Đã tạo thói quen' : 'Đã lưu thay đổi', detail: name);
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
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final key in IconRegistry.habitKeys)
                  GestureDetector(
                    onTap: () => setState(() => _icon = key),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: key == _icon ? c.primary : c.surface2),
                      child: Icon(IconRegistry.of(key), size: 22, color: key == _icon ? c.onPrimary : c.text),
                    ),
                  ),
              ],
            ),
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
            Row(
              children: [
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
              ],
            ),
          ],
          const SizedBox(height: 20),

          const SectionHeader(title: 'Tần suất'),
          _Segmented<HabitScheduleKind>(
            value: _scheduleKind,
            options: const [
              (HabitScheduleKind.daily, 'Hằng ngày'),
              (HabitScheduleKind.weekdays, 'Chọn thứ'),
              (HabitScheduleKind.timesPerWeek, 'Lần/tuần'),
              (HabitScheduleKind.interval, 'Tuỳ chỉnh'),
            ],
            onChanged: (k) => setState(() => _scheduleKind = k),
          ),
          const SizedBox(height: 12),
          if (_scheduleKind == HabitScheduleKind.weekdays)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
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
              ],
            ),
          if (_scheduleKind == HabitScheduleKind.timesPerWeek)
            AppCard(
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text('$_times lần mỗi tuần', style: AppText.bodyMedium.copyWith(color: c.text)),
                  ),
                  IconButton(onPressed: _times > 1 ? () => setState(() => _times--) : null, icon: const Icon(Icons.remove_rounded)),
                  IconButton(onPressed: _times < 6 ? () => setState(() => _times++) : null, icon: const Icon(Icons.add_rounded)),
                ],
              ),
            ),
          if (_scheduleKind == HabitScheduleKind.interval) _intervalCard(c),
          if (_scheduleKind != HabitScheduleKind.daily) ...[
            const SizedBox(height: 8),
            Text(switch (_scheduleKind) {
              HabitScheduleKind.weekdays => 'Ngày không chọn sẽ không bị tính là lỡ.',
              HabitScheduleKind.timesPerWeek => 'Làm ngày nào cũng được; chuỗi tính theo tuần đạt đủ số lần.',
              _ => _intervalHint,
            }, style: AppText.caption.copyWith(color: c.textMuted)),
          ],
          const SizedBox(height: 20),

          const SectionHeader(title: 'Trong ngày'),
          _Segmented<DaySlotsKind>(
            value: _slotsKind,
            options: const [(DaySlotsKind.once, 'Một lần'), (DaySlotsKind.every, 'Lặp theo giờ'), (DaySlotsKind.at, 'Chọn mốc giờ')],
            onChanged: (k) => setState(() => _slotsKind = k),
          ),
          if (!_slots.isOnce) ...[
            const SizedBox(height: 12),
            _slotsCard(c),
            const SizedBox(height: 8),
            Text(_slotsHint, style: AppText.caption.copyWith(color: c.textMuted)),
          ],
          if (_slots.isOnce) ...[
            const SizedBox(height: 20),
            const SectionHeader(title: 'Nhắc nhở'),
            AppCard(
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
              onTap: _pickReminder,
              child: Row(
                children: [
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
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text('Không nhắc nếu đã xong hoặc bỏ qua trong ngày.', style: AppText.caption.copyWith(color: c.textMuted)),
          ],
          const SizedBox(height: 28),
          if (_error != null && _name.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: AppText.label.copyWith(color: c.danger),
              ),
            ),
          FilledButton(onPressed: _error == null ? _save : null, child: Text(_isNew ? 'Tạo thói quen' : 'Lưu thay đổi')),
        ],
      ),
    );
  }

  String get _intervalHint {
    final next = _schedule.nextOn(today());
    return 'Ngày không đến lượt sẽ không bị tính là lỡ; chuỗi tính theo số lần liên tiếp.'
        '${next == null ? '' : ' Lần tới: ${formatDayInSentence(next)}.'}';
  }

  String get _slotsHint {
    final n = _slots.count;
    if (_kind == HabitKind.check) return 'Mỗi mốc tính 1 lần — mục tiêu $n lần/ngày. Mỗi lần chạm nút hoàn thành ghi 1 lần.';
    final unit = _kind == HabitKind.duration ? habitDurationUnit : _unit.text.trim();
    return 'Mục tiêu ${_target.text} $unit/ngày chia đều cho $n mốc; chỉ nhắc khi chưa làm kịp phần của mốc đó.';
  }

  Widget _stepper({required String label, VoidCallback? onTap, VoidCallback? onMinus, VoidCallback? onPlus, required Color color}) => Row(
    children: [
      Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(label, style: AppText.bodyMedium.copyWith(color: color)),
          ),
        ),
      ),
      IconButton(onPressed: onMinus, icon: const Icon(Icons.remove_rounded)),
      IconButton(onPressed: onPlus, icon: const Icon(Icons.add_rounded)),
    ],
  );

  Widget _timeTile(AppColors c, String label, int minutes, ValueChanged<int> onPicked) => InkWell(
    borderRadius: BorderRadius.circular(AppRadius.sm),
    onTap: () async {
      final m = await _pickTime(minutes, label);
      if (m != null) onPicked(m);
    },
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: AppText.body.copyWith(color: c.text)),
          ),
          Text(DaySlots.hm(minutes), style: AppText.bodyMedium.copyWith(color: c.primary)),
          const SizedBox(width: 12),
        ],
      ),
    ),
  );

  Widget _intervalCard(AppColors c) => AppCard(
    padding: const EdgeInsets.fromLTRB(16, 4, 4, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _stepper(
          label: 'Mỗi $_every ${_unitEvery.label}',
          color: c.text,
          onMinus: _every > 1 ? () => setState(() => _every--) : null,
          onPlus: _every < HabitSchedule.maxEvery ? () => setState(() => _every++) : null,
        ),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: _Segmented<IntervalUnit>(
            value: _unitEvery,
            options: const [(IntervalUnit.day, 'Ngày'), (IntervalUnit.week, 'Tuần'), (IntervalUnit.month, 'Tháng')],
            onChanged: (u) => setState(() => _unitEvery = u),
          ),
        ),
        InkWell(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          onTap: _pickStart,
          child: Padding(
            padding: const EdgeInsets.only(top: 12, right: 12),
            child: LabelValue(
              label: Text('Bắt đầu từ', style: AppText.body.copyWith(color: c.text)),
              value: Text(formatDayWithDate(_start), style: AppText.bodyMedium.copyWith(color: c.primary)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8, right: 12),
          child: Text('Lặp: ${_schedule.label()}', style: AppText.label.copyWith(color: c.textMuted)),
        ),
      ],
    ),
  );

  Widget _slotsCard(AppColors c) {
    final slots = _slots.minutes;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_slotsKind == DaySlotsKind.every) ...[
            _stepper(
              label: 'Mỗi ${DaySlots.duration(_interval)}',
              color: c.text,
              onTap: _customInterval,
              onMinus: _interval > _intervalSteps.first ? () => _stepInterval(-1) : null,
              onPlus: _interval < _intervalSteps.last ? () => _stepInterval(1) : null,
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Text('Chạm vào số để nhập khoảng tuỳ ý', style: AppText.caption.copyWith(color: c.textMuted)),
            ),
            _timeTile(c, 'Từ', _from, (m) => setState(() => _from = m)),
            _timeTile(c, 'Đến', _to, (m) => setState(() => _to = m)),
          ],
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final m in slots)
                  _slotsKind == DaySlotsKind.at
                      ? InputChip(
                          label: Text(DaySlots.hm(m)),
                          onDeleted: () => setState(() => _at.remove(m)),
                          deleteButtonTooltipMessage: 'Bỏ mốc ${DaySlots.hm(m)}',
                        )
                      : Chip(label: Text(DaySlots.hm(m)), visualDensity: VisualDensity.compact),
                if (_slotsKind == DaySlotsKind.at && slots.length < DaySlots.maxSlots)
                  ActionChip(
                    avatar: Icon(Icons.add_rounded, size: 18, color: c.primary),
                    label: Text('Thêm giờ', style: AppText.label.copyWith(color: c.primary)),
                    onPressed: () async {
                      final last = slots.isEmpty ? 8 * 60 : (slots.last + 60).clamp(0, 23 * 60 + 59);
                      final m = await _pickTime(last, 'Thêm mốc giờ');
                      if (m != null && !_at.contains(m)) setState(() => _at = [..._at, m]..sort());
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(
              '${slots.length} lần mỗi ngày${slots.length >= DaySlots.maxSlots ? ' (tối đa ${DaySlots.maxSlots})' : ''}',
              style: AppText.label.copyWith(color: c.textMuted),
            ),
          ),
          SwitchListTile(
            contentPadding: const EdgeInsets.only(right: 4),
            title: Text('Nhắc ở mỗi mốc giờ', style: AppText.body.copyWith(color: c.text)),
            value: _slotRemind,
            onChanged: (v) => setState(() => _slotRemind = v),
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
      child: Row(
        children: [
          for (final (v, label) in options)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: v == value ? c.surface : Colors.transparent, borderRadius: BorderRadius.circular(9)),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.label.copyWith(color: v == value ? c.text : c.textMuted),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
