import '../core/utils/dates.dart';

enum RecurrenceKind { daily, weekly, monthly, yearly, everyNDays }

/// Task recurrence rule, stored as a string in `tasks.recurrence`:
///
/// | Rule            | Meaning                          |
/// |-----------------|----------------------------------|
/// | `daily`         | every day                        |
/// | `weekly:1,3,5`  | on Mon, Wed, Fri (1 = Mon … 7 = Sun) |
/// | `monthly`       | same day every month             |
/// | `yearly`        | same date every year             |
/// | `every:3`       | every 3 days                     |
class Recurrence {
  const Recurrence._(this.kind, {this.weekdays = const {}, this.interval = 1});

  const Recurrence.daily() : this._(RecurrenceKind.daily);
  const Recurrence.weekly(Set<int> weekdays) : this._(RecurrenceKind.weekly, weekdays: weekdays);
  const Recurrence.monthly() : this._(RecurrenceKind.monthly);
  const Recurrence.yearly() : this._(RecurrenceKind.yearly);
  const Recurrence.everyNDays(int n) : this._(RecurrenceKind.everyNDays, interval: n);

  static const workdays = Recurrence.weekly({1, 2, 3, 4, 5});

  final RecurrenceKind kind;
  final Set<int> weekdays;
  final int interval;

  static Recurrence? parse(String? rule) {
    if (rule == null || rule.isEmpty) return null;
    if (rule == 'daily') return const Recurrence.daily();
    if (rule == 'monthly') return const Recurrence.monthly();
    if (rule == 'yearly') return const Recurrence.yearly();
    if (rule.startsWith('weekly:')) {
      final days = rule.substring(7).split(',').map(int.tryParse).whereType<int>().where((d) => d >= 1 && d <= 7).toSet();
      return days.isEmpty ? null : Recurrence.weekly(days);
    }
    if (rule.startsWith('every:')) {
      final n = int.tryParse(rule.substring(6));
      return n == null || n < 1 ? null : Recurrence.everyNDays(n);
    }
    return null;
  }

  String encode() => switch (kind) {
        RecurrenceKind.daily => 'daily',
        RecurrenceKind.monthly => 'monthly',
        RecurrenceKind.yearly => 'yearly',
        RecurrenceKind.weekly => 'weekly:${(weekdays.toList()..sort()).join(',')}',
        RecurrenceKind.everyNDays => 'every:$interval',
      };

  static const _dayShort = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  /// Vietnamese label, e.g. "Hằng ngày", "T2, T4, T6", "Hằng tháng".
  String label() => switch (kind) {
        RecurrenceKind.daily => 'Hằng ngày',
        RecurrenceKind.monthly => 'Hằng tháng',
        RecurrenceKind.yearly => 'Hằng năm',
        RecurrenceKind.everyNDays => 'Mỗi $interval ngày',
        RecurrenceKind.weekly => weekdays.length == 7
            ? 'Hằng ngày'
            : _sameSet(weekdays, {1, 2, 3, 4, 5})
                ? 'Ngày thường (T2–T6)'
                : weekdays.length == 1
                    ? 'Hằng tuần (${_dayShort[weekdays.first - 1]})'
                    : (weekdays.toList()..sort()).map((d) => _dayShort[d - 1]).join(', '),
      };

  /// Next due date after completing an occurrence due on [due].
  ///
  /// The result is strictly after both the current due day and today, so a
  /// task completed late doesn't produce an occurrence that is already
  /// overdue. Time of day is preserved; monthly/yearly keep the original day
  /// of month (clamped for short months).
  DateTime next(DateTime due, DateTime now) {
    final dueDay = dayOf(due);
    final base = dueDay.isAfter(dayOf(now)) ? dueDay : dayOf(now);
    DateTime day;
    switch (kind) {
      case RecurrenceKind.daily:
        day = addDays(base, 1);
      case RecurrenceKind.everyNDays:
        day = dueDay;
        while (!day.isAfter(base)) {
          day = addDays(day, interval);
        }
      case RecurrenceKind.weekly:
        day = addDays(base, 1);
        for (var i = 0; i < 7 && !weekdays.contains(day.weekday); i++) {
          day = addDays(day, 1);
        }
      case RecurrenceKind.monthly:
      case RecurrenceKind.yearly:
        final step = kind == RecurrenceKind.monthly ? 1 : 12;
        var k = 1;
        day = addMonths(dueDay, step);
        while (!day.isAfter(base)) {
          k++;
          day = addMonths(dueDay, step * k);
        }
    }
    return DateTime(day.year, day.month, day.day, due.hour, due.minute);
  }

  static bool _sameSet(Set<int> a, Set<int> b) => a.length == b.length && a.containsAll(b);
}
