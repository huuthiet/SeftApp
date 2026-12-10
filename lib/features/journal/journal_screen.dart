import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import '../../data/insights.dart';
import '../../data/providers.dart';
import '../../data/repositories/phase2_repository.dart';

const moodIcons = [
  Icons.sentiment_very_dissatisfied_rounded,
  Icons.sentiment_dissatisfied_rounded,
  Icons.sentiment_neutral_rounded,
  Icons.sentiment_satisfied_rounded,
  Icons.sentiment_very_satisfied_rounded,
];
const moodLabels = ['Tệ', 'Không vui', 'Bình thường', 'Vui', 'Tuyệt'];
const energyLabels = ['Kiệt sức', 'Mệt', 'Vừa', 'Khoẻ', 'Tràn đầy'];

/// One-tap mood (faces) and energy (1–5) for [day]. Tapping the selected
/// value again clears it.
class MoodEnergyPicker extends ConsumerWidget {
  const MoodEnergyPicker({super.key, required this.day, this.log});
  final DateTime day;
  final DailyLog? log;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final repo = ref.read(journalRepositoryProvider);
    final mood = log?.mood;
    final energy = log?.energy;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text('Tâm trạng', style: AppText.label.copyWith(color: c.textMuted))),
        if (mood != null) Text(moodLabels[mood - 1], style: AppText.label.copyWith(color: c.text)),
      ]),
      const SizedBox(height: 6),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (var i = 1; i <= 5; i++)
          Semantics(
            selected: mood == i,
            button: true,
            label: 'Tâm trạng: ${moodLabels[i - 1]}',
            child: InkResponse(
              radius: 26,
              onTap: () => repo.setMood(day, mood == i ? null : i),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  moodIcons[i - 1],
                  size: 36,
                  color: mood == i ? c.primary : (mood == null ? c.textMuted : c.border),
                ),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: Text('Năng lượng', style: AppText.label.copyWith(color: c.textMuted))),
        if (energy != null) Text(energyLabels[energy - 1], style: AppText.label.copyWith(color: c.text)),
      ]),
      const SizedBox(height: 6),
      Row(children: [
        for (var i = 1; i <= 5; i++) ...[
          if (i > 1) const SizedBox(width: 6),
          Expanded(
            child: Semantics(
              selected: energy == i,
              button: true,
              label: 'Năng lượng $i: ${energyLabels[i - 1]}',
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => repo.setEnergy(day, energy == i ? null : i),
                child: Container(
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: energy != null && i <= energy ? c.primary : c.surface2,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text('$i',
                      style: AppText.label.copyWith(color: energy != null && i <= energy ? c.onPrimary : c.textMuted)),
                ),
              ),
            ),
          ),
        ],
      ]),
    ]);
  }
}

/// Journal: mood trend + one entry per day.
class JournalScreen extends ConsumerWidget {
  const JournalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final logs = ref.watch(dailyLogsProvider).value ?? const <DailyLog>[];
    final t = today();
    final last30 = logs.where((l) => !l.day.isBefore(addDays(t, -29))).toList();
    final avg = Insights.average(last30.where((l) => l.mood != null).map((l) => l.mood!));

    return Scaffold(
      appBar: AppBar(title: const Text('Nhật ký')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/journal/${_key(t)}'),
        icon: const Icon(Icons.edit_outlined),
        label: const Text('Viết hôm nay'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('Tâm trạng 30 ngày', style: AppText.bodyMedium.copyWith(color: c.text))),
                if (avg != null)
                  Text('TB ${avg.toStringAsFixed(1).replaceAll('.', ',')}/5', style: AppText.label.copyWith(color: c.textMuted)),
              ]),
              const SizedBox(height: 12),
              MoodTrendChart(logs: last30, end: t),
            ]),
          ),
          const SizedBox(height: 16),
          if (logs.isEmpty)
            EmptyState(
              icon: Icons.auto_stories_outlined,
              title: 'Chưa có nhật ký',
              message: 'Chấm tâm trạng mỗi ngày ở màn Hôm nay, hoặc viết vài dòng: biết ơn, làm tốt, cần cải thiện.',
              actionLabel: 'Viết hôm nay',
              onAction: () => context.push('/journal/${_key(t)}'),
            ),
          for (final l in logs) ...[
            _LogCard(log: l, onTap: () => context.push('/journal/${_key(l.day)}')),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  static String _key(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

class _LogCard extends StatelessWidget {
  const _LogCard({required this.log, required this.onTap});
  final DailyLog log;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = [log.grateful, log.wentWell, log.improve, log.journal].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    return AppCard(
      onTap: onTap,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(log.mood == null ? Icons.circle_outlined : moodIcons[log.mood! - 1], color: log.mood == null ? c.border : c.primary, size: 28),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(formatDayWithDate(log.day), style: AppText.bodyMedium.copyWith(color: c.text)),
            Text(
              [
                if (log.mood != null) moodLabels[log.mood! - 1],
                if (log.energy != null) 'năng lượng ${log.energy}/5',
              ].join(' · '),
              style: AppText.caption.copyWith(color: c.textMuted),
            ),
            if (text.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.body.copyWith(color: c.text)),
            ],
          ]),
        ),
      ]),
    );
  }
}

