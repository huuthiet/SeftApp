import 'package:material_ui/material_ui.dart';

import 'models.dart';

/// Sample data used until local persistence is added (phase 1, step 2).
abstract final class MockData {
  static DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  static List<Task> tasks() {
    final t = _today;
    return [
      Task(id: 't1', title: 'Nộp báo cáo tháng', due: t.subtract(const Duration(days: 1)), tags: const ['work'], priority: Priority.p1, postponedCount: 3),
      Task(id: 't2', title: 'Gọi điện cho mẹ', due: t.add(const Duration(hours: 17)), hasTime: true, tags: const ['gia-đình'], priority: Priority.p2),
      Task(id: 't3', title: 'Đọc "Atomic Habits"', due: t, recurring: true, measure: const Measure(current: 8, target: 20, unit: 'trang')),
      Task(id: 't4', title: 'Đi chợ cuối tuần', due: t, tags: const ['nhà']),
      Task(id: 't5', title: 'Thanh toán tiền điện', due: t.add(const Duration(hours: 8, minutes: 15)), hasTime: true, done: true),
      Task(id: 't6', title: 'Họp sprint planning', due: t.add(const Duration(days: 1, hours: 9)), hasTime: true, tags: const ['work'], priority: Priority.p2),
      Task(id: 't7', title: 'Đặt lịch khám răng', due: t.add(const Duration(days: 1))),
      const Task(id: 't8', title: 'Ý tưởng: widget màn hình chính'),
    ];
  }

  static List<Habit> habits() {
    final wd = DateTime.now().weekday; // 1..7
    List<HabitDay> week(List<HabitDay> past) => List.generate(7, (i) {
          if (i + 1 > wd) return HabitDay.future;
          if (i + 1 == wd) return HabitDay.pending;
          return i < past.length ? past[i] : HabitDay.done;
        });
    return [
      Habit(id: 'h1', name: 'Uống nước', icon: Icons.water_drop_outlined, streak: 7, target: 8, value: 8, unit: 'ly', week: week(const [])),
      Habit(id: 'h2', name: 'Tập thể dục', icon: Icons.monitor_heart_outlined, streak: 21, target: 30, value: 0, unit: 'phút', skipNote: 'bỏ qua T3 (ốm)', week: week(const [HabitDay.done, HabitDay.skipped])),
      Habit(id: 'h3', name: 'Đọc sách', icon: Icons.menu_book_outlined, streak: 12, target: 20, value: 3, unit: 'trang', week: week(const [])),
      Habit(id: 'h4', name: 'Dậy trước 6h', icon: Icons.wb_sunny_outlined, streak: 2, week: week(const [HabitDay.missed, HabitDay.done])),
    ];
  }

  static List<Txn> transactions() {
    final t = _today;
    return [
      Txn(id: 'x1', name: 'Ăn trưa', amount: -45000, account: 'Tiền mặt', at: t.add(const Duration(hours: 12, minutes: 30)), icon: Icons.restaurant_outlined),
      Txn(id: 'x2', name: 'Cà phê', amount: -35000, account: 'MoMo', at: t.add(const Duration(hours: 9, minutes: 10)), icon: Icons.local_cafe_outlined),
      Txn(id: 'x3', name: 'Đổ xăng', amount: -80000, account: 'Vietcombank', at: t.subtract(const Duration(hours: 6)), icon: Icons.directions_car_outlined),
      Txn(id: 'x4', name: 'Lương tháng 11', amount: 15000000, account: 'Vietcombank', at: DateTime(t.year, t.month, 1, 8), icon: Icons.work_outline),
    ];
  }

  static const budgets = [
    Budget(name: 'Ăn uống', icon: Icons.restaurant_outlined, used: 2100000, limit: 3000000),
    Budget(name: 'Đi lại', icon: Icons.directions_car_outlined, used: 820000, limit: 1000000),
    Budget(name: 'Cà phê & giải trí', icon: Icons.local_cafe_outlined, used: 1150000, limit: 1000000),
  ];

  static List<Bill> bills() {
    final t = _today;
    return [
      Bill(name: 'Internet FPT', amount: 250000, due: t.add(const Duration(days: 1))),
      Bill(name: 'Netflix', amount: 260000, due: t.add(const Duration(days: 3)), autoRenew: true),
      Bill(name: 'Tiền nhà', amount: 5500000, due: t.add(const Duration(days: 8))),
    ];
  }

  static const accounts = [
    Account(name: 'Tiền mặt', balance: 1200000),
    Account(name: 'VCB', balance: 32000000),
    Account(name: 'MoMo', balance: 850000),
    Account(name: 'Tiết kiệm', balance: 14200000),
  ];
}
