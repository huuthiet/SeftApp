import 'package:drift/drift.dart';

import '../../core/utils/dates.dart';
import '../db/database.dart';
import '../calendar_sync.dart';
import '../goals.dart';
import '../insights.dart';
import '../review.dart';

// ---------------------------------------------------------------- goals

class GoalRepository {
  GoalRepository(this._db);
  final AppDatabase _db;

  $GoalsTable get _g => _db.goals;

  Stream<List<Goal>> watchAll() =>
      (_db.select(_g)..orderBy([(g) => OrderingTerm.asc(g.archived), (g) => OrderingTerm.asc(g.id)])).watch().map((r) => r.map(toGoal).toList());

  Future<int> add(GoalsCompanion goal) => _db.into(_g).insert(goal);

  Future<void> update(int id, GoalsCompanion goal) => (_db.update(_g)..where((g) => g.id.equals(id))).write(goal);

  Future<void> setManual(int id, int value) => update(id, GoalsCompanion(manualValue: Value(value)));

  Future<void> setArchived(int id, bool archived) => update(id, GoalsCompanion(archived: Value(archived)));

  Future<void> delete(int id) => (_db.delete(_g)..where((g) => g.id.equals(id))).go();

  static Goal toGoal(GoalRow r) => Goal(
        id: r.id,
        title: r.title,
        why: r.why,
        kind: GoalKind.values.where((k) => k.name == r.kind).firstOrNull ?? GoalKind.manual,
        target: r.target,
        unit: r.unit,
        startDate: r.startDate,
        deadline: r.deadline,
        habitId: r.habitId,
        habitMeasure: r.habitMeasure == 'sum' ? HabitMeasure.sum : HabitMeasure.days,
        tag: r.tag,
        accountId: r.accountId,
        manualValue: r.manualValue,
        archived: r.archived,
      );
}

// ---------------------------------------------------------------- journal

class JournalRepository {
  JournalRepository(this._db);
  final AppDatabase _db;

  $DailyLogsTable get _d => _db.dailyLogs;

  /// Newest first.
  Stream<List<DailyLog>> watchAll() =>
      (_db.select(_d)..orderBy([(d) => OrderingTerm.desc(d.day)])).watch().map((r) => r.map(_toLog).toList());

  Future<DailyLog?> byDay(DateTime day) async {
    final r = await (_db.select(_d)..where((d) => d.day.equals(dayOf(day)))).getSingleOrNull();
    return r == null ? null : _toLog(r);
  }

  /// [mood] / [energy] 1–5; passing the current value again clears it.
  Future<void> setMood(DateTime day, int? mood) => _upsert(day, DailyLogsCompanion(mood: Value(mood)));
  Future<void> setEnergy(DateTime day, int? energy) => _upsert(day, DailyLogsCompanion(energy: Value(energy)));

  Future<void> saveJournal(DateTime day, {String? grateful, String? wentWell, String? improve, String? journal}) => _upsert(
        day,
        DailyLogsCompanion(
          grateful: Value(_clean(grateful)),
          wentWell: Value(_clean(wentWell)),
          improve: Value(_clean(improve)),
          journal: Value(_clean(journal)),
        ),
      );

  Future<void> _upsert(DateTime day, DailyLogsCompanion values) async {
    final d = dayOf(day);
    final v = values.copyWith(day: Value(d), updatedAt: Value(DateTime.now()));
    await _db.into(_d).insert(v, onConflict: DoUpdate((_) => v.copyWith(day: const Value.absent())));
  }

  static String? _clean(String? s) => s == null || s.trim().isEmpty ? null : s.trim();

  static DailyLog _toLog(DailyLogRow r) => DailyLog(
        day: dayOf(r.day),
        mood: r.mood,
        energy: r.energy,
        grateful: r.grateful,
        wentWell: r.wentWell,
        improve: r.improve,
        journal: r.journal,
      );
}

// ---------------------------------------------------------------- events

class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    this.allDay = false,
    this.note,
    this.synced = false,
  });
  final int id;
  final String title;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String? note;

  /// Linked to a Google Calendar event.
  final bool synced;

  /// Whether the event touches [day].
  bool on(DateTime day) {
    final d = dayOf(day);
    return start.isBefore(addDays(d, 1)) && (end.isAfter(d) || dayOf(start) == d);
  }
}

class EventRepository {
  EventRepository(this._db);
  final AppDatabase _db;

  $EventsTable get _e => _db.events;

  /// Events overlapping [from, to) (deleted ones hidden).
  Stream<List<CalendarEvent>> watchRange(DateTime from, DateTime to) => (_db.select(_e)
        ..where((e) => e.start.isSmallerThanValue(to) & e.end.isBiggerOrEqualValue(from) & e.deletedAt.isNull())
        ..orderBy([(e) => OrderingTerm.asc(e.start)]))
      .watch()
      .map((r) => r.map(_toEvent).toList());

  Future<int> add({required String title, required DateTime start, required DateTime end, bool allDay = false, String? note}) =>
      _db.into(_e).insert(EventsCompanion.insert(
            title: title.trim(),
            start: start,
            end: end,
            allDay: Value(allDay),
            note: Value(note),
            updatedAt: Value(DateTime.now()),
          ));

