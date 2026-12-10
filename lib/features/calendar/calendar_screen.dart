import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/utils/keep_value.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/widgets/primitives.dart';
import '../../data/calendar.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/repositories/phase2_repository.dart';
import 'google_calendar_sync.dart';

enum _View { month, week, day }

/// Calendar: events + tasks with a due date + bills, by month / week / day.
/// Day view is a timeline; drag unscheduled tasks into an hour (time
/// blocking), or long-press a block to move it.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  _View _view = _View.month;
  DateTime _day = today();

  (DateTime, DateTime) get _range => switch (_view) {
    _View.month => (addDays(startOfWeek(startOfMonth(_day)), 0), addDays(startOfWeek(startOfNextMonth(_day)), 7)),
    _View.week => (startOfWeek(_day), addDays(startOfWeek(_day), 7)),
    _View.day => (_day, addDays(_day, 1)),
  };

  void _shift(int dir) => setState(() {
    _day = switch (_view) {
      _View.month => DateTime(_day.year, _day.month + dir, 1),
      _View.week => addDays(_day, 7 * dir),
      _View.day => addDays(_day, dir),
    };
  });

  String get _title => switch (_view) {
    _View.month => 'Tháng ${_day.month}/${_day.year}',
    _View.week => () {
      final s = startOfWeek(_day), e = addDays(s, 6);
      return '${s.day}/${s.month} – ${e.day}/${e.month}';
    }(),
    _View.day => formatDayWithDate(_day),
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final range = _range;
    final events = ref.watchKeep(eventsProvider(range), #events) ?? const <CalendarEvent>[];
    final tasks = ref.watch(tasksProvider).value ?? const <Task>[];
    final recurrings = ref.watch(recurringsProvider).value ?? const <Recurring>[];
    List<CalendarItem> itemsOn(DateTime d) => CalendarItems.forDay(d, events: events, tasks: tasks, recurrings: recurrings);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lịch'),
        actions: [
          if (ref.watch(googleCalendarProvider).connected)
            ref.watch(googleCalendarProvider).syncing
                ? const Padding(padding: EdgeInsets.all(16), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
                : IconButton(
                    tooltip: 'Đồng bộ Google Calendar',
                    onPressed: () => ref.read(googleCalendarProvider.notifier).sync(interactive: true),
                    icon: const Icon(Icons.sync_rounded),
                  ),
          TextButton(onPressed: () => setState(() => _day = today()), child: const Text('Hôm nay')),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showEventSheet(context, day: _day),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Sự kiện'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SegmentedButton<_View>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: _View.month, label: Text('Tháng')),
                ButtonSegment(value: _View.week, label: Text('Tuần')),
                ButtonSegment(value: _View.day, label: Text('Ngày')),
              ],
              selected: {_view},
              onSelectionChanged: (v) => setState(() => _view = v.first),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                IconButton(tooltip: 'Trước', onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left_rounded)),
                Expanded(
                  child: Text(
                    _title,
                    textAlign: TextAlign.center,
                    style: AppText.headline.copyWith(color: c.text),
                  ),
                ),
                IconButton(tooltip: 'Sau', onPressed: () => _shift(1), icon: const Icon(Icons.chevron_right_rounded)),
              ],
            ),
          ),
          Expanded(
            child: switch (_view) {
              _View.month => ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                children: [
                  _MonthGrid(
                    month: startOfMonth(_day),
                    selected: _day,
                    itemsOn: itemsOn,
                    onSelect: (d) => setState(() => _day = d),
                    onOpenDay: (d) => setState(() {
                      _day = d;
                      _view = _View.day;
                    }),
                  ),
                  const SizedBox(height: 16),
                  Text(formatDayWithDate(_day).toUpperCase(), style: AppText.label.copyWith(color: c.textMuted)),
                  const SizedBox(height: 8),
                  _Agenda(items: itemsOn(_day), day: _day),
                ],
              ),
              _View.week => ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                children: [
                  for (var i = 0; i < 7; i++) ...[
                    InkWell(
                      onTap: () => setState(() {
                        _day = addDays(startOfWeek(_day), i);
                        _view = _View.day;
                      }),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 6),
                        child: Text(
                          formatDayWithDate(addDays(startOfWeek(_day), i)).toUpperCase(),
                          style: AppText.label.copyWith(color: addDays(startOfWeek(_day), i) == today() ? c.primary : c.textMuted),
                        ),
                      ),
                    ),
                    _Agenda(items: itemsOn(addDays(startOfWeek(_day), i)), day: addDays(startOfWeek(_day), i), compact: true),
                  ],
                ],
              ),
              _View.day => _DayTimeline(day: _day, items: itemsOn(_day), tasks: tasks),
            },
          ),
        ],
      ),
    );
  }
}

