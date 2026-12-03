import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import '../../data/insights.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../journal/journal_screen.dart';

String _one(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

/// Cross-module statistics: mood trend, mood vs habits / spending /
/// weekday, and the year in numbers.
class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  int _year = DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = today();
    final logs = ref.watch(dailyLogsProvider).value ?? const <DailyLog>[];
    final habits = ref.watch(habitsProvider).value ?? const <Habit>[];
    final tasks = ref.watch(tasksProvider).value ?? const <Task>[];
    // Last 90 days for comparisons.
    final from = addDays(t, -89);
    final recent = logs.where((l) => !l.day.isBefore(from)).toList();
    final spending = ref.watch(dailySpendingProvider((from, addDays(t, 1)))).value ?? const <DateTime, int>{};
    final byHabit = Insights.moodByHabit(recent, habits);
    final bySpend = Insights.moodBySpending(recent, spending);
    final byWeekday = Insights.moodByWeekday(recent);
    final moodDays = recent.where((l) => l.mood != null).length;

    final yearRange = (DateTime(_year), DateTime(_year + 1));
    final money = ref.watch(summaryBetweenProvider(yearRange)).value;
    final cats = ref.watch(categoryTotalsBetweenProvider(yearRange)).value ?? const <CategoryTotal>[];
    final goalsDone = ref.watch(goalProgressProvider).where((g) => g.done).length;
    final year = YearSummary.build(
      year: _year,
      tasks: tasks,
      habits: habits,
      logs: logs,
      income: money?.income ?? 0,
      expense: -(money?.expense ?? 0),
      topCategory: cats.firstOrNull?.name,
      goalsDone: goalsDone,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Thống kê')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Tâm trạng 30 ngày', style: AppText.bodyMedium.copyWith(color: c.text)),
              const SizedBox(height: 12),
              MoodTrendChart(logs: logs, end: t),
            ]),
          ),
          const SizedBox(height: 20),
          SectionHeader(title: 'Tâm trạng & thói quen', count: moodDays == 0 ? null : '90 ngày'),
          if (byHabit.isEmpty)
            _NotEnough(moodDays: moodDays)
          else
            AppCard(
              child: Column(children: [
                for (final s in byHabit) _SplitRow(split: s, withLabel: 'ngày làm', withoutLabel: 'ngày không'),
              ]),
            ),
          const SizedBox(height: 20),
          const SectionHeader(title: 'Tâm trạng & chi tiêu'),
          if (bySpend == null)
            _NotEnough(moodDays: moodDays)
          else
            AppCard(child: _SplitRow(split: bySpend, withLabel: 'ngày chi nhiều', withoutLabel: 'ngày khác')),
          if (byWeekday.any((v) => v != null)) ...[
            const SizedBox(height: 20),
            const SectionHeader(title: 'Tâm trạng theo thứ'),
            AppCard(child: _WeekdayBars(values: byWeekday)),
          ],
          const SizedBox(height: 6),
          Text(
            'Đây là tương quan, không phải nhân quả. Cần ít nhất ${Insights.minDays} ngày mỗi bên để so sánh.',
            style: AppText.caption.copyWith(color: c.textMuted),
          ),
          const SizedBox(height: 24),
          Row(children: [
            Expanded(child: Text('Năm của tôi', style: AppText.title.copyWith(color: c.text))),
            IconButton(tooltip: 'Năm trước', onPressed: () => setState(() => _year--), icon: const Icon(Icons.chevron_left_rounded)),
            Text('$_year', style: AppText.headline.copyWith(color: c.text)),
            IconButton(
              tooltip: 'Năm sau',
              onPressed: _year >= DateTime.now().year ? null : () => setState(() => _year++),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ]),
          const SizedBox(height: 8),
          AdaptiveGrid(minTileWidth: 140, children: [
            _Tile(icon: Icons.task_alt_rounded, label: 'Việc hoàn thành', value: '${year.tasksDone}'),
            _Tile(icon: Icons.local_fire_department_outlined, label: 'Lần hoàn thành thói quen', value: '${year.habitDays}'),
            _Tile(
              icon: Icons.emoji_events_outlined,
              label: 'Chuỗi dài nhất',
              value: year.bestStreakHabit == null ? '—' : '${year.bestStreak}',
              note: year.bestStreakHabit,
            ),
            _Tile(icon: Icons.flag_outlined, label: 'Mục tiêu đã đạt', value: '${year.goalsDone}'),
            _Tile(icon: Icons.trending_up_rounded, label: 'Thu', value: compactVnd(year.income)),
            _Tile(icon: Icons.payments_outlined, label: 'Chi', value: compactVnd(year.expense), note: year.topCategory == null ? null : 'nhiều nhất: ${year.topCategory}'),
            _Tile(
              icon: Icons.sentiment_satisfied_rounded,
              label: 'Tâm trạng TB',
              value: year.moodAvg == null ? '—' : '${_one(year.moodAvg!)}/5',
            ),
            _Tile(icon: Icons.auto_stories_outlined, label: 'Ngày viết nhật ký', value: '${year.journalDays}'),
          ]),
        ],
      ),
    );
  }
}

