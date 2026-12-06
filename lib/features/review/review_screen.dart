import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/utils/keep_value.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import '../../data/insights.dart';
import '../../data/providers.dart';
import '../../data/repositories/phase2_repository.dart';
import '../../data/review.dart';
import '../goals/goals_screen.dart';

/// Weekly / monthly review: numbers computed from every module, plus three
/// prompts. "Ưu tiên tới" lines can be turned into tasks.
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key, this.kind = ReviewKind.week});
  final ReviewKind kind;

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  late ReviewPeriod _period = ReviewPeriod.containing(widget.kind, DateTime.now());

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = _period;
    final now = DateTime.now();
    final spending = ref.watchKeep(dailySpendingProvider((p.previous.start, p.end)), #spending) ?? const <DateTime, int>{};
    final summary = ReviewSummary.build(
      period: p,
      now: now,
      tasks: ref.watch(tasksProvider).value ?? const [],
      habits: ref.watch(habitsProvider).value ?? const [],
      logs: ref.watch(dailyLogsProvider).value ?? const <DailyLog>[],
      spending: spending,
    );
    final goals = ref.watch(goalProgressProvider).where((g) => !g.goal.archived).toList();
    final isCurrent = p.contains(now);

    return Scaffold(
      appBar: AppBar(title: const Text('Review')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          SegmentedButton<ReviewKind>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: ReviewKind.week, label: Text('Tuần')),
              ButtonSegment(value: ReviewKind.month, label: Text('Tháng')),
            ],
            selected: {p.kind},
            onSelectionChanged: (v) => setState(() => _period = ReviewPeriod.containing(v.first, p.start)),
          ),
          const SizedBox(height: 8),
          Row(children: [
            IconButton(tooltip: 'Kỳ trước', onPressed: () => setState(() => _period = p.previous), icon: const Icon(Icons.chevron_left_rounded)),
            Expanded(
              child: Column(children: [
                Text(p.label, style: AppText.headline.copyWith(color: c.text)),
                if (isCurrent) Text('Đang diễn ra', style: AppText.caption.copyWith(color: c.textMuted)),
              ]),
            ),
            IconButton(
              tooltip: 'Kỳ sau',
              onPressed: isCurrent ? null : () => setState(() => _period = p.next),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ]),
          const SizedBox(height: 8),
          AdaptiveGrid(minTileWidth: 140, children: [
            _Stat(icon: Icons.task_alt_rounded, label: 'Việc hoàn thành', value: '${summary.tasksDone}',
                note: summary.tasksOpen > 0 ? 'còn ${summary.tasksOpen} việc tồn' : null),
            _Stat(
              icon: Icons.local_fire_department_outlined,
              label: 'Thói quen',
              value: summary.habitRate == null ? '—' : '${(summary.habitRate! * 100).round()}%',
            ),
            _Stat(
              icon: Icons.payments_outlined,
              label: 'Chi tiêu',
              value: formatVnd(summary.spent),
              note: summary.spentPrevious == 0 ? null : _delta(summary.spent, summary.spentPrevious),
            ),
            _Stat(
              icon: Icons.sentiment_satisfied_rounded,
              label: 'Tâm trạng TB',
              value: summary.moodAvg == null ? '—' : '${summary.moodAvg!.toStringAsFixed(1).replaceAll('.', ',')}/5',
              note: summary.moodDays == 0 ? 'chưa chấm ngày nào' : '${summary.moodDays} ngày có chấm',
            ),
          ]),
          if (summary.habits.isNotEmpty) ...[
            const SizedBox(height: 20),
            const SectionHeader(title: 'Thói quen trong kỳ'),
            AppCard(
              child: Column(children: [
                for (final h in summary.habits)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        Expanded(child: Text(h.name, style: AppText.body.copyWith(color: c.text))),
                        Text('${(h.rate * 100).round()}%', style: AppText.label.copyWith(color: c.text)),
                      ]),
                      const SizedBox(height: 4),
                      AppProgressBar(value: h.rate),
                    ]),
                  ),
              ]),
            ),
          ],
          if (goals.isNotEmpty) ...[
            const SizedBox(height: 20),
            SectionHeader(title: 'Mục tiêu', action: 'Xem tất cả', onAction: () => context.push('/goals')),
            for (final g in goals) ...[GoalCard(progress: g, compact: true), const SizedBox(height: 8)],
          ],
          const SizedBox(height: 20),
          const SectionHeader(title: 'Nhìn lại'),
          _ReviewForm(key: ValueKey(p), period: p),
        ],
      ),
    );
  }

  static String _delta(int now, int before) {
    final pct = ((now - before) * 100 / before).round();
    return pct == 0 ? 'bằng kỳ trước' : '${pct > 0 ? '+' : ''}$pct% so với kỳ trước';
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.label, required this.value, this.note});
  final IconData icon;
  final String label;
  final String value;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 16, color: c.primary),
          const SizedBox(width: 6),
          Expanded(child: Text(label, style: AppText.caption.copyWith(color: c.textMuted))),
        ]),
        const SizedBox(height: 6),
        Text(value, style: AppText.title.copyWith(color: c.text)),
        if (note != null) Text(note!, style: AppText.caption.copyWith(color: c.textMuted)),
      ]),
    );
  }
}