Color _kindColor(AppColors c, CalendarItemKind k) => switch (k) {
  CalendarItemKind.event => c.primary,
  CalendarItemKind.task => c.success,
  CalendarItemKind.bill => c.warning,
};

IconData _kindIcon(CalendarItemKind k) => switch (k) {
  CalendarItemKind.event => Icons.event_outlined,
  CalendarItemKind.task => Icons.check_box_outlined,
  CalendarItemKind.bill => Icons.receipt_long_outlined,
};

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.month, required this.selected, required this.itemsOn, required this.onSelect, required this.onOpenDay});
  final DateTime month;
  final DateTime selected;
  final List<CalendarItem> Function(DateTime) itemsOn;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<DateTime> onOpenDay;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final first = startOfWeek(month);
    final weeks = (startOfNextMonth(month).difference(first).inDays / 7).ceil();
    final t = today();
    return Column(
      children: [
        Row(
          children: [
            for (final w in weekdayShort)
              Expanded(
                child: Center(
                  child: Text(w, style: AppText.caption.copyWith(color: c.textMuted)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var w = 0; w < weeks; w++)
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final d = addDays(first, w * 7 + i);
                      final inMonth = d.month == month.month;
                      final items = itemsOn(d);
                      final isSel = d == dayOf(selected);
                      final kinds = items.map((x) => x.kind).toSet().toList()..sort((a, b) => a.index.compareTo(b.index));
                      return Semantics(
                        button: true,
                        selected: isSel,
                        label: '${formatDayWithDate(d)}, ${items.length} mục',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => isSel ? onOpenDay(d) : onSelect(d),
                          child: Container(
                            height: 52,
                            margin: const EdgeInsets.all(1),
                            decoration: BoxDecoration(
                              color: isSel ? c.primarySoft : null,
                              borderRadius: BorderRadius.circular(10),
                              border: d == t ? Border.all(color: c.primary, width: 1.5) : null,
                            ),
                            // Large text + event dots can exceed the fixed cell
                            // height: shrink to fit instead of overflowing.
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '${d.day}',
                                  style: AppText.label.copyWith(
                                    color: !inMonth ? c.border : (isSel ? c.primary : c.text),
                                    fontWeight: d == t ? FontWeight.w700 : null,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    for (final k in kinds)
                                      Container(
                                        width: 6,
                                        height: 6,
                                        margin: const EdgeInsets.symmetric(horizontal: 1.5),
                                        decoration: BoxDecoration(shape: BoxShape.circle, color: _kindColor(c, k)),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        const SizedBox(height: 8),
        // Legend: color is never the only cue (icons in the agenda too).
        Wrap(
          spacing: 14,
          children: [
            for (final (k, l) in const [
              (CalendarItemKind.event, 'Sự kiện'),
              (CalendarItemKind.task, 'Việc'),
              (CalendarItemKind.bill, 'Hoá đơn'),
            ])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: _kindColor(c, k)),
                  ),
                  const SizedBox(width: 4),
                  Text(l, style: AppText.caption.copyWith(color: c.textMuted)),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _Agenda extends ConsumerWidget {
  const _Agenda({required this.items, required this.day, this.compact = false});
  final List<CalendarItem> items;
  final DateTime day;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    if (items.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 4 : 16),
        child: Text('Trống', style: AppText.body.copyWith(color: c.textMuted)),
      );
    }
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (final it in items)
            ListTile(
              dense: compact,
              leading: Icon(_kindIcon(it.kind), color: _kindColor(c, it.kind)),
              title: Text(
                it.title,
                style: AppText.bodyMedium.copyWith(
                  color: it.done ? c.textMuted : c.text,
                  decoration: it.done ? TextDecoration.lineThrough : null,
                ),
              ),
              subtitle: Text(
                [
                  switch (it) {
                    _ when !it.allDay => '${formatTime(it.start)}${it.end != null ? ' – ${formatTime(it.end!)}' : ''}',
                    _ when it.kind == CalendarItemKind.task => 'Trong ngày',
                    _ when it.kind == CalendarItemKind.bill => 'Đến hạn',
                    _ => 'Cả ngày',
                  },
                  if (it.amount != null) formatVnd(it.amount!),
                ].join(' · '),
                style: AppText.caption.copyWith(color: c.textMuted),
              ),
              onTap: () => openCalendarItem(context, ref, it),
            ),
        ],
      ),
    );
  }
}

/// Opens the source of a calendar item: event sheet, task, or bills.
Future<void> openCalendarItem(BuildContext context, WidgetRef ref, CalendarItem it) async {
  switch (it.kind) {
    case CalendarItemKind.task:
      context.push('/task/${it.id}');
    case CalendarItemKind.bill:
      context.push('/finance/recurring');
    case CalendarItemKind.event:
      final range = (dayOf(it.start), addDays(dayOf(it.start), 1));
      final e =
          (ref.read(eventsProvider(range)).value ?? const <CalendarEvent>[]).where((e) => e.id == it.id).firstOrNull ??
          CalendarEvent(id: it.id, title: it.title, start: it.start, end: it.end ?? it.start, allDay: it.allDay);
      await showEventSheet(context, event: e);
  }
}

// ------------------------------------------------------------- day timeline

class _DayTimeline extends ConsumerStatefulWidget {
  const _DayTimeline({required this.day, required this.items, required this.tasks});
  final DateTime day;
  final List<CalendarItem> items;
  final List<Task> tasks;

  @override
  ConsumerState<_DayTimeline> createState() => _DayTimelineState();
}

class _DayTimelineState extends ConsumerState<_DayTimeline> {
  static const hourHeight = 56.0;
  final _scroll = ScrollController(initialScrollOffset: 7 * hourHeight);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _drop(int taskId, int hour) =>
      ref.read(taskRepositoryProvider).setTimeBlock(taskId, DateTime(widget.day.year, widget.day.month, widget.day.day, hour));

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final allDay = widget.items.where((i) => i.allDay).toList();
    final timed = widget.items.where((i) => !i.allDay).toList();
    final cols = CalendarItems.columns(timed, widget.day);
    // Unscheduled: this day's untimed open tasks + Inbox (no due date).
    final tray = [
      ...widget.tasks.where((t) => !t.done && t.due != null && !t.hasTime && dayOf(t.due!) == widget.day),
      ...widget.tasks.where((t) => !t.done && t.due == null),
    ];
    final now = DateTime.now();
    // Hour labels grow with the text size; blocks start after them.
    final gutter = MediaQuery.textScalerOf(context).scale(40) + 8;

    return Column(
      children: [
        if (allDay.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final it in allDay.where((i) => i.kind != CalendarItemKind.task))
                  ActionChip(
                    avatar: Icon(_kindIcon(it.kind), size: 16, color: _kindColor(c, it.kind)),
                    label: Text(it.amount == null ? it.title : '${it.title} · ${formatVnd(it.amount!)}'),
                    onPressed: () => openCalendarItem(context, ref, it),
                  ),
              ],
            ),
          ),
        if (tray.isNotEmpty)
          Container(
            height: 48,
            margin: const EdgeInsets.only(bottom: 6),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                Center(
                  child: Text('Kéo vào giờ:  ', style: AppText.caption.copyWith(color: c.textMuted)),
                ),
                for (final t in tray)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: LongPressDraggable<int>(
                      data: t.id,
                      delay: const Duration(milliseconds: 150),
                      feedback: Material(
                        color: Colors.transparent,
                        child: _TaskChip(title: t.title, dragging: true),
                      ),
                      childWhenDragging: Opacity(opacity: 0.4, child: _TaskChip(title: t.title)),
                      child: Semantics(
                        hint: 'Nhấn giữ rồi kéo vào khung giờ',
                        child: _TaskChip(title: t.title, onTap: () => context.push('/task/${t.id}')),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.only(bottom: 96),
            child: SizedBox(
              height: 24 * hourHeight,
              child: LayoutBuilder(
                builder: (context, box) {
                  final width = box.maxWidth - gutter - 16;
                  return Stack(
                    children: [
                      // Hour rows (drop targets).
                      for (var h = 0; h < 24; h++)
                        Positioned(
                          top: h * hourHeight,
                          left: 0,
                          right: 0,
                          height: hourHeight,
                          child: DragTarget<int>(
                            onAcceptWithDetails: (d) => _drop(d.data, h),
                            builder: (context, candidates, _) => Container(
                              decoration: BoxDecoration(
                                color: candidates.isNotEmpty ? c.primarySoft : null,
                                border: Border(top: BorderSide(color: c.border, width: 0.5)),
                              ),
                              padding: const EdgeInsets.only(left: 8, top: 2),
                              alignment: Alignment.topLeft,
                              child: Text('${h.toString().padLeft(2, '0')}:00', style: AppText.caption.copyWith(color: c.textMuted)),
                            ),
                          ),
                        ),
                      // Now line.
                      if (dayOf(now) == widget.day)
                        Positioned(
                          top: (now.hour * 60 + now.minute) / 60 * hourHeight,
                          left: gutter - 4,
                          right: 0,
                          child: Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(color: c.danger, shape: BoxShape.circle),
                              ),
                              Expanded(child: Container(height: 1.5, color: c.danger)),
                            ],
                          ),
                        ),
                      for (final (i, it) in timed.indexed)
                        Builder(
                          builder: (context) {
                            final s = it.startMinuteOn(widget.day), e = it.endMinuteOn(widget.day);
                            final (col, n) = cols[i];
                            final w = width / n;
                            final block = _Block(item: it, height: ((e - s) / 60 * hourHeight).clamp(22.0, 24 * hourHeight));
                            return Positioned(
                              top: s / 60 * hourHeight + 1,
                              left: gutter + col * w,
                              width: w - 2,
                              height: ((e - s) / 60 * hourHeight - 2).clamp(20.0, 24 * hourHeight),
                              child: it.kind == CalendarItemKind.task
                                  ? LongPressDraggable<int>(
                                      data: it.id,
                                      feedback: Material(
                                        color: Colors.transparent,
                                        child: SizedBox(width: w - 2, child: block),
                                      ),
                                      childWhenDragging: Opacity(opacity: 0.3, child: block),
                                      child: block,
                                    )
                                  : block,
                            );
                          },
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Block extends ConsumerWidget {
  const _Block({required this.item, required this.height});
  final CalendarItem item;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final color = _kindColor(c, item.kind);
    return Material(
      color: color.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => openCalendarItem(context, ref, item),
        child: Container(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: color, width: 3)),
          ),
          padding: const EdgeInsets.fromLTRB(6, 2, 4, 2),
          // Short blocks show what fits and clip the rest.
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              maxHeight: double.infinity,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(_kindIcon(item.kind), size: 12, color: color),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.label.copyWith(color: c.text, decoration: item.done ? TextDecoration.lineThrough : null),
                        ),
                      ),
                    ],
                  ),
                  if (height > 40)
                    Text(
                      '${formatTime(item.start)} – ${formatTime(item.end ?? item.start)}',
                      maxLines: 1,
                      style: AppText.caption.copyWith(color: c.textMuted),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskChip extends StatelessWidget {
  const _TaskChip({required this.title, this.onTap, this.dragging = false});
  final String title;
  final VoidCallback? onTap;
  final bool dragging;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: dragging ? c.primary : c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: dragging ? c.primary : c.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.drag_indicator_rounded, size: 16, color: dragging ? c.onPrimary : c.textMuted),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.label.copyWith(color: dragging ? c.onPrimary : c.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- event sheet

Future<void> showEventSheet(BuildContext context, {CalendarEvent? event, DateTime? day}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _EventSheet(event: event, day: day ?? today()),
);

class _EventSheet extends ConsumerStatefulWidget {
  const _EventSheet({this.event, required this.day});
  final CalendarEvent? event;
  final DateTime day;

  @override
  ConsumerState<_EventSheet> createState() => _EventSheetState();
}

class _EventSheetState extends ConsumerState<_EventSheet> {
  late final _title = TextEditingController(text: widget.event?.title ?? '');
  late final _note = TextEditingController(text: widget.event?.note ?? '');
  late DateTime _date = dayOf(widget.event?.start ?? widget.day);
  late bool _allDay = widget.event?.allDay ?? false;
  late TimeOfDay _start = TimeOfDay.fromDateTime(widget.event?.start ?? DateTime(2000, 1, 1, DateTime.now().hour + 1));
  late TimeOfDay _end = TimeOfDay.fromDateTime(widget.event?.end ?? DateTime(2000, 1, 1, DateTime.now().hour + 2));

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  DateTime _at(TimeOfDay t) => DateTime(_date.year, _date.month, _date.day, t.hour, t.minute);

  Future<void> _save() async {
    final repo = ref.read(eventRepositoryProvider);
    final start = _allDay ? _date : _at(_start);
    var end = _allDay ? addDays(_date, 1) : _at(_end);
    if (!end.isAfter(start)) end = start.add(const Duration(hours: 1));
    final note = _note.text.trim().isEmpty ? null : _note.text.trim();
    if (widget.event == null) {
      await repo.add(title: _title.text, start: start, end: end, allDay: _allDay, note: note);
    } else {
      await repo.update(widget.event!.id, title: _title.text, start: start, end: end, allDay: _allDay, note: note);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Future<void> pickTime(bool start) async {
      final t = await showTimePicker(context: context, initialTime: start ? _start : _end);
      if (t != null) setState(() => start ? _start = t : _end = t);
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(widget.event == null ? 'Sự kiện mới' : 'Sửa sự kiện', style: AppText.title.copyWith(color: c.text)),
              ),
              if (widget.event != null)
                IconButton(
                  tooltip: 'Xoá',
                  onPressed: () async {
                    final fb = ActionFeedback.of(context);
                    final nav = Navigator.of(context);
                    final e = widget.event!;
                    if (!await fb.confirm(title: 'Xoá sự kiện?', message: '"${e.title}"', confirmLabel: 'Xoá', destructive: true)) return;
                    nav.pop();
                    await ref.read(eventRepositoryProvider).delete(e.id);
                    fb.done('Đã xoá sự kiện', detail: e.title, icon: Icons.delete_outline_rounded);
                  },
                  icon: Icon(Icons.delete_outline_rounded, color: c.danger),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            autofocus: widget.event == null,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(fillColor: c.surface, hintText: 'Tên sự kiện'),
          ),
          const SizedBox(height: 8),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  title: const Text('Ngày'),
                  trailing: Text(formatDayWithDate(_date), style: AppText.bodyMedium.copyWith(color: c.primary)),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) setState(() => _date = d);
                  },
                ),
                SwitchListTile(title: const Text('Cả ngày'), value: _allDay, onChanged: (v) => setState(() => _allDay = v)),
                if (!_allDay)
                  Row(
                    children: [
                      Expanded(
                        child: ListTile(
                          title: const Text('Bắt đầu'),
                          trailing: Text(_start.format(context), style: AppText.bodyMedium.copyWith(color: c.primary)),
                          onTap: () => pickTime(true),
                        ),
                      ),
                      Expanded(
                        child: ListTile(
                          title: const Text('Kết thúc'),
                          trailing: Text(_end.format(context), style: AppText.bodyMedium.copyWith(color: c.primary)),
                          onTap: () => pickTime(false),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            decoration: InputDecoration(fillColor: c.surface, hintText: 'Ghi chú'),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _title.text.trim().isEmpty ? null : _save, child: const Text('Lưu')),
        ],
      ),
    );
  }
}
