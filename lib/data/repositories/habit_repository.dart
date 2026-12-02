import 'package:drift/drift.dart';

import '../../core/utils/dates.dart';
import '../db/database.dart';
import '../habit_stats.dart';
import '../icon_registry.dart';
import '../models.dart';

class HabitRepository {
  HabitRepository(this._db);
  final AppDatabase _db;

  /// How far back logs are loaded (enough for best-streak & heatmap).
  static const historyDays = 400;

  Stream<List<Habit>> watchAll() {
    final h = _db.habits, l = _db.habitLogs;
    final from = addDays(today(), -historyDays);
    final q = _db.select(h).join([
      leftOuterJoin(l, l.habitId.equalsExp(h.id) & l.day.isBiggerOrEqualValue(from)),
    ])
      ..where(h.archived.equals(false))
      ..orderBy([OrderingTerm.asc(h.sortOrder), OrderingTerm.asc(h.id)]);

    return q.watch().map((rows) {
      final habits = <int, HabitRow>{};
      final logs = <int, Map<DateTime, HabitLogEntry>>{};
      for (final r in rows) {
        final habit = r.readTable(h);
        habits[habit.id] = habit;
        final map = logs.putIfAbsent(habit.id, () => {});
        final log = r.readTableOrNull(l);
        if (log != null) {
          final d = dayOf(log.day);
          map[d] = HabitLogEntry(day: d, value: log.value, skipped: log.skipped, note: log.note);
        }
      }
      final now = DateTime.now();
      return [for (final row in habits.values) _toHabit(row, logs[row.id]!, now)];
    });
  }

  Future<int> add({required String name, String iconKey = 'check', int target = 1, String unit = ''}) async {
    final maxOrder = _db.habits.sortOrder.max();
    final row = await (_db.selectOnly(_db.habits)..addColumns([maxOrder])).getSingle();
    return _db.into(_db.habits).insert(HabitsCompanion.insert(
          name: name,
          iconKey: Value(iconKey),
          target: Value(target),
          unit: Value(unit),
          sortOrder: Value((row.read(maxOrder) ?? -1) + 1),
        ));
  }

  /// Sets the value for [day]. A value of 0 removes the log.
  Future<void> setValue(int habitId, DateTime day, int value) => _db.transaction(() async {
        final d = dayOf(day);
        await _deleteLog(habitId, d);
        if (value > 0) {
          await _db.into(_db.habitLogs).insert(HabitLogsCompanion.insert(habitId: habitId, day: d, value: Value(value)));
        }
      });

  /// Tap on the check button: completes [day] (default today) or clears it.
  Future<void> toggle(int habitId, {DateTime? day}) async {
    final d = dayOf(day ?? DateTime.now());
    final habit = await (_db.select(_db.habits)..where((x) => x.id.equals(habitId))).getSingle();
    final log = await (_db.select(_db.habitLogs)..where((x) => x.habitId.equals(habitId) & x.day.equals(d))).getSingleOrNull();
    final done = log != null && !log.skipped && log.value >= habit.target;
    await setValue(habitId, d, done ? 0 : habit.target);
  }

  /// Marks [day] as skipped (keeps the streak). [note] is the reason.
  Future<void> skip(int habitId, DateTime day, {String? note}) => _db.transaction(() async {
        final d = dayOf(day);
        await _deleteLog(habitId, d);
        await _db.into(_db.habitLogs).insert(
              HabitLogsCompanion.insert(habitId: habitId, day: d, skipped: const Value(true), note: Value(note)),
            );
      });

  /// Finds an active habit whose name contains [query] (case-insensitive).
  Future<int?> findByName(String query) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return null;
    final rows = await (_db.select(_db.habits)..where((x) => x.archived.equals(false))).get();
    for (final r in rows) {
      if (r.name.toLowerCase().contains(q) || q.contains(r.name.toLowerCase())) return r.id;
    }
    return null;
  }

  Future<void> _deleteLog(int habitId, DateTime d) =>
      (_db.delete(_db.habitLogs)..where((x) => x.habitId.equals(habitId) & x.day.equals(d))).go();

  static Habit _toHabit(HabitRow r, Map<DateTime, HabitLogEntry> logs, DateTime now) {
    final week = HabitStats.week(logs, r.target, r.createdAt, now);
    final monday = startOfWeek(now);
    String? skipNote;
    for (var i = 0; i < 7; i++) {
      final e = logs[addDays(monday, i)];
      if (e != null && e.skipped) {
        skipNote = 'bỏ qua ${const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'][i]}${e.note != null ? ' (${e.note})' : ''}';
      }
    }
    final todayLog = logs[dayOf(now)];
    return Habit(
      id: r.id,
      name: r.name,
      iconKey: r.iconKey,
      icon: IconRegistry.of(r.iconKey),
      target: r.target,
      unit: r.unit,
      createdAt: r.createdAt,
      logs: logs,
      value: todayLog == null || todayLog.skipped ? 0 : todayLog.value,
      streak: HabitStats.currentStreak(logs, r.target, r.createdAt, now),
      bestStreak: HabitStats.bestStreak(logs, r.target, r.createdAt, now),
      week: week,
      skipNote: skipNote,
    );
  }
}