class _ReviewForm extends ConsumerStatefulWidget {
  const _ReviewForm({super.key, required this.period});
  final ReviewPeriod period;

  @override
  ConsumerState<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends ConsumerState<_ReviewForm> {
  final _good = TextEditingController();
  final _bad = TextEditingController();
  final _next = TextEditingController();
  late final ReviewRepository _repo;
  Timer? _debounce;
  bool _loaded = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _repo = ref.read(reviewRepositoryProvider);
    _repo.watch(widget.period).first.then((n) {
      if (!mounted) return;
      _good.text = n.good;
      _bad.text = n.bad;
      _next.text = n.next;
      setState(() => _loaded = true);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    if (_dirty) _save();
    for (final c in [_good, _bad, _next]) {
      c.dispose();
    }
    super.dispose();
  }

  ReviewNotes get _notes => ReviewNotes(good: _good.text, bad: _bad.text, next: _next.text);

  Future<void> _save() {
    _dirty = false;
    return _repo.save(widget.period, _notes);
  }

  void _changed(String _) {
    _dirty = true;
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), _save);
  }

  Future<void> _makeTasks() async {
    final items = _notes.nextItems;
    if (items.isEmpty) return;
    final repo = ref.read(taskRepositoryProvider);
    // Due on the first day of the next period.
    final due = widget.period.end.isAfter(today()) ? widget.period.end : today();
    for (final t in items) {
      await repo.add(title: t, due: due, tags: const ['review']);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Đã tạo ${items.length} việc cho ${formatDayInSentence(due)}'),
      action: SnackBarAction(label: 'Xem', onPressed: () => context.go('/tasks')),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (!_loaded) return const SizedBox(height: 100);
    Widget field(String label, String hint, TextEditingController ctl) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(label, style: AppText.label.copyWith(color: c.textMuted)),
            const SizedBox(height: 6),
            TextField(
              controller: ctl,
              onChanged: _changed,
              minLines: 2,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(fillColor: c.surface, hintText: hint),
            ),
          ]),
        );
    final n = _notes.nextItems.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      field('Điều tốt', 'Điều gì đã đi đúng hướng?', _good),
      field('Chưa tốt', 'Điều gì cần làm khác đi?', _bad),
      field(widget.period.kind == ReviewKind.week ? 'Ưu tiên tuần tới' : 'Ưu tiên tháng tới', 'Mỗi dòng một việc', _next),
      OutlinedButton.icon(
        onPressed: n == 0 ? null : _makeTasks,
        icon: const Icon(Icons.playlist_add_rounded, size: 18),
        label: Text(n == 0 ? 'Tạo việc từ ưu tiên' : 'Tạo $n việc từ ưu tiên'),
      ),
      const SizedBox(height: 6),
      Text('Tự động lưu', textAlign: TextAlign.center, style: AppText.caption.copyWith(color: c.textMuted)),
    ]);
  }
}
