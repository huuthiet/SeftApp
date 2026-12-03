import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/core/utils/dates.dart';
import 'package:seft_app/data/db/database.dart';
import 'package:seft_app/data/goals.dart';
import 'package:seft_app/data/insights.dart';
import 'package:seft_app/data/models.dart';
import 'package:seft_app/data/repositories/finance_repository.dart';
import 'package:seft_app/data/repositories/phase2_repository.dart';
import 'package:seft_app/data/review.dart';

Habit habit(int id, String name, Map<DateTime, int> values,
        {int target = 1, HabitSchedule schedule = const HabitSchedule.daily(), DateTime? created}) =>
    Habit(
      id: id,
      name: name,
      iconKey: 'check',
      icon: Icons.check,
      target: target,
      unit: '',
      createdAt: created ?? DateTime(2026, 1, 1),
      logs: {for (final e in values.entries) e.key: HabitLogEntry(day: e.key, value: e.value)},
      value: 0,
      streak: 0,
      bestStreak: values.length,
      week: const [],
      schedule: schedule,
    );

void main() {
  final now = DateTime(2026, 12, 3, 10); // Thursday

  group('goal progress', () {
    test('habit goal counts done days since start, with linear expectation', () {
      final g = Goal(
        id: 1,
        title: 'Chạy 20 buổi tháng 12',
        kind: GoalKind.habit,
        target: 20,
        startDate: DateTime(2026, 12, 1),
        deadline: DateTime(2026, 12, 31),
        habitId: 7,
      );
      final h = habit(7, 'Chạy', {
        DateTime(2026, 11, 30): 1, // before start
        DateTime(2026, 12, 1): 1,
        DateTime(2026, 12, 2): 1,
      });
      final p = GoalProgress.of(g, now: now, habits: [h]);
      expect(p.current, 2);
      expect(p.expected, closeTo(20 * 3 / 31, 1e-9));
      expect(p.daysLeft, 28);
      expect(p.perDay, closeTo(18 / 29, 1e-9));
      expect(p.behind, isFalse);
      expect(p.ahead, isFalse);
    });

    test('sum measure, behind / ahead, done', () {
      final g = Goal(
        id: 1,
        title: '100 km',
        kind: GoalKind.habit,
        target: 100,
        startDate: DateTime(2026, 11, 4),
        deadline: DateTime(2026, 12, 3),
        habitId: 1,
        habitMeasure: HabitMeasure.sum,
      );
      final slow = GoalProgress.of(g, now: now, habits: [habit(1, 'Chạy', {DateTime(2026, 11, 10): 30}, target: 5)]);
      expect(slow.current, 30);
      expect(slow.behind, isTrue);
      final fast = GoalProgress.of(g, now: now, habits: [habit(1, 'Chạy', {DateTime(2026, 11, 10): 120}, target: 5)]);
      expect([fast.done, fast.behind, fast.ratio], [true, false, 1.0]);
    });

    test('task goal counts completed tasks with the tag (subtasks too)', () {
      final g = Goal(id: 1, title: 'Đọc 12 sách', kind: GoalKind.task, target: 12, startDate: DateTime(2026, 1, 1), tag: 'Sách');
      final p = GoalProgress.of(g, now: now, tasks: [
        Task(id: 1, title: 'A', tags: const ['sách'], completedAt: DateTime(2026, 3, 1)),
        Task(id: 2, title: 'B', tags: const ['sách']), // open
        Task(id: 3, title: 'C', tags: const ['sách'], completedAt: DateTime(2025, 12, 1)), // before start
        Task(id: 4, title: 'D', subtasks: [Task(id: 5, title: 'E', tags: const ['sách'], completedAt: DateTime(2026, 5, 1))]),
      ]);
      expect(p.current, 2);
      expect(p.expected, isNull); // no deadline
    });

    test('money goal uses the account balance; missing source flagged', () {
      final g = Goal(
          id: 1, title: 'Quỹ', kind: GoalKind.money, target: 50000000, startDate: DateTime(2026, 1, 1), deadline: DateTime(2026, 12, 31), accountId: 4);
      final p = GoalProgress.of(g, now: now, accounts: const [Account(id: 4, name: 'Tiết kiệm', balance: 20000000)]);
      expect([p.current, p.expected, p.missingSource], [20000000, null, false]);
      expect(p.perWeek, closeTo(30000000 * 7 / 29, 1));
      expect(GoalProgress.of(g, now: now).missingSource, isTrue);
    });

    test('overdue after the deadline', () {
      final g = Goal(
          id: 1, title: 'X', kind: GoalKind.manual, target: 10, manualValue: 4, startDate: DateTime(2026, 11, 1), deadline: DateTime(2026, 11, 30));
      final p = GoalProgress.of(g, now: now);
      expect([p.overdue, p.daysLeft, p.perDay], [true, -3, null]);
    });
  });

  group('insights', () {
    final days = [for (var i = 0; i < 20; i++) DateTime(2026, 11, 1 + i)];
    // Exercise on even days; mood 4 on those, 2 otherwise.
    final logs = [for (final d in days) DailyLog(day: d, mood: d.day.isEven ? 4 : 2)];
    final gym = habit(1, 'Tập gym', {for (final d in days) if (d.day.isEven) d: 1});

    test('mood with vs without a habit', () {
      final s = Insights.moodByHabit(logs, [gym]).single;
      expect([s.label, s.withAvg, s.withoutAvg, s.withDays, s.withoutDays], ['Tập gym', 4.0, 2.0, 10, 10]);
    });

    test('not enough days -> nothing', () {
      expect(Insights.moodByHabit(logs.take(6).toList(), [gym]), isEmpty);
      expect(Insights.moodBySpending(logs.take(6).toList(), const {}), isNull);
    });

    test('mood on high-spending days', () {
      final spending = {for (final d in days) if (d.day.isOdd) d: 500000};
      final s = Insights.moodBySpending(logs, spending)!;
      expect([s.withAvg, s.withoutAvg], [2.0, 4.0]);
    });

    test('mood by weekday', () {
      final w = Insights.moodByWeekday(logs);
      expect(w, hasLength(7));
      expect(w.whereType<double>(), isNotEmpty);
    });
  });

  group('review', () {
    test('periods', () {
      final w = ReviewPeriod.containing(ReviewKind.week, now);
      expect([w.start, w.end], [DateTime(2026, 11, 30), DateTime(2026, 12, 7)]);
      expect(w.label, 'Tuần 30/11 – 6/12');
      expect(w.previous.start, DateTime(2026, 11, 23));
      final m = ReviewPeriod.containing(ReviewKind.month, now);
      expect([m.start, m.end, m.previous.start], [DateTime(2026, 12), DateTime(2027, 1), DateTime(2026, 11)]);
    });

    test('summary counts tasks, habits (so far), spending vs previous, mood', () {
      final p = ReviewPeriod.containing(ReviewKind.week, now);
      final s = ReviewSummary.build(
        period: p,
        now: now,
        tasks: [
          Task(id: 1, title: 'A', completedAt: DateTime(2026, 12, 1, 9)),
          Task(id: 2, title: 'B', completedAt: DateTime(2026, 11, 29)),
          Task(id: 3, title: 'C', due: DateTime(2026, 12, 5)),
        ],
        habits: [
          // Done Mon & Tue, missed Wed; today (Thu) is still pending -> 2/3.
          habit(1, 'Đọc', {DateTime(2026, 11, 30): 1, DateTime(2026, 12, 1): 1}),
        ],
        logs: [DailyLog(day: DateTime(2026, 12, 1), mood: 4, energy: 3), DailyLog(day: DateTime(2026, 12, 2), mood: 2)],
        spending: {DateTime(2026, 12, 1): 100000, DateTime(2026, 11, 25): 40000},
      );
      expect([s.tasksDone, s.tasksOpen], [1, 1]);
      expect(s.habitRate, closeTo(2 / 3, 1e-9));
      expect([s.spent, s.spentPrevious, s.moodAvg, s.energyAvg, s.moodDays], [100000, 40000, 3.0, 3.0, 2]);
    });

    test('review "next" lines become task titles', () {
      const n = ReviewNotes(next: '- Gọi mẹ\n\n2) Nộp thuế\n• Đi khám ');
      expect(n.nextItems, ['Gọi mẹ', 'Nộp thuế', 'Đi khám']);
    });
  });

  group('repositories', () {
    late AppDatabase db;
    setUp(() {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      db = AppDatabase(executor: NativeDatabase.memory());
    });
    tearDown(() => db.close());

    test('journal upserts one row per day and keeps other fields', () async {
      final repo = JournalRepository(db);
      await repo.setMood(DateTime(2026, 12, 3, 22), 4);
      await repo.saveJournal(DateTime(2026, 12, 3), grateful: 'Gia đình', wentWell: ' ');
      await repo.setEnergy(DateTime(2026, 12, 3), 2);
      final l = (await repo.byDay(DateTime(2026, 12, 3)))!;
      expect([l.mood, l.energy, l.grateful, l.wentWell, l.hasJournal], [4, 2, 'Gia đình', null, true]);
      expect(await db.select(db.dailyLogs).get(), hasLength(1));
    });

    test('goals round trip; deleting the habit keeps the goal', () async {
      final habitId = await db.into(db.habits).insert(HabitsCompanion.insert(name: 'Chạy'));
      final repo = GoalRepository(db);
      final id = await repo.add(GoalsCompanion.insert(
        title: 'Chạy 100 km',
        kind: 'habit',
        target: 100,
        startDate: DateTime(2026, 12, 1),
        habitId: Value(habitId),
        habitMeasure: const Value('sum'),
      ));
      var g = (await repo.watchAll().first).single;
      expect([g.id, g.kind, g.habitMeasure, g.habitId], [id, GoalKind.habit, HabitMeasure.sum, habitId]);
      await (db.delete(db.habits)..where((h) => h.id.equals(habitId))).go();
      g = (await repo.watchAll().first).single;
      expect(g.habitId, isNull);
    });

    test('events in a range, reviews upsert', () async {
      final events = EventRepository(db);
      await events.add(title: 'Họp', start: DateTime(2026, 12, 3, 9), end: DateTime(2026, 12, 3, 10));
      await events.add(title: 'Du lịch', start: DateTime(2026, 12, 5), end: DateTime(2026, 12, 8), allDay: true);
      final week = await events.watchRange(DateTime(2026, 12, 1), DateTime(2026, 12, 6)).first;
      expect(week.map((e) => e.title), ['Họp', 'Du lịch']);
      expect(week.last.on(DateTime(2026, 12, 7)), isTrue);
      expect(week.first.on(DateTime(2026, 12, 4)), isFalse);

      final reviews = ReviewRepository(db);
      final p = ReviewPeriod.containing(ReviewKind.week, now);
      await reviews.save(p, const ReviewNotes(good: 'Tốt'));
      await reviews.save(p, const ReviewNotes(good: 'Rất tốt', next: 'A'));
      expect((await reviews.watch(p).first).good, 'Rất tốt');
      expect(await reviews.watchWritten().first, [p]);
    });

    test('daily spending excludes transfers and income', () async {
      final fin = FinanceRepository(db);
      await fin.addTxn(amount: -45000, at: DateTime(2026, 12, 1, 12));
      await fin.addTxn(amount: -5000, at: DateTime(2026, 12, 1, 20));
      await fin.addTxn(amount: 100000, at: DateTime(2026, 12, 1, 9));
      await fin.addTransfer(fromAccountId: 1, toAccountId: 2, amount: 70000, at: DateTime(2026, 12, 2));
      final m = await fin.watchDailySpending(DateTime(2026, 12, 1), DateTime(2026, 12, 8)).first;
      expect(m, {dayOf(DateTime(2026, 12, 1)): 50000});
    });
  });
}
