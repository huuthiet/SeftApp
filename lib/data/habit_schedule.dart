enum HabitScheduleKind { daily, weekdays, timesPerWeek, interval }

/// Unit of a custom "every N …" schedule.
enum IntervalUnit {
  day('d', 'ngày'),
  week('w', 'tuần'),
  month('m', 'tháng');

  const IntervalUnit(this.code, this.label);
  final String code;
  final String label;
}

/// When a habit is expected, stored in `habits.schedule`:
///
/// | Rule                     | Meaning                                        |
/// |--------------------------|------------------------------------------------|
/// | `null` / `daily`         | every day                                      |
/// | `weekdays:1,3,5`         | only on Mon, Wed, Fri (1 = Mon … 7)            |
/// | `weekly:3`               | any 3 days per week (streak in weeks)          |
/// | `every:2:d:2026-12-03`   | every 2 days from 3 Dec                        |
/// | `every:2:w:2026-12-03`   | every 2 weeks, on the start date's weekday     |
/// | `every:1:m:2026-12-03`   | monthly on the start date's day (clamped)      |
class HabitSchedule {
  const HabitSchedule._(this.kind, {this.days = const {}, this.times = 0, this.every = 1, this.unit = IntervalUnit.day, this.start});

  const HabitSchedule.daily() : this._(HabitScheduleKind.daily);
  const HabitSchedule.weekdays(Set<int> days) : this._(HabitScheduleKind.weekdays, days: days);
  const HabitSchedule.timesPerWeek(int times) : this._(HabitScheduleKind.timesPerWeek, times: times);

  /// Every [every] [unit]s counted from [start] (a local day).
  const HabitSchedule.interval(int every, IntervalUnit unit, DateTime start) : this._(HabitScheduleKind.interval, every: every, unit: unit, start: start);

  /// Longest custom interval offered in the editor.
  static const maxEvery = 99;

  final HabitScheduleKind kind;
  final Set<int> days;
  final int times;

  /// Interval schedules only.
  final int every;
  final IntervalUnit unit;
  final DateTime? start;

  bool get isWeekly => kind == HabitScheduleKind.timesPerWeek;
  bool get isInterval => kind == HabitScheduleKind.interval;

  static HabitSchedule parse(String? rule) {
    if (rule == null || rule.isEmpty || rule == 'daily') return const HabitSchedule.daily();
    if (rule.startsWith('weekdays:')) {
      final d = rule.substring(9).split(',').map(int.tryParse).whereType<int>().where((x) => x >= 1 && x <= 7).toSet();
      if (d.isEmpty || d.length == 7) return const HabitSchedule.daily();
      return HabitSchedule.weekdays(d);
    }
    if (rule.startsWith('weekly:')) {
      final n = int.tryParse(rule.substring(7));
      if (n != null && n >= 1 && n <= 6) return HabitSchedule.timesPerWeek(n);
      if (n != null && n >= 7) return const HabitSchedule.daily();
    }
    if (rule.startsWith('every:')) {
      final p = rule.substring(6).split(':');
      if (p.length == 3) {
        final n = int.tryParse(p[0]);
        final unit = IntervalUnit.values.where((u) => u.code == p[1]).firstOrNull;
        final start = DateTime.tryParse(p[2]);
        if (n != null && n >= 1 && n <= maxEvery && unit != null && start != null) {
          if (n == 1 && unit == IntervalUnit.day) return const HabitSchedule.daily();
          return HabitSchedule.interval(n, unit, DateTime(start.year, start.month, start.day));
        }
      }
    }
    return const HabitSchedule.daily();
  }

  /// `null` for daily (the DB default).
  String? encode() => switch (kind) {
    HabitScheduleKind.daily => null,
    HabitScheduleKind.weekdays => 'weekdays:${(days.toList()..sort()).join(',')}',
    HabitScheduleKind.timesPerWeek => 'weekly:$times',
    HabitScheduleKind.interval => every == 1 && unit == IntervalUnit.day ? null : 'every:$every:${unit.code}:${_iso(start!)}',
  };

  static String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static const _short = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  String label() => switch (kind) {
    HabitScheduleKind.daily => 'Hằng ngày',
    HabitScheduleKind.timesPerWeek => '$times lần/tuần',
    HabitScheduleKind.weekdays =>
      (days.length == 5 && days.containsAll({1, 2, 3, 4, 5})) ? 'Ngày thường (T2–T6)' : (days.toList()..sort()).map((d) => _short[d - 1]).join(', '),
    HabitScheduleKind.interval => switch (unit) {
      IntervalUnit.day => 'Mỗi $every ngày',
      IntervalUnit.week => '${every == 1 ? 'Hằng tuần' : 'Mỗi $every tuần'} (${_short[start!.weekday - 1]})',
      IntervalUnit.month => '${every == 1 ? 'Hằng tháng' : 'Mỗi $every tháng'} (ngày ${start!.day})',
    },
  };

  /// Whether the habit is expected on [day]. For "N times per week" no
  /// single day is required, so this is false (days are optional).
  bool isScheduled(DateTime day) => switch (kind) {
    HabitScheduleKind.daily => true,
    HabitScheduleKind.weekdays => days.contains(day.weekday),
    HabitScheduleKind.timesPerWeek => false,
    HabitScheduleKind.interval => _onInterval(day),
  };

  bool _onInterval(DateTime day) {
    final s = start!;
    final d = DateTime(day.year, day.month, day.day);
    if (d.isBefore(s)) return false;
    switch (unit) {
      case IntervalUnit.day:
        return _daysBetween(s, d) % every == 0;
      case IntervalUnit.week:
        final diff = _daysBetween(s, d);
        return diff % 7 == 0 && (diff ~/ 7) % every == 0;
      case IntervalUnit.month:
        final months = (d.year - s.year) * 12 + d.month - s.month;
        if (months % every != 0) return false;
        final lastDay = DateTime(d.year, d.month + 1, 0).day;
        return d.day == (s.day > lastDay ? lastDay : s.day);
    }
  }

  /// Calendar days from [a] to [b] (DST-safe).
  static int _daysBetween(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

  /// First scheduled day on or after [from] (interval schedules; others: null
  /// when not a fixed-day schedule). Looks at most ~3 years ahead.
  DateTime? nextOn(DateTime from) {
    if (kind == HabitScheduleKind.timesPerWeek) return null;
    var d = DateTime(from.year, from.month, from.day);
    for (var i = 0; i < 366 * 3; i++) {
      if (isScheduled(d)) return d;
      d = DateTime(d.year, d.month, d.day + 1);
    }
    return null;
  }

  /// Whether the habit should appear in today's list.
  bool showOn(DateTime day) => switch (kind) {
    HabitScheduleKind.weekdays || HabitScheduleKind.interval => isScheduled(day),
    _ => true,
  };
}