  Future<void> update(int id, {required String title, required DateTime start, required DateTime end, bool allDay = false, String? note}) =>
      (_db.update(_e)..where((e) => e.id.equals(id))).write(EventsCompanion(
        title: Value(title.trim()),
        start: Value(start),
        end: Value(end),
        allDay: Value(allDay),
        note: Value(note),
        updatedAt: Value(DateTime.now()),
      ));

  /// Synced events become tombstones (deleted on Google at the next sync);
  /// local-only ones are removed at once.
  Future<void> delete(int id) => _db.transaction(() async {
        final r = await (_db.select(_e)..where((e) => e.id.equals(id))).getSingleOrNull();
        if (r == null) return;
        if (r.externalId == null) {
          await (_db.delete(_e)..where((e) => e.id.equals(id))).go();
        } else {
          await (_db.update(_e)..where((e) => e.id.equals(id))).write(EventsCompanion(deletedAt: Value(DateTime.now())));
        }
      });

  // ------------------------------------------------------- for Google sync

  /// Every event, tombstones included.
  Future<List<LocalEvent>> allForSync() async => [
        for (final r in await _db.select(_e).get())
          LocalEvent(
            id: r.id,
            event: SyncEvent(title: r.title, start: r.start, end: r.end, allDay: r.allDay, note: r.note),
            externalId: r.externalId,
            updatedAt: r.updatedAt,
            syncedAt: r.syncedAt,
            deletedAt: r.deletedAt,
          ),
      ];

  /// Stores a Google event locally (new or overwrite), marked as synced.
  Future<void> saveFromRemote(RemoteEvent r, {int? localId}) {
    final now = DateTime.now();
    final c = EventsCompanion(
      title: Value(r.event.title),
      start: Value(r.event.start),
      end: Value(r.event.end),
      allDay: Value(r.event.allDay),
      note: Value(r.event.note),
      externalId: Value(r.id),
      updatedAt: Value(now),
      syncedAt: Value(now),
      deletedAt: const Value(null),
    );
    return localId == null ? _db.into(_e).insert(c) : (_db.update(_e)..where((e) => e.id.equals(localId))).write(c);
  }

  /// After pushing: remember the Google id and the sync time.
  Future<void> markSynced(int id, String externalId) {
    final now = DateTime.now();
    return (_db.update(_e)..where((e) => e.id.equals(id)))
        .write(EventsCompanion(externalId: Value(externalId), syncedAt: Value(now), updatedAt: Value(now)));
  }

  Future<void> purge(int id) => (_db.delete(_e)..where((e) => e.id.equals(id))).go();

  static CalendarEvent _toEvent(EventRow r) =>
      CalendarEvent(id: r.id, title: r.title, start: r.start, end: r.end, allDay: r.allDay, note: r.note, synced: r.externalId != null);
}

// ---------------------------------------------------------------- reviews

class ReviewNotes {
  const ReviewNotes({this.good = '', this.bad = '', this.next = ''});
  final String good;
  final String bad;
  final String next;

  bool get isEmpty => good.trim().isEmpty && bad.trim().isEmpty && next.trim().isEmpty;

  /// Each non-empty line of "next" (bullets stripped) as a task title.
  List<String> get nextItems => [
        for (final l in next.split('\n'))
          if (l.replaceFirst(RegExp(r'^\s*([-*•]|\d+[.)])\s*'), '').trim().isNotEmpty)
            l.replaceFirst(RegExp(r'^\s*([-*•]|\d+[.)])\s*'), '').trim(),
      ];
}

class ReviewRepository {
  ReviewRepository(this._db);
  final AppDatabase _db;

  $ReviewsTable get _r => _db.reviews;

  Stream<ReviewNotes> watch(ReviewPeriod p) => (_db.select(_r)..where((r) => r.kind.equals(p.kind.name) & r.periodStart.equals(p.start)))
      .watchSingleOrNull()
      .map((r) => r == null ? const ReviewNotes() : ReviewNotes(good: r.good, bad: r.bad, next: r.next));

  /// Periods that have a written review, newest first.
  Stream<List<ReviewPeriod>> watchWritten() => (_db.select(_r)..orderBy([(r) => OrderingTerm.desc(r.periodStart)]))
      .watch()
      .map((rows) => [
            for (final r in rows)
              if (r.good.isNotEmpty || r.bad.isNotEmpty || r.next.isNotEmpty)
                ReviewPeriod(r.kind == 'month' ? ReviewKind.month : ReviewKind.week, r.periodStart),
          ]);

  Future<void> save(ReviewPeriod p, ReviewNotes n) async {
    final v = ReviewsCompanion.insert(
      kind: p.kind.name,
      periodStart: p.start,
      good: Value(n.good.trim()),
      bad: Value(n.bad.trim()),
      next: Value(n.next.trim()),
      updatedAt: Value(DateTime.now()),
    );
    await _db.into(_r).insert(v, onConflict: DoUpdate((_) => v, target: [_r.kind, _r.periodStart]));
  }
}
