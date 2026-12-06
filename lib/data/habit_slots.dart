/// When during the day a habit is done, stored in `habits.day_slots`
/// (schema v10):
///
/// | Rule                     | Meaning                                         |
/// |--------------------------|-------------------------------------------------|
/// | `null`                   | once a day (single reminder: `reminder_minutes`)|
/// | `every:120:480-1320`     | every 2 h from 08:00 to 22:00 → 8 times         |
/// | `at:420,720,1260`        | at 07:00, 12:00 and 21:00                        |
///
/// A `:q` suffix turns the per-slot reminders off ("quiet").
/// Each slot counts as one time towards the daily target.
enum DaySlotsKind { once, every, at }

class DaySlots {
  const DaySlots._(this.kind, {this.intervalMinutes = 0, this.from = 0, this.to = 0, this.times = const [], this.remind = true});

  const DaySlots.once() : this._(DaySlotsKind.once);

  /// Every [intervalMinutes] from [from] to [to] (minutes after midnight, both
  /// inclusive when they land on a slot).
  const DaySlots.every(int intervalMinutes, int from, int to, {bool remind = true})
    : this._(DaySlotsKind.every, intervalMinutes: intervalMinutes, from: from, to: to, remind: remind);

  /// At the given times (minutes after midnight).
  const DaySlots.at(List<int> times, {bool remind = true}) : this._(DaySlotsKind.at, times: times, remind: remind);

  /// At most this many slots a day (also keeps notifications in budget).
  static const maxSlots = 24;
  static const minInterval = 15;

  final DaySlotsKind kind;
  final int intervalMinutes;
  final int from;
  final int to;
  final List<int> times;

  /// Notify at each slot.
  final bool remind;

  bool get isOnce => kind == DaySlotsKind.once;

  /// Slot times, sorted, at most [maxSlots]. Empty for [DaySlotsKind.once].
  List<int> get minutes {
    switch (kind) {
      case DaySlotsKind.once:
        return const [];
      case DaySlotsKind.every:
        if (intervalMinutes < minInterval || to < from) return [from];
        return [for (var m = from; m <= to && m < 24 * 60; m += intervalMinutes) m].take(maxSlots).toList();
      case DaySlotsKind.at:
        return (times.where((m) => m >= 0 && m < 24 * 60).toSet().toList()..sort()).take(maxSlots).toList();
    }
  }

  int get count => minutes.length;

  static DaySlots parse(String? rule) {
    if (rule == null || rule.isEmpty) return const DaySlots.once();
    var r = rule;
    var remind = true;
    if (r.endsWith(':q')) {
      remind = false;
      r = r.substring(0, r.length - 2);
    }
    if (r.startsWith('every:')) {
      final p = r.substring(6).split(':');
      if (p.length == 2) {
        final n = int.tryParse(p[0]);
        final range = p[1].split('-').map(int.tryParse).toList();
        if (n != null && n >= minInterval && range.length == 2 && range[0] != null && range[1] != null) {
          final s = DaySlots.every(n, range[0]!, range[1]!, remind: remind);
          if (s.count > 0) return s;
        }
      }
    }
    if (r.startsWith('at:')) {
      final t = r.substring(3).split(',').map(int.tryParse).whereType<int>().toList();
      final s = DaySlots.at(t, remind: remind);
      if (s.count > 0) return s;
    }
    return const DaySlots.once();
  }

  String? encode() {
    final q = remind ? '' : ':q';
    return switch (kind) {
      DaySlotsKind.once => null,
      DaySlotsKind.every => 'every:$intervalMinutes:$from-$to$q',
      DaySlotsKind.at => 'at:${minutes.join(',')}$q',
    };
  }

  static String hm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  /// "2 giờ", "30 phút", "1 giờ 30 phút".
  static String duration(int m) {
    final h = m ~/ 60, r = m % 60;
    if (h == 0) return '$r phút';
    return r == 0 ? '$h giờ' : '$h giờ $r phút';
  }

  /// Short label, e.g. "Mỗi 2 giờ, 08:00–22:00" or "07:00, 12:00, 21:00".
  String label() => switch (kind) {
    DaySlotsKind.once => 'Một lần',
    DaySlotsKind.every => 'Mỗi ${duration(intervalMinutes)}, ${hm(from)}–${hm(minutes.last)}',
    DaySlotsKind.at => count <= 4 ? minutes.map(hm).join(', ') : '$count mốc giờ, ${hm(minutes.first)}–${hm(minutes.last)}',
  };

  /// How many times should be done by slot [index] (0-based) for a daily
  /// [target], spreading the target evenly over the slots.
  int expectedBy(int index, int target) {
    final n = count;
    if (n == 0) return target;
    return ((index + 1) * target / n).ceil();
  }
}
