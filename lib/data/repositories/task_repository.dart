import 'package:drift/drift.dart';

import '../../core/utils/dates.dart';
import '../db/database.dart';
import '../models.dart';
import '../recurrence.dart';

/// A deleted task and its subtasks, kept so the deletion can be undone.
class DeletedTask {
  const DeletedTask(this.task, this.subtasks);
  final TaskRow task;
  final List<TaskRow> subtasks;
}

/// Result of completing a task. For recurring tasks [nextId] is the newly
/// created next occurrence, [nextDue] its due date.
class CompletionResult {
  const CompletionResult({this.nextId, this.nextDue});
  final int? nextId;
  final DateTime? nextDue;
}

class TaskRepository {
  TaskRepository(this._db);
  final AppDatabase _db;

  $TasksTable get _t => _db.tasks;

  // ------------------------------------------------------------------ reads

  /// Top-level tasks with their subtasks attached. Cancelled tasks are left
  /// out (see [watchCancelled]).
  Stream<List<Task>> watchAll() => _watchTopLevel(cancelled: false);

  /// Cancelled top-level tasks, most recently cancelled first.
  Stream<List<Task>> watchCancelled() => _watchTopLevel(cancelled: true).map(
        (list) => list..sort((a, b) => b.cancelledAt!.compareTo(a.cancelledAt!)),
      );

  Stream<List<Task>> _watchTopLevel({required bool cancelled}) {
    final q = _db.select(_t)
      ..orderBy([
        (t) => OrderingTerm(expression: t.due, nulls: NullsOrder.last),
        (t) => OrderingTerm(expression: t.id),
      ]);
    return q.watch().map((rows) {
      final children = <int, List<Task>>{};
      for (final r in rows.where((r) => r.parentId != null)) {
        children.putIfAbsent(r.parentId!, () => []).add(_toTask(r));
      }
      for (final list in children.values) {
        list.sort((a, b) => a.id.compareTo(b.id));
      }
      return [
        for (final r in rows)
          if (r.parentId == null && (r.cancelledAt != null) == cancelled)
            _toTask(r, subtasks: children[r.id] ?? const []),
      ];
    });
  }

  Future<Task?> byId(int id) async {
    final row = await _row(id);
    if (row == null) return null;
    final subs = await (_db.select(_t)
          ..where((t) => t.parentId.equals(id))
          ..orderBy([(t) => OrderingTerm(expression: t.id)]))
        .get();
    return _toTask(row, subtasks: subs.map(_toTask).toList());
  }

  // ----------------------------------------------------------------- create

