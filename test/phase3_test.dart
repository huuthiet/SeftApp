import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/data/insights.dart';
import 'package:seft_app/data/models.dart';
import 'package:seft_app/data/phase3.dart';

void main() {
  final today = DateTime(2026, 12, 3);

  group('spaced repetition (SM-2)', () {
    test('new card: again / hard / good / easy', () {
      final s = SrsState(due: today);
      expect(s.review(Grade.again, today).due, today);
      expect(s.review(Grade.again, today).lapses, 1);
      expect(s.review(Grade.hard, today).intervalDays, 1);
      expect(s.review(Grade.good, today).intervalDays, 1);
      expect(s.review(Grade.easy, today).intervalDays, 4);
    });

    test('good answers grow the interval by the ease factor', () {
      var s = SrsState(due: today);
      final intervals = <int>[];
      for (var i = 0; i < 5; i++) {
        s = s.review(Grade.good, today);
        intervals.add(s.intervalDays);
      }
      expect(intervals, [1, 3, 8, 20, 50]);
      expect(s.due, DateTime(2027, 1, 22));
    });

    test('ease never drops below 1.3; lapse resets reps', () {
      var s = SrsState(due: today, reps: 4, intervalDays: 30);
      for (var i = 0; i < 10; i++) {
        s = s.review(Grade.again, today);
      }
      expect(s.ease, closeTo(1.3, 1e-9));
      expect([s.reps, s.intervalDays, s.lapses], [0, 0, 10]);
    });

    test('interval labels', () {
      expect([0, 3, 60, 400].map(SrsState.intervalLabel), ['Hôm nay', '3 ngày', '2 tháng', '1,1 năm']);
    });
  });

  group('gamification', () {
    test('levels: 0, 100, 300, 600 XP', () {
      expect([1, 2, 3, 4].map(Progression.threshold), [0, 100, 300, 600]);
      const p = Progression(xp: 350, sources: [], badges: []);
      expect([p.level, p.levelStart, p.levelEnd], [3, 300, 600]);
      expect(p.levelRatio, closeTo(50 / 300, 1e-9));
    });

    test('XP from tasks, habits, focus, journal, goals; streak badges', () {
      final habit = Habit(
        id: 1,
        name: 'Đọc',
        iconKey: 'book',
        icon: Icons.book,
        target: 1,
        unit: '',
        createdAt: DateTime(2026),
        logs: {for (var i = 0; i < 8; i++) DateTime(2026, 11, 1 + i): HabitLogEntry(day: DateTime(2026, 11, 1 + i), value: 1)},
        value: 0,
        streak: 0,
        bestStreak: 8,
        week: const [],
        schedule: const HabitSchedule.daily(),
      );
      final p = Progression.build(
        tasks: [
          Task(id: 1, title: 'A', completedAt: today, subtasks: [Task(id: 2, title: 'a', completedAt: today)]),
          Task(id: 3, title: 'B'),
        ],
        habits: [habit],
        focus: [FocusSession(id: 1, start: today, minutes: 50, plannedMinutes: 50)],
        logs: [DailyLog(day: today, mood: 4)],
        goalsDone: 1,
      );
      // 10 + 2 + 8×5 + 50/5 + 3 + 50
      expect(p.xp, 115);
      final streak7 = p.badges.firstWhere((b) => b.id == 'streak-7');
      final streak30 = p.badges.firstWhere((b) => b.id == 'streak-30');
      expect([streak7.earned, streak30.earned, streak30.current], [true, false, 8]);
      expect(p.badges.firstWhere((b) => b.id == 'goal-1').earned, isTrue);
    });
  });

  group('focus stats', () {
    final s = [
      FocusSession(id: 1, start: DateTime(2026, 12, 3, 9), minutes: 25, plannedMinutes: 25, taskId: 7, tags: const ['work']),
      FocusSession(id: 2, start: DateTime(2026, 12, 3, 10), minutes: 25, plannedMinutes: 25, tags: const ['work', 'học']),
      FocusSession(id: 3, start: DateTime(2026, 12, 1, 9), minutes: 15, plannedMinutes: 25, completed: false),
    ];
    test('per day, per tag, per task', () {
      expect(FocusStats.perDay(s, today, days: 3), [15, 0, 50]);
      expect(FocusStats.perTag(s, DateTime(2026, 11, 1)), [('#work', 50), ('#học', 25), ('Không tag', 15)]);
      expect(FocusStats.minutesForTask(s, 7), 25);
    });
  });

  group('bill splitting', () {
    const members = ['Tôi', 'An', 'Bình'];
    test('equal shares keep every đồng', () {
      expect(Splitter.shares(100, members), {'Tôi': 34, 'An': 33, 'Bình': 33});
    });

    test('balances and minimal settlement', () {
      final b = Splitter.balances(members, [
        SplitExpense(id: 1, title: 'Ăn tối', amount: 300000, payer: 'Tôi', participants: members, day: today),
        SplitExpense(id: 2, title: 'Taxi', amount: 60000, payer: 'An', participants: const ['An', 'Bình'], day: today),
      ]);
      // Dinner: 100k each. Taxi 60k paid by An for An & Bình: 30k each.
      expect(b, {'Tôi': 200000, 'An': -70000, 'Bình': -130000});
      expect(Splitter.settle(b), [const Transfer('Bình', 'Tôi', 130000), const Transfer('An', 'Tôi', 70000)]);
    });

    test('a settlement clears the debt', () {
      final b = Splitter.balances(members, [
        SplitExpense(id: 1, title: 'Ăn', amount: 90000, payer: 'Tôi', participants: members, day: today),
        SplitExpense(id: 2, title: 'Trả', amount: 30000, payer: 'An', participants: const ['Tôi'], day: today, settlement: true),
      ]);
      expect(b, {'Tôi': 30000, 'An': 0, 'Bình': -30000});
    });
  });

  test('fuel economy (full-tank method)', () {
    final s = FuelStats.of([
      FuelLog(day: today, odometer: 1000, liters: 4, cost: 100000),
      FuelLog(day: today, odometer: 1200, liters: 5, cost: 120000),
      FuelLog(day: today, odometer: 1400, liters: 3, cost: 80000),
      FuelLog(day: today, cost: 50000), // no odometer: ignored
    ]);
    expect(s.km, 400);
    expect(s.litersPer100km, closeTo(2.0, 1e-9));
    expect(s.costPerKm, closeTo(500, 1e-9));
    expect(FuelStats.of([FuelLog(day: today, odometer: 1, cost: 1)]).litersPer100km, isNull);
  });

  test('gym records and PRs', () {
    final sets = [
      GymSet(exercise: 'Squat', reps: 5, weight: 100, day: DateTime(2026, 11, 1)),
      GymSet(exercise: 'squat ', reps: 1, weight: 110, day: DateTime(2026, 11, 8)),
      GymSet(exercise: 'Bench', reps: 8, weight: 60, day: DateTime(2026, 11, 8)),
    ];
    final r = GymStats.records(sets);
    expect(r.first.exercise, 'Squat');
    expect([r.first.bestWeight, r.first.sets], [110.0, 2]);
    expect(r.first.bestOneRepMax, closeTo(116.67, 0.01)); // 100 × (1 + 5/30)
    expect(GymStats.isPr(GymSet(exercise: 'Bench', reps: 8, weight: 62.5, day: today), sets), isTrue);
    expect(GymStats.isPr(GymSet(exercise: 'Squat', reps: 1, weight: 110, day: today), sets), isFalse);
  });
}
