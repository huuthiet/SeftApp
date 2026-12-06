import 'package:drift/drift.dart';

import '../../core/utils/dates.dart';
import '../../core/utils/text.dart';
import '../db/database.dart';
import '../habit_stats.dart';
import '../icon_registry.dart';
import '../models.dart';

class HabitRepository {
  HabitRepository(this._db);
  final AppDatabase _db;

  /// How far back logs are loaded (enough for best-streak & heatmap).
  static const historyDays = 400;

  $HabitsTable get _h => _db.habits;
  $HabitLogsTable get _l => _db.habitLogs;

  // ------------------------------------------------------------------ reads

  /// All habits incl. paused & archived (filter with `Habit.active`).
  Stream<List<Habit>> watchAll() {
    final from = addDays(today(), -historyDays);
    final q = _db.select(_h).join([
      leftOuterJoin(_l, _l.habitId.equalsExp(_h.id) & _l.day.isBiggerOrEqualValue(from)),
    ])
      ..orderBy([OrderingTerm.asc(_h.sortOrder), OrderingTerm.asc(_h.id)]);

    return q.watch().map((rows) {
      final habits = <int, HabitRow>{};
      final logs = <int, Map<DateTime, HabitLogEntry>>{};
      for (final r in rows) {
        final habit = r.readTable(_h);
        habits[habit.id] = habit;
        final map = logs.putIfAbsent(habit.id, () => {});
        final log = r.readTableOrNull(_l);
        if (log != null) {
          final d = dayOf(log.day);
          map[d] = HabitLogEntry(day: d, value: log.value, skipped: log.skipped, note: log.note);
        }
      }
      final now = DateTime.now();
      return [for (final row in habits.values) toHabit(row, logs[row.id]!, now)];
    });
  }

  // ----------------------------------------------------------------- create

  Future<int> add({
    required String name,
    String iconKey = 'check',
    int target = 1,
    String unit = '',
    HabitSchedule schedule = const HabitSchedule.daily(),
    int? reminderMinutes,
    DaySlots slots = const DaySlots.once(),
  }) async {
    final maxOrder = _h.sortOrder.max();
    final row = await (_db.selectOnly(_h)..addColumns([maxOrder])).getSingle();
    return _db.into(_h).insert(HabitsCompanion.insert(
          name: name,
          iconKey: Value(iconKey),
          target: Value(target < 1 ? 1 : target),
          unit: Value(unit),
          schedule: Value(schedule.encode()),
          reminderMinutes: Value(reminderMinutes),
          daySlots: Value(slots.encode()),
          sortOrder: Value((row.read(maxOrder) ?? -1) + 1),
        ));
  }

  Future<void> update(
    int id, {
    required String name,
    required String iconKey,
    required int target,
    required String unit,
    required HabitSchedule schedule,
    int? reminderMinutes,
    DaySlots slots = const DaySlots.once(),
  }) =>
      (_db.update(_h)..where((x) => x.id.equals(id))).write(HabitsCompanion(
        name: Value(name),
        iconKey: Value(iconKey),
        target: Value(target < 1 ? 1 : target),
        unit: Value(unit),
        schedule: Value(schedule.encode()),
        reminderMinutes: Value(reminderMinutes),
        daySlots: Value(slots.encode()),
      ));

  // ------------------------------------------------------------------- logs

  /// Sets the value for [day]. A value of 0 removes the log.
  Future<void> setValue(int habitId, DateTime day, int value) => _db.transaction(() async {
        final d = dayOf(day);
        await _deleteLog(habitId, d);
        if (value > 0) {
          await _db.into(_l).insert(HabitLogsCompanion.insert(habitId: habitId, day: d, value: Value(value)));
        }
      });

  /// Adds [delta] to the value of [day] (clamped at 0). Replaces a skip.
  Future<void> increment(int habitId, DateTime day, int delta) async {
    final log = await _log(habitId, dayOf(day));
    final current = log == null || log.skipped ? 0 : log.value;
    final next = current + delta;
    await setValue(habitId, day, next < 0 ? 0 : next);
  }

  /// Tap on the check button: completes [day] (default today) or clears it.
  Future<void> toggle(int habitId, {DateTime? day}) async {
    final d = dayOf(day ?? DateTime.now());
    final habit = await _habit(habitId);
    final log = await _log(habitId, d);
    final done = log != null && !log.skipped && log.value >= habit.target;
    await setValue(habitId, d, done ? 0 : habit.target);
  }