  Future<int> add({
    required String title,
    String? note,
    DateTime? due,
    bool hasTime = false,
    List<String> tags = const [],
    Priority priority = Priority.none,
    Measure? measure,
    String? recurrence,
    int? parentId,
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
          parentId: Value(parentId),
        ));
  }

  Future<int> addSubtask(int parentId, String title) => add(title: title, parentId: parentId);

  // ----------------------------------------------------------------- update

  Future<void> rename(int id, String title) => _write(id, TasksCompanion(title: Value(title)));

  Future<void> setNote(int id, String? note) =>
      _write(id, TasksCompanion(note: Value(note == null || note.trim().isEmpty ? null : note)));

  /// Sets or clears the due date. Without [hasTime] only the date is kept.
  Future<void> setDue(int id, DateTime? due, {bool hasTime = false}) => _write(
        id,
        TasksCompanion(
          due: Value(due == null ? null : (hasTime ? due : dayOf(due))),
          hasTime: Value(due != null && hasTime),
        ),
      );

  /// Places the task in a calendar time block.
  Future<void> setTimeBlock(int id, DateTime start, {int? minutes}) =>
      _write(id, TasksCompanion(due: Value(start), hasTime: const Value(true), durationMinutes: Value(minutes)));

  Future<void> setPriority(int id, Priority p) => _write(id, TasksCompanion(priority: Value(priorityToInt(p))));

  Future<void> setTags(int id, List<String> tags) => _write(id, TasksCompanion(tags: Value(tags)));

  Future<void> setRecurrence(int id, Recurrence? r) => _write(id, TasksCompanion(recurrence: Value(r?.encode())));

  /// +/- on a measured task ("8/20 trang"), clamped to [0, target].
  Future<void> step(int id, int delta) async {
    final row = await _row(id);
    final target = row?.measureTarget;
    if (row == null || target == null) return;
    final next = ((row.measureCurrent ?? 0) + delta).clamp(0, target);
    await _write(id, TasksCompanion(measureCurrent: Value(next)));
  }

  // ------------------------------------------------------------- complete

  /// Completes or un-completes a task.
  ///
  /// Completing a recurring task creates its next occurrence (with fresh
  /// subtasks and measure progress reset) and moves the rule onto it, so the
  /// completed one stays in history. Use [undoComplete] to revert.
  Future<CompletionResult> toggleDone(int id) => _db.transaction(() async {
        final row = await _row(id);
        if (row == null) return const CompletionResult();
        if (row.completedAt != null) {
          await _write(id, const TasksCompanion(completedAt: Value(null)));
          return const CompletionResult();
        }
        await _write(id, TasksCompanion(completedAt: Value(DateTime.now())));

        final rule = Recurrence.parse(row.recurrence);
        if (rule == null || row.parentId != null) return const CompletionResult();

        final nextDue = rule.next(row.due ?? DateTime.now(), DateTime.now());
        final nextId = await _db.into(_t).insert(TasksCompanion.insert(
              title: row.title,
              note: Value(row.note),
              due: Value(row.hasTime ? nextDue : dayOf(nextDue)),
              hasTime: Value(row.hasTime),
              tags: Value(row.tags),
              priority: Value(row.priority),
              measureCurrent: Value(row.measureTarget == null ? null : 0),
              measureTarget: Value(row.measureTarget),
              measureUnit: Value(row.measureUnit),
              recurrence: Value(row.recurrence),
            ));
        final subs = await (_db.select(_t)..where((t) => t.parentId.equals(id))).get();
        for (final s in subs) {
          await _db.into(_t).insert(TasksCompanion.insert(title: s.title, parentId: Value(nextId)));
        }
        await _write(id, const TasksCompanion(recurrence: Value(null)));
        return CompletionResult(nextId: nextId, nextDue: nextDue);
      });

  /// Reverts [toggleDone] of a recurring task: deletes the spawned occurrence
  /// and restores the rule on the original.
  Future<void> undoComplete(int id, CompletionResult result) => _db.transaction(() async {
        String? rule;
        if (result.nextId != null) {
          rule = (await _row(result.nextId!))?.recurrence;
          await (_db.delete(_t)..where((t) => t.id.equals(result.nextId!))).go();
        }
        await _write(
          id,
          TasksCompanion(completedAt: const Value(null), recurrence: rule == null ? const Value.absent() : Value(rule)),
        );
      });

  /// Completes several tasks at once (multi-select). Already-done ones are
  /// skipped. Returns the results in order, for [undoCompleteAll].
  Future<List<(int, CompletionResult)>> completeAll(Iterable<int> ids) => _db.transaction(() async {
        final out = <(int, CompletionResult)>[];
        for (final id in ids) {
          final row = await _row(id);
          if (row == null || row.completedAt != null) continue;
          out.add((id, await toggleDone(id)));
        }
        return out;
      });

  Future<void> undoCompleteAll(List<(int, CompletionResult)> results) => _db.transaction(() async {
        for (final (id, res) in results) {
          await undoComplete(id, res);
        }
      });

  // ----------------------------------------------------------------- cancel

  /// Cancels a task: it leaves the active lists (and reminders) but is kept
  /// under "Đã huỷ" so it can be restored with [uncancel]. A cancelled
  /// recurring task does not spawn a next occurrence.
  Future<void> cancel(int id) => _write(id, TasksCompanion(cancelledAt: Value(DateTime.now())));

  Future<void> cancelAll(Iterable<int> ids) => _db.transaction(() async {
        final now = DateTime.now();
        for (final id in ids) {
          await _write(id, TasksCompanion(cancelledAt: Value(now)));
        }
      });

  /// Brings a cancelled task back. An old due date is moved to today so it
  /// does not reappear as overdue.
  Future<void> uncancel(int id) => _db.transaction(() async {
        final row = await _row(id);
        if (row == null) return;
        final t0 = today();
        final due = row.due;
        await _write(
          id,
          TasksCompanion(
            cancelledAt: const Value(null),
            due: due != null && row.completedAt == null && due.isBefore(t0)
                ? Value(row.hasTime ? DateTime(t0.year, t0.month, t0.day, due.hour, due.minute) : t0)
                : const Value.absent(),
          ),
        );
      });

  /// Undo for [cancel]: clears the flag without touching the due date.
  Future<void> undoCancel(Iterable<int> ids) => _db.transaction(() async {
        for (final id in ids) {
          await _write(id, const TasksCompanion(cancelledAt: Value(null)));
        }
      });

  // --------------------------------------------------------------- schedule

  /// Moves [id] to [day]. Keeps the time of day for timed tasks. Counts as a
  /// postponement when the task already had an earlier due date.
  Future<void> snoozeTo(int id, DateTime day) async {
    final row = await _row(id);
    if (row == null) return;
    final old = row.due;
    final target = row.hasTime && old != null ? DateTime(day.year, day.month, day.day, old.hour, old.minute) : dayOf(day);
    final postponed = old != null && target.isAfter(old);
    await _write(
      id,
      TasksCompanion(due: Value(target), postponedCount: Value(row.postponedCount + (postponed ? 1 : 0))),
    );
  }

  /// Moves the task [days] days later, counting from today if it is overdue.
  Future<void> snooze(int id, {int days = 1}) async {
    final row = await _row(id);
    if (row == null) return;
    final due = row.due ?? DateTime.now();
    final base = due.isBefore(today()) ? today() : dayOf(due);
    await snoozeTo(id, addDays(base, days));
  }

  /// Rolls every unfinished overdue top-level task to today (keeping its
  /// time) and increments its postponed count. Safe to call repeatedly — it
  /// only touches tasks due before today. Returns how many were moved.
  Future<int> rollOverdue({DateTime? now}) => _db.transaction(() async {
        final t0 = dayOf(now ?? DateTime.now());
        final rows = await (_db.select(_t)
              ..where((t) =>
                  t.completedAt.isNull() & t.cancelledAt.isNull() & t.parentId.isNull() & t.due.isSmallerThanValue(t0)))
            .get();
        for (final r in rows) {
          final d = r.due!;
          await _write(
            r.id,
            TasksCompanion(
              due: Value(r.hasTime ? DateTime(t0.year, t0.month, t0.day, d.hour, d.minute) : t0),
              postponedCount: Value(r.postponedCount + 1),
            ),
          );
        }
        return rows.length;
      });

  // ----------------------------------------------------------------- delete

  /// Deletes a task (and its subtasks). Returns a snapshot for [restore].
  Future<DeletedTask?> delete(int id) => _db.transaction(() async {
        final row = await _row(id);
        if (row == null) return null;
        final subs = await (_db.select(_t)..where((t) => t.parentId.equals(id))).get();
        await (_db.delete(_t)..where((t) => t.id.equals(id))).go(); // cascades
        return DeletedTask(row, subs);
      });

  /// Re-inserts a deleted task with its original ids.
  Future<void> restore(DeletedTask d) => _db.transaction(() async {
        await _db.into(_t).insert(d.task.toCompanion(true), mode: InsertMode.insertOrReplace);
        for (final s in d.subtasks) {
          await _db.into(_t).insert(s.toCompanion(true), mode: InsertMode.insertOrReplace);
        }
      });

  // ---------------------------------------------------------------- helpers

  Future<TaskRow?> _row(int id) => (_db.select(_t)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<void> _write(int id, TasksCompanion c) => (_db.update(_t)..where((t) => t.id.equals(id))).write(c);

  static Task _toTask(TaskRow r, {List<Task> subtasks = const []}) => Task(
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
        parentId: r.parentId,
        subtasks: subtasks,
        createdAt: r.createdAt,
        durationMinutes: r.durationMinutes,
        cancelledAt: r.cancelledAt,
      );
}
