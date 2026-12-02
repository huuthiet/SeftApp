import 'package:drift/drift.dart';

import '../../core/utils/dates.dart';
import '../db/database.dart';
import '../models.dart';

class TaskRepository {
  TaskRepository(this._db);
  final AppDatabase _db;

  $TasksTable get _t => _db.tasks;

  Stream<List<Task>> watchAll() {
    final q = _db.select(_t)
      ..orderBy([
        (t) => OrderingTerm(expression: t.due, nulls: NullsOrder.last),
        (t) => OrderingTerm(expression: t.id),
      ]);
    return q.watch().map((rows) => rows.map(_toTask).toList());
  }

  Future<Task?> byId(int id) async {
    final row = await (_db.select(_t)..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _toTask(row);
  }

  Future<int> add({
    required String title,
    String? note,
    DateTime? due,
    bool hasTime = false,
    List<String> tags = const [],
    Priority priority = Priority.none,
    Measure? measure,
    String? recurrence,
  }) {
    return _db.into(_t).insert(TasksCompanion.insert(
          title: title,
          note: Value(note),
          due: Value(due),
          hasTime: Value(hasTime),
          tags: Value(tags),
          priority: Value(priorityToInt(priority)),
          measureCurrent: Value(measure?.current),
          measureTarget: Value(measure?.target),
          measureUnit: Value(measure?.unit),
          recurrence: Value(recurrence),
        ));
  }

  Future<void> toggleDone(int id) async {
    final row = await (_db.select(_t)..where((t) => t.id.equals(id))).getSingle();
    await _write(id, TasksCompanion(completedAt: Value(row.completedAt == null ? DateTime.now() : null)));
  }

  /// +/- on a measured task ("8/20 trang"), clamped to [0, target].
  Future<void> step(int id, int delta) async {
    final row = await (_db.select(_t)..where((t) => t.id.equals(id))).getSingle();
    final target = row.measureTarget;
    if (target == null) return;
    final next = ((row.measureCurrent ?? 0) + delta).clamp(0, target);
    await _write(id, TasksCompanion(measureCurrent: Value(next)));
  }

  /// Moves the task [days] days later, counting from today if it is overdue.
  /// Keeps the time of day and increments `postponedCount`.
  Future<void> snooze(int id, {int days = 1}) async {
    final row = await (_db.select(_t)..where((t) => t.id.equals(id))).getSingle();
    final now = DateTime.now();
    final due = row.due ?? now;
    final base = due.isBefore(today()) ? DateTime(now.year, now.month, now.day, due.hour, due.minute) : due;
    await _write(
      id,
      TasksCompanion(due: Value(addDays(base, days)), postponedCount: Value(row.postponedCount + 1)),
    );
  }

  Future<void> delete(int id) => (_db.delete(_t)..where((t) => t.id.equals(id))).go();

  Future<void> _write(int id, TasksCompanion c) => (_db.update(_t)..where((t) => t.id.equals(id))).write(c);

  static Task _toTask(TaskRow r) => Task(
        id: r.id,
        title: r.title,
        note: r.note,
        due: r.due,
        hasTime: r.hasTime,
        tags: r.tags,
        priority: priorityFromInt(r.priority),
        completedAt: r.completedAt,
        postponedCount: r.postponedCount,
        measure: r.measureTarget == null
            ? null
            : Measure(current: r.measureCurrent ?? 0, target: r.measureTarget!, unit: r.measureUnit ?? ''),
        recurrence: r.recurrence,
      );
}
