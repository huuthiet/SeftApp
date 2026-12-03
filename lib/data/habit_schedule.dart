enum HabitScheduleKind { daily, weekdays, timesPerWeek }

/// When a habit is expected, stored in `habits.schedule`:
///
/// | Rule              | Meaning                               |
/// |-------------------|---------------------------------------|
/// | `null` / `daily`  | every day                             |
/// | `weekdays:1,3,5`  | only on Mon, Wed, Fri (1 = Mon … 7)   |
/// | `weekly:3`        | any 3 days per week (streak in weeks) |
class HabitSchedule {
  const HabitSchedule._(this.kind, {this.days = const {}, this.times = 0});

  const HabitSchedule.daily() : this._(HabitScheduleKind.daily);
  const HabitSchedule.weekdays(Set<int> days) : this._(HabitScheduleKind.weekdays, days: days);
  const HabitSchedule.timesPerWeek(int times) : this._(HabitScheduleKind.timesPerWeek, times: times);

  final HabitScheduleKind kind;
  final Set<int> days;
  final int times;

  bool get isWeekly => kind == HabitScheduleKind.timesPerWeek;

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
    return const HabitSchedule.daily();
  }

  /// `null` for daily (the DB default).
  String? encode() => switch (kind) {
        HabitScheduleKind.daily => null,
        HabitScheduleKind.weekdays => 'weekdays:${(days.toList()..sort()).join(',')}',
        HabitScheduleKind.timesPerWeek => 'weekly:$times',
      };

  static const _short = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  String label() => switch (kind) {
        HabitScheduleKind.daily => 'Hằng ngày',
        HabitScheduleKind.timesPerWeek => '$times lần/tuần',
        HabitScheduleKind.weekdays => (days.length == 5 && days.containsAll({1, 2, 3, 4, 5}))
            ? 'Ngày thường (T2–T6)'
            : (days.toList()..sort()).map((d) => _short[d - 1]).join(', '),
      };

  /// Whether the habit is expected on [day]. For "N times per week" no
  /// single day is required, so this is false (days are optional).
  bool isScheduled(DateTime day) => switch (kind) {
        HabitScheduleKind.daily => true,
        HabitScheduleKind.weekdays => days.contains(day.weekday),
        HabitScheduleKind.timesPerWeek => false,
      };

  /// Whether the habit should appear in today's list.
  bool showOn(DateTime day) => kind != HabitScheduleKind.weekdays || days.contains(day.weekday);
}
