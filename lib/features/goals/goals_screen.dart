import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import '../../data/db/database.dart';
import '../../data/goals.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

String _num(num v, String unit) {
  final n = v is int ? v : (v * 10).round() / 10;
  final text = n == n.roundToDouble() ? _thousands(n.round()) : n.toString().replaceAll('.', ',');
  return unit.isEmpty ? text : '$text $unit';
}

String _thousands(int v) => formatVnd(v).replaceAll('đ', '').replaceAll('−', '-');

/// Formats a goal amount (VND for money goals).
String goalAmount(Goal g, num v) => g.kind == GoalKind.money ? formatVnd(v.round()) : _num(v, g.unit);

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final all = ref.watch(goalProgressProvider);
    final active = all.where((p) => !p.goal.archived).toList();
    final archived = all.where((p) => p.goal.archived).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Mục tiêu')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/goal/new'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Mục tiêu mới'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          if (active.isEmpty)
            EmptyState(
              icon: Icons.flag_outlined,
              title: 'Chưa có mục tiêu',
              message: 'Gắn với thói quen ("Chạy 150 buổi năm nay"), việc có tag, số dư tiết kiệm, hoặc tự cập nhật.',
              actionLabel: 'Tạo mục tiêu',
              onAction: () => context.push('/goal/new'),
            ),
          for (final p in active) ...[GoalCard(progress: p), const SizedBox(height: 10)],
          if (archived.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('ĐÃ LƯU TRỮ', style: AppText.label.copyWith(color: c.textMuted)),
            const SizedBox(height: 8),
            for (final p in archived) ...[GoalCard(progress: p), const SizedBox(height: 10)],
          ],
        ],
      ),
    );
  }
}

class GoalCard extends ConsumerWidget {
  const GoalCard({super.key, required this.progress, this.compact = false});
  final GoalProgress progress;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final p = progress;
    final g = p.goal;
    // Status always comes as icon + text, never color alone.
    final (IconData icon, String status, Color color) = switch (p) {
      _ when p.done => (Icons.emoji_events_outlined, 'Đã đạt', c.success),
      _ when p.missingSource => (Icons.link_off_rounded, 'Mất liên kết nguồn', c.warning),
      _ when p.overdue => (Icons.event_busy_outlined, 'Quá hạn', c.danger),
      _ when p.behind => (Icons.trending_down_rounded, 'Chậm hơn kỳ vọng', c.warning),
      _ when p.ahead => (Icons.trending_up_rounded, 'Nhanh hơn kỳ vọng', c.success),
      _ when p.expected != null => (Icons.check_circle_outline_rounded, 'Đúng tiến độ', c.primary),
      _ => (Icons.flag_outlined, '${(p.ratio * 100).round()}%', c.primary),
    };
    final pace = p.done || p.perDay == null
        ? null
        : (p.daysLeft! > 14 ? 'Cần ~${goalAmount(g, p.perWeek!)}/tuần' : 'Cần ~${goalAmount(g, p.perDay!)}/ngày');