/// Mood 1–5 over the 30 days ending at [end]: 2px line through days with
/// data (gaps stay gaps), 8px dots, recessive grid. Tap a day for its value.
class MoodTrendChart extends StatefulWidget {
  const MoodTrendChart({super.key, required this.logs, required this.end, this.days = 30});
  final List<DailyLog> logs;
  final DateTime end;
  final int days;

  @override
  State<MoodTrendChart> createState() => _MoodTrendChartState();
}

class _MoodTrendChartState extends State<MoodTrendChart> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final start = addDays(widget.end, -(widget.days - 1));
    final values = List<int?>.generate(widget.days, (i) {
      final d = addDays(start, i);
      return widget.logs.where((l) => l.day == d).firstOrNull?.mood;
    });
    if (values.every((v) => v == null)) {
      return SizedBox(
        height: 80,
        child: Center(child: Text('Chưa có dữ liệu — chấm tâm trạng ở màn Hôm nay', style: AppText.caption.copyWith(color: c.textMuted))),
      );
    }
    final sel = _selected;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 22,
        child: sel == null || values[sel] == null
            ? Text('Chạm vào biểu đồ để xem từng ngày', style: AppText.caption.copyWith(color: c.textMuted))
            : Text('${formatDayWithDate(addDays(start, sel))}: ${moodLabels[values[sel]! - 1]} (${values[sel]}/5)',
                style: AppText.caption.copyWith(color: c.text)),
      ),
      LayoutBuilder(builder: (context, box) {
        const leftAxis = 22.0;
        void pick(Offset p) {
          final w = box.maxWidth - leftAxis;
          final i = (((p.dx - leftAxis) / w) * (widget.days - 1)).round().clamp(0, widget.days - 1);
          setState(() => _selected = i);
        }

        return Semantics(
          label: 'Biểu đồ tâm trạng ${widget.days} ngày',
          child: GestureDetector(
            onTapDown: (d) => pick(d.localPosition),
            onHorizontalDragUpdate: (d) => pick(d.localPosition),
            child: CustomPaint(
              size: Size(box.maxWidth, 140),
              painter: _MoodPainter(
                values: values,
                selected: sel,
                line: c.primary,
                grid: c.border,
                text: c.textMuted,
                surface: c.surface,
                leftAxis: leftAxis,
              ),
            ),
          ),
        );
      }),
      const SizedBox(height: 4),
      Row(children: [
        const SizedBox(width: 22),
        Text('${start.day}/${start.month}', style: AppText.caption.copyWith(color: c.textMuted)),
        const Spacer(),
        Text('Hôm nay', style: AppText.caption.copyWith(color: c.textMuted)),
      ]),
    ]);
  }
}

class _MoodPainter extends CustomPainter {
  _MoodPainter({
    required this.values,
    required this.selected,
    required this.line,
    required this.grid,
    required this.text,
    required this.surface,
    required this.leftAxis,
  });

  final List<int?> values;
  final int? selected;
  final Color line;
  final Color grid;
  final Color text;
  final Color surface;
  final double leftAxis;

  @override
  void paint(Canvas canvas, Size size) {
    const top = 8.0, bottom = 8.0;
    final w = size.width - leftAxis;
    final h = size.height - top - bottom;
    double x(int i) => leftAxis + (values.length == 1 ? w / 2 : w * i / (values.length - 1));
    double y(int v) => top + h * (5 - v) / 4;

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var v = 1; v <= 5; v++) {
      canvas.drawLine(Offset(leftAxis, y(v)), Offset(size.width, y(v)), gridPaint);
      final tp = TextPainter(
        text: TextSpan(text: '$v', style: AppText.caption.copyWith(color: text, fontSize: 11)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y(v) - tp.height / 2));
    }

    if (selected != null) {
      canvas.drawLine(Offset(x(selected!), top), Offset(x(selected!), size.height - bottom), gridPaint..strokeWidth = 1.5);
    }