  /// Marks [day] as skipped (keeps the streak). [note] is the reason.
  Future<void> skip(int habitId, DateTime day, {String? note}) => _db.transaction(() async {
        final d = dayOf(day);
        await _deleteLog(habitId, d);
        await _db.into(_l).insert(
              HabitLogsCompanion.insert(
                habitId: habitId,
                day: d,
                skipped: const Value(true),
                note: Value(note == null || note.trim().isEmpty ? null : note.trim()),
              ),
            );
      });

  /// Removes any log for [day].
  Future<void> clearDay(int habitId, DateTime day) => _deleteLog(habitId, dayOf(day));

  // -------------------------------------------------------------- lifecycle

  Future<void> pause(int id) =>
      (_db.update(_h)..where((x) => x.id.equals(id))).write(HabitsCompanion(pausedAt: Value(DateTime.now())));

  /// Resumes a paused habit. Days from the pause until yesterday without a
  /// log are filled as skipped ("tạm dừng") so the streak is kept.
  Future<void> resume(int id, {DateTime? now}) => _db.transaction(() async {
        final h = await _habit(id);
        final pausedAt = h.pausedAt;
        if (pausedAt == null) return;
        final t = dayOf(now ?? DateTime.now());
        var d = dayOf(pausedAt);
        final earliest = addDays(t, -historyDays);
        if (d.isBefore(earliest)) d = earliest;
        final existing = {
          for (final l in await (_db.select(_l)..where((x) => x.habitId.equals(id) & x.day.isBiggerOrEqualValue(d))).get())
            dayOf(l.day),
        };
        await _db.batch((b) {
          for (; d.isBefore(t); d = addDays(d, 1)) {
            if (existing.contains(d)) continue;
            b.insert(_l, HabitLogsCompanion.insert(habitId: id, day: d, skipped: const Value(true), note: const Value('tạm dừng')));
          }
        });
        await (_db.update(_h)..where((x) => x.id.equals(id))).write(const HabitsCompanion(pausedAt: Value(null)));
      });

  Future<void> setArchived(int id, bool archived) =>
      (_db.update(_h)..where((x) => x.id.equals(id))).write(HabitsCompanion(archived: Value(archived)));

  /// Deletes the habit and all its logs.
  Future<void> delete(int id) => (_db.delete(_h)..where((x) => x.id.equals(id))).go();

  // ----------------------------------------------------------------- lookup

  /// Finds an active habit by name, accent-insensitive ("doc sach" finds
  /// "Đọc sách"): exact match first, then contains either way.
  Future<int?> findByName(String query) async {
    final q = foldVi(query.trim());
    if (q.isEmpty) return null;
    final rows = await (_db.select(_h)..where((x) => x.archived.equals(false) & x.pausedAt.isNull())).get();
    return rows.where((r) => foldVi(r.name) == q).firstOrNull?.id ??
        rows.where((r) => foldVi(r.name).contains(q) || q.contains(foldVi(r.name))).firstOrNull?.id;
  }

  // ---------------------------------------------------------------- helpers

  Future<HabitRow> _habit(int id) => (_db.select(_h)..where((x) => x.id.equals(id))).getSingle();

  Future<HabitLogRow?> _log(int habitId, DateTime d) =>
      (_db.select(_l)..where((x) => x.habitId.equals(habitId) & x.day.equals(d))).getSingleOrNull();

  Future<void> _deleteLog(int habitId, DateTime d) =>
      (_db.delete(_l)..where((x) => x.habitId.equals(habitId) & x.day.equals(d))).go();

  static Habit toHabit(HabitRow r, Map<DateTime, HabitLogEntry> logs, DateTime now) {
    final schedule = HabitSchedule.parse(r.schedule);
    final week = HabitStats.week(logs, r.target, r.createdAt, now, schedule: schedule);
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
      schedule: schedule,
      pausedAt: r.pausedAt,
      archived: r.archived,
      reminderMinutes: r.reminderMinutes,
      slots: DaySlots.parse(r.daySlots),
      logs: logs,
      value: todayLog == null || todayLog.skipped ? 0 : todayLog.value,
      streak: HabitStats.currentStreak(logs, r.target, r.createdAt, now, schedule: schedule),
      bestStreak: HabitStats.bestStreak(logs, r.target, r.createdAt, now, schedule: schedule),
      week: week,
      weekDone: HabitStats.doneInWeek(logs, r.target, monday),
      rate: HabitStats.rate(logs, r.target, r.createdAt, now, days: 30, schedule: schedule),
      totalDone: HabitStats.totalDone(logs, r.target),
      skipNote: skipNote,
    );
  }
}
