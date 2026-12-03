import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/data/models.dart';
import 'package:seft_app/features/home_widgets/home_widget_sync.dart';

final now = DateTime(2026, 12, 3, 10);
final today = DateTime(2026, 12, 3);

Habit habit(int id, String name, {int value = 0, int target = 1, String unit = '', bool archived = false}) => Habit(
      id: id,
      name: name,
      iconKey: 'check',
      icon: Icons.check,
      target: target,
      unit: unit,
      createdAt: DateTime(2026),
      logs: const {},
      value: value,
      streak: 0,
      bestStreak: 0,
      week: const [],
      schedule: const HabitSchedule.daily(),
      archived: archived,
    );

void main() {
  test('today: timed tasks first, done ones counted but not listed, overflow line', () {
    final data = WidgetSnapshot.build(now: now, tasks: [
      Task(id: 1, title: 'Đi chợ', due: today),
      Task(id: 2, title: 'Gọi mẹ', due: DateTime(2026, 12, 3, 17), hasTime: true),
      Task(id: 3, title: 'Họp', due: DateTime(2026, 12, 3, 9), hasTime: true),
      Task(id: 4, title: 'Trả điện', due: today, completedAt: now),
      Task(id: 5, title: 'Quá hạn hôm qua', due: DateTime(2026, 12, 2)),
      Task(id: 6, title: 'Ngày mai', due: DateTime(2026, 12, 4)),
      Task(id: 7, title: 'Việc 5', due: today),
      Task(id: 8, title: 'Inbox', due: null),
    ], habits: [
      habit(1, 'Uống nước', value: 8, target: 8, unit: 'ly'),
      habit(2, 'Đọc sách', value: 5, target: 20, unit: 'trang'),
    ]);
    expect(data['day'], '2026-12-03');
    expect(data['date_label'], 'Thứ Năm, 3 tháng 12');
    // 6 tasks today (incl. overdue + done) + 2 habits; 1 task + 1 habit done.
    expect(data['progress'], '2/8 hoàn thành');
    expect(data['percent'], '25');
    expect(data['tasks']!.split('\n'), [
      '○  Họp · 09:00',
      '○  Gọi mẹ · 17:00',
      '○  Quá hạn hôm qua', // overdue before today's untimed tasks
      '○  Đi chợ',
      '+1 việc nữa',
    ]);
    expect(data['habits_summary'], '1/2');
    expect(data['habits']!.split('\n'), ['○  Đọc sách · 5/20 trang', '✓  Uống nước']);
  });

  test('empty and all-done states', () {
    final empty = WidgetSnapshot.build(now: now, tasks: const [], habits: [habit(1, 'Cũ', archived: true)]);
    expect(empty['progress'], 'Chưa có gì cho hôm nay');
    expect(empty['tasks'], 'Không có việc hôm nay');
    expect(empty['habits'], 'Hôm nay không có thói quen');
    expect(empty['habits_summary'], '');

    final done = WidgetSnapshot.build(now: now, tasks: [Task(id: 1, title: 'A', due: today, completedAt: now)], habits: const []);
    expect(done['tasks'], 'Xong hết việc hôm nay 🎉');
    expect(done['percent'], '100');
  });
}
