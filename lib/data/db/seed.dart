import 'package:drift/drift.dart';

import '../../core/utils/dates.dart';
import 'database.dart';

abstract final class Seed {
  /// Always inserted on first launch: accounts & categories.
  static Future<void> defaults(AppDatabase db) async {
    await db.batch((b) {
      b.insertAll(db.accounts, [
        for (final (i, n) in ['Tiền mặt', 'Ngân hàng', 'Ví điện tử', 'Tiết kiệm'].indexed)
          AccountsCompanion.insert(name: n, sortOrder: Value(i)),
      ]);
      const expense = [
        ('Ăn uống', 'food', 'ăn,cơm,phở,bún,bánh mì,ăn trưa,ăn tối,ăn sáng,đi chợ'),
        ('Cà phê & giải trí', 'coffee', 'cà phê,cafe,trà sữa,phim,game'),
        ('Đi lại', 'car', 'xăng,grab,taxi,gửi xe,vé'),
        ('Mua sắm', 'shopping', 'mua,quần áo,shopee,lazada'),
        ('Nhà cửa & hoá đơn', 'home', 'điện,nước,internet,nhà,wifi'),
        ('Sức khoẻ', 'health', 'thuốc,khám,gym'),
        ('Học tập', 'education', 'sách,khoá học,học'),
        ('Khác', 'other', null),
      ];
      const income = [
        ('Lương', 'work', 'lương'),
        ('Thưởng', 'gift', 'thưởng'),
        ('Thu khác', 'savings', null),
      ];
      b.insertAll(db.categories, [
        for (final (i, (n, icon, kw)) in expense.indexed)
          CategoriesCompanion.insert(name: n, iconKey: Value(icon), keywords: Value(kw), sortOrder: Value(i), colorIndex: Value(i % 8)),
        for (final (i, (n, icon, kw)) in income.indexed)
          CategoriesCompanion.insert(name: n, iconKey: Value(icon), keywords: Value(kw), isIncome: const Value(true), sortOrder: Value(100 + i), colorIndex: Value((5 + i) % 8)),
      ]);
    });
  }