    final path = Path();
    var drawing = false;
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null) {
        drawing = false;
        continue;
      }
      if (!drawing) {
        path.moveTo(x(i), y(v));
        drawing = true;
      } else {
        path.lineTo(x(i), y(v));
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null) continue;
      final r = i == selected ? 6.0 : 4.0;
      canvas.drawCircle(Offset(x(i), y(v)), r + 2, Paint()..color = surface); // 2px surface ring
      canvas.drawCircle(Offset(x(i), y(v)), r, Paint()..color = line);
    }
  }

  @override
  bool shouldRepaint(_MoodPainter old) =>
      old.values != values || old.selected != selected || old.line != line || old.grid != grid;
}

/// Mood, energy and the three prompts for one day. Saves as you type.
class JournalEditScreen extends ConsumerStatefulWidget {
  const JournalEditScreen({super.key, required this.day});
  final DateTime day;

  @override
  ConsumerState<JournalEditScreen> createState() => _JournalEditScreenState();
}

class _JournalEditScreenState extends ConsumerState<JournalEditScreen> with WidgetsBindingObserver {
  final _grateful = TextEditingController();
  final _wentWell = TextEditingController();
  final _improve = TextEditingController();
  final _journal = TextEditingController();
  late final JournalRepository _repo;
  Timer? _debounce;
  bool _loaded = false;
  bool _dirty = false;

  /// Shown under the fields: "Đang lưu…" / "Đã lưu lúc 15:35" — a fixed
  /// "Tự động lưu" never said whether it had saved (bug video _8).
  DateTime? _savedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _repo = ref.read(journalRepositoryProvider);
    _repo.byDay(widget.day).then((l) {
      if (!mounted) return;
      _grateful.text = l?.grateful ?? '';
      _wentWell.text = l?.wentWell ?? '';
      _improve.text = l?.improve ?? '';
      _journal.text = l?.journal ?? '';
      setState(() => _loaded = true);
    });
  }

  /// Leaving the app (or killing it from the switcher) right after typing
  /// must not lose the last words waiting for the debounce.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _dirty) {
      _debounce?.cancel();
      _save();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    if (_dirty) _save(notify: false);
    for (final c in [_grateful, _wentWell, _improve, _journal]) {
      c.dispose();
    }
    super.dispose();
  }

  void _changed(String _) {
    if (!_dirty) setState(() => _dirty = true);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), _save);
  }

  Future<void> _save({bool notify = true}) async {
    _dirty = false;
    await _repo.saveJournal(widget.day,
        grateful: _grateful.text, wentWell: _wentWell.text, improve: _improve.text, journal: _journal.text);
    if (notify && mounted) setState(() => _savedAt = DateTime.now());
  }

  /// "Xong": hide the keyboard and save now.
  void _done() {
    FocusScope.of(context).unfocus();
    _debounce?.cancel();
    if (_dirty) _save();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final day = dayOf(widget.day);
    final log = (ref.watch(dailyLogsProvider).value ?? const <DailyLog>[]).where((l) => l.day == day).firstOrNull;
    Widget field(String label, String hint, TextEditingController ctl, {int lines = 2}) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: AppText.label.copyWith(color: c.textMuted)),
            const SizedBox(height: 6),
            TextField(
              controller: ctl,
              onChanged: _changed,
              minLines: lines,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(fillColor: c.surface, hintText: hint),
            ),
          ]),
        );

    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final status = _dirty
        ? 'Đang lưu…'
        : _savedAt != null
            ? 'Đã lưu lúc ${formatTime(_savedAt!)}'
            : 'Tự động lưu khi bạn gõ';
    return Scaffold(
      appBar: AppBar(
        title: Text(formatDayWithDate(day)),
        // The multi-line keyboard has no "done" key: this closes it.
        actions: [if (typing) TextButton(onPressed: _done, child: const Text('Xong'))],
      ),
      body: !_loaded
          ? const SizedBox.shrink()
          : ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                AppCard(child: MoodEnergyPicker(day: day, log: log)),
                const SizedBox(height: 20),
                field('3 điều biết ơn', '1. …\n2. …\n3. …', _grateful, lines: 3),
                field('Điều mình làm tốt', 'Hôm nay mình đã…', _wentWell),
                field('Điều cần cải thiện', 'Lần sau mình sẽ…', _improve),
                field('Ghi thêm', 'Bất cứ điều gì…', _journal, lines: 4),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(_dirty ? Icons.sync_rounded : Icons.cloud_done_outlined, size: 14, color: c.textMuted),
                  const SizedBox(width: 6),
                  Text(status, style: AppText.caption.copyWith(color: c.textMuted)),
                ]),
              ],
            ),
    );
  }
}