    return AppCard(
      onTap: () => context.push('/goal/${g.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(g.title, style: AppText.bodyMedium.copyWith(color: g.archived ? c.textMuted : c.text)),
          const SizedBox(height: 2),
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 4),
              Flexible(
                child: Text(status, style: AppText.caption.copyWith(color: color)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Stack(
            children: [
              AppProgressBar(value: p.ratio, height: 8, color: p.done ? c.success : c.primary),
              // Expected-pace marker.
              if (p.expected != null && !p.done)
                Positioned.fill(
                  child: Align(
                    alignment: Alignment(((p.expected! / g.target).clamp(0.0, 1.0) * 2) - 1, 0),
                    child: Container(width: 2, height: 12, color: c.text),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          LabelValue(
            label: Text('${goalAmount(g, p.current)} / ${goalAmount(g, g.target)}', style: AppText.label.copyWith(color: c.text)),
            value: Text(
              [if (p.daysLeft != null && p.daysLeft! >= 0) 'còn ${p.daysLeft} ngày', ?pace].join(' · '),
              style: AppText.caption.copyWith(color: c.textMuted),
            ),
          ),
          if (!compact && p.behind && (g.why ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: c.warningSoft, borderRadius: BorderRadius.circular(AppRadius.sm)),
              child: Text('Vì sao: ${g.why!.trim()}', style: AppText.body.copyWith(color: c.text)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Create / edit a goal; manual goals get a progress updater.
class GoalEditScreen extends ConsumerStatefulWidget {
  const GoalEditScreen({super.key, this.id});
  final int? id;

  @override
  ConsumerState<GoalEditScreen> createState() => _GoalEditScreenState();
}

class _GoalEditScreenState extends ConsumerState<GoalEditScreen> {
  final _title = TextEditingController();
  final _why = TextEditingController();
  final _target = TextEditingController();
  final _unit = TextEditingController();
  final _tag = TextEditingController();
  GoalKind _kind = GoalKind.habit;
  HabitMeasure _measure = HabitMeasure.days;
  int? _habitId;
  int? _accountId;
  DateTime _start = today();
  DateTime? _deadline = DateTime(DateTime.now().year, 12, 31);
  bool _loaded = false;

  bool get _isNew => widget.id == null;

  @override
  void dispose() {
    for (final c in [_title, _why, _target, _unit, _tag]) {
      c.dispose();
    }
    super.dispose();
  }

  void _load(Goal g) {
    _loaded = true;
    _title.text = g.title;
    _why.text = g.why ?? '';
    _target.text = '${g.target}';
    _unit.text = g.unit;
    _tag.text = g.tag ?? '';
    _kind = g.kind;
    _measure = g.habitMeasure;
    _habitId = g.habitId;
    _accountId = g.accountId;
    _start = g.startDate;
    _deadline = g.deadline;
  }

  String? get _error {
    if (_title.text.trim().isEmpty) return 'Nhập tên mục tiêu';
    if ((int.tryParse(_target.text.replaceAll('.', '')) ?? 0) <= 0) return 'Nhập đích đến lớn hơn 0';
    if (_kind == GoalKind.habit && _habitId == null) return 'Chọn thói quen';
    if (_kind == GoalKind.task && _tag.text.trim().isEmpty) return 'Nhập tag của việc';
    if (_kind == GoalKind.money && _accountId == null) return 'Chọn tài khoản';
    if (_deadline != null && _deadline!.isBefore(_start)) return 'Hạn phải sau ngày bắt đầu';
    return null;
  }

  Future<void> _save() async {
    if (_error != null) return;
    final repo = ref.read(goalRepositoryProvider);
    final c = GoalsCompanion(
      title: Value(_title.text.trim()),
      why: Value(_why.text.trim().isEmpty ? null : _why.text.trim()),
      kind: Value(_kind.name),
      target: Value(int.parse(_target.text.replaceAll('.', ''))),
      unit: Value(_kind == GoalKind.money ? '' : _unit.text.trim()),
      startDate: Value(dayOf(_start)),
      deadline: Value(_deadline == null ? null : dayOf(_deadline!)),
      habitId: Value(_kind == GoalKind.habit ? _habitId : null),
      habitMeasure: Value(_measure.name),
      tag: Value(_kind == GoalKind.task ? _tag.text.trim().replaceFirst('#', '') : null),
      accountId: Value(_kind == GoalKind.money ? _accountId : null),
    );
    if (_isNew) {
      await repo.add(c);
    } else {
      await repo.update(widget.id!, c);
    }
    if (mounted) context.pop();
  }

  Future<void> _pickDate({required bool deadline}) async {
    final d = await showDatePicker(
      context: context,
      initialDate: deadline ? (_deadline ?? addDays(_start, 30)) : _start,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => deadline ? _deadline = d : _start = d);
  }

  Future<void> _updateManual(GoalProgress p) async {
    final ctl = TextEditingController(text: '${p.current}');
    final v = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cập nhật tiến độ'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(suffixText: p.goal.unit),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(context, int.tryParse(ctl.text)), child: const Text('Lưu')),
        ],
      ),
    );
    if (v != null) await ref.read(goalRepositoryProvider).setManual(p.goal.id, v);
  }

  Future<void> _delete(Goal g) async {
    final fb = ActionFeedback.of(context);
    final ok = await fb.confirm(
      title: 'Xoá mục tiêu?',
      message: '"${g.title}" — dữ liệu thói quen / việc / tài khoản liên kết vẫn giữ nguyên.',
      confirmLabel: 'Xoá',
      destructive: true,
    );
    if (!ok) return;
    if (mounted) context.pop();
    await ref.read(goalRepositoryProvider).delete(g.id);
    fb.done('Đã xoá', detail: g.title, icon: Icons.delete_outline_rounded);
  }

  Future<void> _toggleArchive(Goal g) async {
    final fb = ActionFeedback.of(context);
    final repo = ref.read(goalRepositoryProvider);
    if (!g.archived &&
        !await fb.confirm(
          title: 'Lưu trữ mục tiêu?',
          message: '"${g.title}" sẽ ẩn khỏi danh sách. Có thể khôi phục sau.',
          confirmLabel: 'Lưu trữ',
          icon: Icons.inventory_2_outlined,
        )) {
      return;
    }
    await repo.setArchived(g.id, !g.archived);
    fb.done(
      g.archived ? 'Đã khôi phục' : 'Đã lưu trữ',
      detail: g.title,
      icon: g.archived ? Icons.unarchive_outlined : Icons.inventory_2_outlined,
      onUndo: () => repo.setArchived(g.id, g.archived),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final progress = widget.id == null ? null : ref.watch(goalProgressProvider).where((p) => p.goal.id == widget.id).firstOrNull;
    if (progress != null && !_loaded) _load(progress.goal);
    final habits = (ref.watch(habitsProvider).value ?? const <Habit>[]).where((h) => !h.archived).toList();
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];

    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Text(t, style: AppText.label.copyWith(color: c.textMuted)),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'Mục tiêu mới' : 'Sửa mục tiêu'),
        actions: [
          if (progress != null)
            PopupMenuButton<String>(
              tooltip: 'Thêm',
              onSelected: (v) => v == 'archive'
                  ? _toggleArchive(progress.goal)
                  : _delete(progress.goal),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'archive', child: Text(progress.goal.archived ? 'Khôi phục' : 'Lưu trữ')),
                const PopupMenuItem(value: 'delete', child: Text('Xoá')),
              ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (progress != null) ...[
            GoalCard(progress: progress),
            if (progress.goal.kind == GoalKind.manual) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _updateManual(progress),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Cập nhật tiến độ'),
              ),
            ],
            const SizedBox(height: 8),
          ],
          label('Tên'),
          TextField(
            controller: _title,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(fillColor: c.surface, hintText: 'vd: Chạy 150 buổi năm 2027'),
          ),
          label('Đo bằng'),
          SegmentedButton<GoalKind>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: GoalKind.habit, label: Text('Thói quen')),
              ButtonSegment(value: GoalKind.task, label: Text('Việc')),
              ButtonSegment(value: GoalKind.money, label: Text('Tiền')),
              ButtonSegment(value: GoalKind.manual, label: Text('Tự nhập')),
            ],
            selected: {_kind},
            onSelectionChanged: (v) => setState(() => _kind = v.first),
          ),
          const SizedBox(height: 10),
          switch (_kind) {
            GoalKind.habit => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: habits.any((h) => h.id == _habitId) ? _habitId : null,
                  decoration: InputDecoration(fillColor: c.surface, hintText: 'Chọn thói quen'),
                  items: [for (final h in habits) DropdownMenuItem(value: h.id, child: Text(h.name))],
                  onChanged: (v) => setState(() {
                    _habitId = v;
                    final h = habits.where((h) => h.id == v).firstOrNull;
                    if (h != null && _unit.text.isEmpty) _unit.text = _measure == HabitMeasure.sum ? h.unit : 'buổi';
                  }),
                ),
                const SizedBox(height: 8),
                SegmentedButton<HabitMeasure>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: HabitMeasure.days, label: Text('Số ngày hoàn thành')),
                    ButtonSegment(value: HabitMeasure.sum, label: Text('Tổng số lượng')),
                  ],
                  selected: {_measure},
                  onSelectionChanged: (v) => setState(() => _measure = v.first),
                ),
              ],
            ),
            GoalKind.task => TextField(
              controller: _tag,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                fillColor: c.surface,
                prefixText: '#',
                hintText: 'sách',
                helperText: 'Đếm việc có tag này được hoàn thành từ ngày bắt đầu',
              ),
            ),
            GoalKind.money => DropdownButtonFormField<int>(
              isExpanded: true,
              initialValue: accounts.any((a) => a.id == _accountId) ? _accountId : null,
              decoration: InputDecoration(
                fillColor: c.surface,
                hintText: 'Chọn tài khoản',
                helperText: 'Tiến độ = số dư hiện tại của tài khoản',
              ),
              items: [for (final a in accounts) DropdownMenuItem(value: a.id, child: Text('${a.name} · ${formatVnd(a.balance)}'))],
              onChanged: (v) => setState(() => _accountId = v),
            ),
            GoalKind.manual => Text('Tự cập nhật con số trên màn mục tiêu.', style: AppText.caption.copyWith(color: c.textMuted)),
          },
          label('Đích đến'),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _target,
                  onChanged: (_) => setState(() {}),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(fillColor: c.surface, hintText: _kind == GoalKind.money ? '50000000' : '150'),
                ),
              ),
              if (_kind != GoalKind.money) ...[
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _unit,
                    decoration: InputDecoration(fillColor: c.surface, hintText: 'đơn vị'),
                  ),
                ),
              ],
            ],
          ),
          label('Thời gian'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _DateRow(label: 'Bắt đầu', value: formatDayWithDate(_start), onTap: () => _pickDate(deadline: false)),
                Divider(height: 1, indent: 16, color: c.border),
                _DateRow(
                  label: 'Hạn',
                  value: _deadline == null ? 'Không hạn' : formatDayWithDate(_deadline!),
                  onTap: () => _pickDate(deadline: true),
                  onClear: _deadline == null ? null : () => setState(() => _deadline = null),
                ),
              ],
            ),
          ),
          label('Vì sao mục tiêu này quan trọng?'),
          TextField(
            controller: _why,
            minLines: 2,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(fillColor: c.surface, hintText: 'Hiện lại khi bạn chậm tiến độ'),
          ),
          const SizedBox(height: 24),
          if (_error != null && _title.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: AppText.label.copyWith(color: c.danger),
              ),
            ),
          FilledButton(onPressed: _error == null ? _save : null, child: Text(_isNew ? 'Tạo mục tiêu' : 'Lưu thay đổi')),
        ],
      ),
    );
  }
}

class _DateRow extends StatelessWidget {
  const _DateRow({required this.label, required this.value, required this.onTap, this.onClear});
  final String label;
  final String value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 6, onClear == null ? 16 : 0, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(label, style: AppText.body.copyWith(color: c.text)),
              ),
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: AppText.bodyMedium.copyWith(color: c.primary),
                ),
              ),
              if (onClear != null)
                IconButton(
                  tooltip: 'Bỏ hạn',
                  onPressed: onClear,
                  icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