  /// Sample data for development builds (debug mode only).
  static Future<void> demo(AppDatabase db) async {
    final t = today();
    final cats = {for (final c in await db.select(db.categories).get()) c.name: c.id};
    final accs = {for (final a in await db.select(db.accounts).get()) a.name: a.id};

    // Budgets & starting balances
    await db.batch((b) {
      for (final (name, limit) in [('Ăn uống', 3000000), ('Đi lại', 1000000), ('Cà phê & giải trí', 1000000)]) {
        b.update(db.categories, CategoriesCompanion(monthlyBudget: Value(limit)), where: (c) => c.id.equals(cats[name]!));
      }
      for (final (name, bal) in [('Tiền mặt', 1500000), ('Ngân hàng', 20000000), ('Ví điện tử', 3000000), ('Tiết kiệm', 14200000)]) {
        b.update(db.accounts, AccountsCompanion(initialBalance: Value(bal)), where: (a) => a.id.equals(accs[name]!));
      }
    });

    // Tasks
    await db.batch((b) => b.insertAll(db.tasks, [
          TasksCompanion.insert(title: 'Nộp báo cáo tháng', due: Value(addDays(t, -1)), tags: const Value(['work']), priority: const Value(1), postponedCount: const Value(3)),
          TasksCompanion.insert(title: 'Gọi điện cho mẹ', due: Value(t.add(const Duration(hours: 17))), hasTime: const Value(true), tags: const Value(['gia-đình']), priority: const Value(2)),
          TasksCompanion.insert(title: 'Đọc "Atomic Habits"', due: Value(t), recurrence: const Value('daily'), measureCurrent: const Value(8), measureTarget: const Value(20), measureUnit: const Value('trang')),
          TasksCompanion.insert(title: 'Đi chợ cuối tuần', due: Value(t), tags: const Value(['nhà'])),
          TasksCompanion.insert(title: 'Thanh toán tiền điện', due: Value(t.add(const Duration(hours: 8))), hasTime: const Value(true), completedAt: Value(t.add(const Duration(hours: 8, minutes: 15)))),
          TasksCompanion.insert(title: 'Họp sprint planning', due: Value(addDays(t, 1).add(const Duration(hours: 9))), hasTime: const Value(true), tags: const Value(['work']), priority: const Value(2)),
          TasksCompanion.insert(title: 'Đặt lịch khám răng', due: Value(addDays(t, 1))),
          TasksCompanion.insert(title: 'Ý tưởng: widget màn hình chính'),
          TasksCompanion.insert(title: 'Tập gym', due: Value(t.add(const Duration(hours: 18))), hasTime: const Value(true), recurrence: const Value('weekly:1,3,5'), tags: const Value(['sức-khoẻ'])),
        ]));
    final shopping = await (db.select(db.tasks)..where((x) => x.title.equals('Đi chợ cuối tuần'))).getSingle();
    await (db.update(db.tasks)..where((x) => x.id.equals(shopping.id)))
        .write(const TasksCompanion(note: Value('Ghé siêu thị gần nhà, nhớ mang túi.')));
    await db.batch((b) => b.insertAll(db.tasks, [
          for (final (i, s) in ['Rau xanh', 'Trứng', 'Sữa tươi'].indexed)
            TasksCompanion.insert(title: s, parentId: Value(shopping.id), completedAt: Value(i == 0 ? t : null)),
        ]));

    // Habits + ~16 weeks of logs (deterministic pseudo-random)
    final created = addDays(t, -120);
    final habits = [
      ('Uống nước', 'water', 8, 'ly', 0.92),
      ('Tập thể dục', 'activity', 30, 'phút', 0.8),
      ('Đọc sách', 'book', 20, 'trang', 0.85),
      ('Dậy trước 6h', 'sun', 1, '', 0.6),
    ];
    var seed = 7;
    double rnd() => (seed = (seed * 9301 + 49297) % 233280) / 233280;
    for (final (i, (name, icon, target, unit, p)) in habits.indexed) {
      final id = await db.into(db.habits).insert(HabitsCompanion.insert(
            name: name,
            iconKey: Value(icon),
            target: Value(target),
            unit: Value(unit),
            sortOrder: Value(i),
            schedule: Value(name == 'Tập thể dục' ? 'weekly:3' : null),
            createdAt: Value(created),
          ));
      await db.batch((b) {
        for (var d = created; d.isBefore(t); d = addDays(d, 1)) {
          final x = rnd();
          final recent = d.isAfter(addDays(t, -14)); // keep recent streaks alive
          if (x < p || recent) {
            b.insert(db.habitLogs, HabitLogsCompanion.insert(habitId: id, day: d, value: Value(target)));
          } else if (x < p + 0.05) {
            b.insert(db.habitLogs, HabitLogsCompanion.insert(habitId: id, day: d, skipped: const Value(true), note: const Value('ốm')));
          }
        }
        if (i == 0) b.insert(db.habitLogs, HabitLogsCompanion.insert(habitId: id, day: t, value: Value(target)));
        if (i == 2) b.insert(db.habitLogs, HabitLogsCompanion.insert(habitId: id, day: t, value: const Value(3)));
      });
    }

    // Transactions
    await db.batch((b) => b.insertAll(db.transactions, [
          TransactionsCompanion.insert(amount: 15000000, accountId: accs['Ngân hàng']!, categoryId: Value(cats['Lương']), note: const Value('Lương tháng trước'), at: DateTime(t.year, t.month, 1, 8)),
          TransactionsCompanion.insert(amount: -2100000, accountId: accs['Ngân hàng']!, categoryId: Value(cats['Ăn uống']), note: const Value('Đi chợ tuần'), at: DateTime(t.year, t.month, 1, 18)),
          TransactionsCompanion.insert(amount: -740000, accountId: accs['Ví điện tử']!, categoryId: Value(cats['Đi lại']), note: const Value('Grab'), at: DateTime(t.year, t.month, 1, 19)),
          TransactionsCompanion.insert(amount: -1115000, accountId: accs['Ví điện tử']!, categoryId: Value(cats['Cà phê & giải trí']), note: const Value('Xem phim'), at: DateTime(t.year, t.month, 1, 20)),
          TransactionsCompanion.insert(amount: -80000, accountId: accs['Ngân hàng']!, categoryId: Value(cats['Đi lại']), note: const Value('Đổ xăng'), at: addDays(t, -1).add(const Duration(hours: 18))),
          TransactionsCompanion.insert(amount: -35000, accountId: accs['Ví điện tử']!, categoryId: Value(cats['Cà phê & giải trí']), note: const Value('Cà phê'), at: t.add(const Duration(hours: 9, minutes: 10))),
          TransactionsCompanion.insert(amount: -45000, accountId: accs['Tiền mặt']!, categoryId: Value(cats['Ăn uống']), note: const Value('Ăn trưa'), at: t.add(const Duration(hours: 12, minutes: 30))),
        ]));

    // A transfer between accounts (not income/expense)
    final outId = await db.into(db.transactions).insert(TransactionsCompanion.insert(
          amount: -500000, accountId: accs['Ngân hàng']!, note: const Value('Rút tiền mặt'), at: addDays(t, -2).add(const Duration(hours: 10))));
    await (db.update(db.transactions)..where((x) => x.id.equals(outId))).write(TransactionsCompanion(transferId: Value(outId)));
    await db.into(db.transactions).insert(TransactionsCompanion.insert(
          amount: 500000, accountId: accs['Tiền mặt']!, note: const Value('Rút tiền mặt'), at: addDays(t, -2).add(const Duration(hours: 10)), transferId: Value(outId)));

    // Recurring bills
    await db.batch((b) => b.insertAll(db.recurrings, [
          RecurringsCompanion.insert(name: 'Internet FPT', amount: -250000, categoryId: Value(cats['Nhà cửa & hoá đơn']), accountId: Value(accs['Ngân hàng']), nextDue: addDays(t, 1)),
          RecurringsCompanion.insert(name: 'Netflix', amount: -260000, categoryId: Value(cats['Cà phê & giải trí']), accountId: Value(accs['Ngân hàng']), nextDue: addDays(t, 3), autoRenew: const Value(true)),
          RecurringsCompanion.insert(name: 'Tiền nhà', amount: -5500000, categoryId: Value(cats['Nhà cửa & hoá đơn']), accountId: Value(accs['Ngân hàng']), nextDue: addDays(t, 8)),
        ]));

    // Phase 2: 6 weeks of mood/energy (higher on exercise days), goals, events.
    final hids = {for (final h in await db.select(db.habits).get()) h.name: h.id};
    final exercise = {
      for (final l in await (db.select(db.habitLogs)..where((x) => x.habitId.equals(hids['Tập thể dục']!))).get()) l.day,
    };
    await db.batch((b) {
      for (var i = 42; i >= 1; i--) {
        final d = addDays(t, -i);
        if (rnd() < 0.15) continue; // some days not logged
        final base = exercise.contains(d) ? 4 : 3;
        final mood = (base + (rnd() < 0.3 ? -1 : 0) + (rnd() < 0.2 ? 1 : 0)).clamp(1, 5);
        b.insert(db.dailyLogs, DailyLogsCompanion.insert(
          day: d,
          mood: Value(mood),
          energy: Value((mood + (rnd() < 0.5 ? -1 : 0)).clamp(1, 5)),
          grateful: Value(i % 5 == 0 ? 'Bữa tối cùng gia đình' : null),
        ));
      }
      b.insertAll(db.goals, [
        GoalsCompanion.insert(
          title: 'Đọc sách 300 ngày năm nay',
          why: const Value('Mỗi ngày một chút để không bị cuốn vào màn hình'),
          kind: 'habit',
          target: 300,
          unit: const Value('ngày'),
          startDate: DateTime(t.year),
          deadline: Value(DateTime(t.year, 12, 31)),
          habitId: Value(hids['Đọc sách']),
        ),
        GoalsCompanion.insert(
          title: 'Quỹ dự phòng 50 triệu',
          why: const Value('Đủ 6 tháng chi tiêu nếu có chuyện'),
          kind: 'money',
          target: 50000000,
          startDate: DateTime(t.year),
          deadline: Value(DateTime(t.year + 1, 6, 30)),
          accountId: Value(accs['Tiết kiệm']),
        ),
      ]);
      b.insertAll(db.events, [
        EventsCompanion.insert(title: 'Cà phê với Minh', start: t.add(const Duration(hours: 15)), end: t.add(const Duration(hours: 16))),
        EventsCompanion.insert(title: 'Sinh nhật mẹ', start: addDays(t, 2), end: addDays(t, 3), allDay: const Value(true)),
      ]);
    });
  }
}
