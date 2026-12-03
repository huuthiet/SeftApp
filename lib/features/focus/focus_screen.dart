import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import '../../data/models.dart';
import '../../data/phase3.dart';
import '../../data/providers.dart';
import '../../data/settings.dart';
import 'focus_controller.dart';

String formatMinutesLong(int m) => m < 60 ? '$m phút' : '${m ~/ 60} giờ${m % 60 == 0 ? '' : ' ${m % 60} phút'}';

/// Pomodoro timer linked to a task, plus focus statistics.
class FocusScreen extends ConsumerStatefulWidget {
  const FocusScreen({super.key, this.taskId});
  final int? taskId;

  @override
  ConsumerState<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends ConsumerState<FocusScreen> {
  late int? _taskId = widget.taskId;
  int? _minutes;
  Timer? _ui;

  @override
  void initState() {
    super.initState();
    _ui = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ui?.cancel();
    super.dispose();
  }

  void _start(List<Task> open) {
    final t = open.where((x) => x.id == _taskId).firstOrNull;
    ref.read(focusControllerProvider.notifier).start(taskId: t?.id, label: t?.title ?? '', tags: t?.tags ?? const [], minutes: _minutes);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = ref.watch(focusControllerProvider);
    final ctl = ref.read(focusControllerProvider.notifier);
    final settings = ref.watch(settingsProvider);
    final tasks = ref.watch(tasksProvider).value ?? const <Task>[];
    final open = tasks.where((t) => !t.done).toList();
    final sessions = ref.watch(focusSessionsProvider).value ?? const <FocusSession>[];
    final now = DateTime.now();
    final remaining = s.remaining(now);
    final total = Duration(minutes: s.planned > 0 ? s.planned : (_minutes ?? settings.focusMinutes));
    final ratio = s.running ? 1 - remaining.inMilliseconds / total.inMilliseconds : 0.0;
    final shown = s.running ? remaining : total;
    final mm = shown.inMinutes.toString().padLeft(2, '0');
    final ss = (shown.inSeconds % 60).toString().padLeft(2, '0');
    final todayMin = FocusStats.perDay(sessions, now, days: 1).single;
    final week = FocusStats.perDay(sessions, now);
    final tags = FocusStats.perTag(sessions, addDays(today(), -29));
    final color = s.phase == FocusPhase.rest ? c.success : c.primary;

    return Scaffold(
      appBar: AppBar(title: const Text('Tập trung')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          AppCard(
            child: Column(children: [
              Text(
                switch (s.phase) {
                  FocusPhase.focus => s.label.isEmpty ? 'Đang tập trung' : s.label,
                  FocusPhase.rest => 'Nghỉ ngơi',
                  FocusPhase.idle => ctl.justFinished ? 'Xong một phiên! 🎉' : 'Sẵn sàng',
                },
                textAlign: TextAlign.center,
                style: AppText.headline.copyWith(color: c.text),
              ),
              const SizedBox(height: 16),
              Semantics(
                label: 'Còn lại $mm phút $ss giây',
                child: SizedBox(
                  width: 220,
                  height: 220,
                  child: CustomPaint(
                    painter: _RingPainter(ratio: ratio.clamp(0.0, 1.0), color: color, track: c.surface2),
                    child: Center(child: Text('$mm:$ss', style: AppText.display.copyWith(color: c.text, fontSize: 48))),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (!s.running) ...[
                DropdownButtonFormField<int?>(
                  isExpanded: true,
                  initialValue: open.any((t) => t.id == _taskId) ? _taskId : null,
                  decoration: InputDecoration(fillColor: c.surface2, prefixIcon: const Icon(Icons.check_box_outlined)),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Không gắn việc')),
                    for (final t in open) DropdownMenuItem(value: t.id, child: Text(t.title, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => _taskId = v),
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
                  for (final m in {15, settings.focusMinutes, 50}.toList()..sort())
                    ChoiceChip(
                      label: Text('$m phút'),
                      selected: (_minutes ?? settings.focusMinutes) == m,
                      onSelected: (_) => setState(() => _minutes = m),
                    ),
                ]),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () => _start(open),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Bắt đầu'),
                ),
                if (ctl.justFinished) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: ctl.startBreak,
                    icon: const Icon(Icons.coffee_outlined),
                    label: Text('Nghỉ ${settings.breakMinutes} phút'),
                  ),
                ],
              ] else
                OutlinedButton.icon(
                  onPressed: () => ctl.stop(),
                  icon: const Icon(Icons.stop_rounded),
                  label: Text(s.phase == FocusPhase.rest ? 'Bỏ nghỉ' : 'Dừng (lưu thời gian đã làm)'),
                ),
              if (s.running && !settings.notificationsEnabled) ...[
                const SizedBox(height: 8),
                Text('Bật thông báo trong Cài đặt để được báo khi hết giờ dù đang ở app khác.',
                    textAlign: TextAlign.center, style: AppText.caption.copyWith(color: c.textMuted)),
              ],
            ]),
          ),
          const SizedBox(height: 20),
          SectionHeader(title: 'Hôm nay', count: formatMinutesLong(todayMin)),
          AppCard(child: _WeekBars(values: week, end: now)),
          if (tags.isNotEmpty) ...[
            const SizedBox(height: 20),
            const SectionHeader(title: 'Theo tag · 30 ngày'),
            AppCard(
              child: Column(children: [
                for (final (tag, m) in tags.take(6))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      LabelValue(
                        label: Text(tag, style: AppText.body.copyWith(color: c.text)),
                        value: Text(formatMinutesLong(m), style: AppText.label.copyWith(color: c.text)),
                      ),
                      const SizedBox(height: 4),
                      AppProgressBar(value: m / tags.first.$2),
                    ]),
                  ),
              ]),
            ),
          ],
          if (sessions.isNotEmpty) ...[
            const SizedBox(height: 20),
            const SectionHeader(title: 'Phiên gần đây'),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (final f in sessions.take(10))
                  ListTile(
                    dense: true,
                    leading: Icon(f.completed ? Icons.check_circle_outline_rounded : Icons.timelapse_rounded,
                        color: f.completed ? c.success : c.textMuted),
                    title: Text(f.label.isEmpty ? 'Không gắn việc' : f.label, style: AppText.body.copyWith(color: c.text)),
                    subtitle: Text('${formatDayLabel(f.start)} · ${formatTime(f.start)}${f.completed ? '' : ' · dừng sớm'}',
                        style: AppText.caption.copyWith(color: c.textMuted)),
                    trailing: Text('${f.minutes} phút', style: AppText.label.copyWith(color: c.text)),
                  ),
              ]),
            ),
          ],
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.ratio, required this.color, required this.track});
  final double ratio;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width, size.height) / 2 - 8;
    final center = size.center(Offset.zero);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, r, p..color = track);
    if (ratio > 0) {
      canvas.drawArc(Rect.fromCircle(center: center, radius: r), -math.pi / 2, 2 * math.pi * ratio, false, p..color = color);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.ratio != ratio || old.color != color;
}

/// Minutes per day for the last 7 days; only today's value is labeled.
class _WeekBars extends StatelessWidget {
  const _WeekBars({required this.values, required this.end});
  final List<int> values;
  final DateTime end;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final max = values.fold<int>(1, math.max);
    return SizedBox(
      height: 80 + MediaQuery.textScalerOf(context).scale(60),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Semantics(
              label: '${weekdayShort[addDays(end, i - values.length + 1).weekday - 1]}: ${values[i]} phút',
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (i == values.length - 1 && values[i] > 0) Text('${values[i]}p', style: AppText.caption.copyWith(color: c.text)),
                const SizedBox(height: 2),
                Container(
                  width: 18,
                  height: values[i] == 0 ? 2 : 70 * values[i] / max,
                  decoration: BoxDecoration(
                    color: values[i] == 0 ? c.border : c.primary,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                  ),
                ),
                const SizedBox(height: 6),
                Text(weekdayShort[addDays(end, i - values.length + 1).weekday - 1], style: AppText.caption.copyWith(color: c.textMuted)),
              ]),
            ),
          ),
      ]),
    );
  }
}