class _NotEnough extends StatelessWidget {
  const _NotEnough({required this.moodDays});
  final int moodDays;

  @override
  Widget build(BuildContext context) => AppCard(
        child: EmptyState(
          compact: true,
          icon: Icons.insights_outlined,
          title: 'Chưa đủ dữ liệu',
          message: moodDays == 0
              ? 'Chấm tâm trạng mỗi ngày ở màn Hôm nay để thấy mối liên hệ.'
              : 'Mới có $moodDays ngày chấm tâm trạng — cần thêm vài tuần.',
        ),
      );
}

class _SplitRow extends StatelessWidget {
  const _SplitRow({required this.split, required this.withLabel, required this.withoutLabel});
  final MoodSplit split;
  final String withLabel;
  final String withoutLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = split.diff;
    final big = d.abs() >= 0.3;
    final (icon, color) = !big
        ? (Icons.trending_flat_rounded, c.textMuted)
        : d > 0
            ? (Icons.trending_up_rounded, c.success)
            : (Icons.trending_down_rounded, c.warning);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(split.label, style: AppText.bodyMedium.copyWith(color: c.text)),
            Text(
              '$withLabel ${_one(split.withAvg)} (${split.withDays}) · $withoutLabel ${_one(split.withoutAvg)} (${split.withoutDays})',
              style: AppText.caption.copyWith(color: c.textMuted),
            ),
          ]),
        ),
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 4),
        Text(big ? '${d > 0 ? '+' : '−'}${_one(d.abs())}' : 'như nhau', style: AppText.label.copyWith(color: c.text)),
      ]),
    );
  }
}

/// Seven thin bars, one hue; only the best and worst days are labeled.
class _WeekdayBars extends StatelessWidget {
  const _WeekdayBars({required this.values});
  final List<double?> values;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final present = values.whereType<double>().toList();
    final hi = present.reduce((a, b) => a > b ? a : b);
    final lo = present.reduce((a, b) => a < b ? a : b);
    return SizedBox(
      height: 140,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Semantics(
              label: '${weekdayShort[i]}: ${values[i] == null ? 'không có dữ liệu' : _one(values[i]!)}',
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (values[i] != null && (values[i] == hi || values[i] == lo) && hi != lo)
                  Text(_one(values[i]!), style: AppText.caption.copyWith(color: c.text)),
                const SizedBox(height: 2),
                Container(
                  width: 18,
                  height: values[i] == null ? 2 : 90 * values[i]! / 5,
                  decoration: BoxDecoration(
                    color: values[i] == null ? c.border : c.primary,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                  ),
                ),
                const SizedBox(height: 6),
                Text(weekdayShort[i], style: AppText.caption.copyWith(color: c.textMuted)),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.label, required this.value, this.note});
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
        if (note != null) Text(note!, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: c.textMuted)),
      ]),
    );
  }
}
