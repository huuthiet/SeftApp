import 'package:flutter_test/flutter_test.dart';
import 'package:seft_app/data/calendar.dart';
import 'package:seft_app/data/models.dart';
import 'package:seft_app/data/note_text.dart';
import 'package:seft_app/data/repositories/phase2_repository.dart';
import 'package:seft_app/data/settings.dart';
import 'package:seft_app/features/reminders/reminder_planner.dart';

void main() {
  final day = DateTime(2026, 12, 3);

  test('calendar day gathers events, tasks and bills; all-day first', () {
    final items = CalendarItems.forDay(
      day,
      events: [
        CalendarEvent(id: 1, title: 'Họp', start: DateTime(2026, 12, 3, 9), end: DateTime(2026, 12, 3, 10)),
        CalendarEvent(id: 2, title: 'Du lịch', start: DateTime(2026, 12, 2), end: DateTime(2026, 12, 5), allDay: true),
        CalendarEvent(id: 3, title: 'Hôm khác', start: DateTime(2026, 12, 4, 9), end: DateTime(2026, 12, 4, 10)),
      ],
      tasks: [
        Task(id: 1, title: 'Gọi mẹ', due: DateTime(2026, 12, 3, 17), hasTime: true, durationMinutes: 45),
        Task(id: 2, title: 'Đi chợ', due: day),
        Task(id: 3, title: 'Inbox'),
      ],
      recurrings: [
        Recurring(id: 1, name: 'Netflix', amount: -260000, frequency: RecurringFrequency.monthly, nextDue: day),
        Recurring(id: 2, name: 'Lương', amount: 1000, frequency: RecurringFrequency.monthly, nextDue: day),
      ],
    );
    expect(items.map((i) => i.title), ['Du lịch', 'Đi chợ', 'Netflix', 'Họp', 'Gọi mẹ']);
    final call = items.last;
    expect([call.startMinuteOn(day), call.endMinuteOn(day)], [17 * 60, 17 * 60 + 45]);
    expect(items.first.startMinuteOn(day), 0);
  });

  test('overlapping blocks are laid out in columns', () {
    CalendarItem it(int h1, int m1, int h2, int m2) => CalendarItem(
        kind: CalendarItemKind.event, id: 0, title: '', start: DateTime(2026, 12, 3, h1, m1), end: DateTime(2026, 12, 3, h2, m2));
    final cols = CalendarItems.columns([it(9, 0, 10, 0), it(9, 30, 11, 0), it(10, 0, 10, 30), it(14, 0, 15, 0)], day);
    expect(cols, [(0, 2), (1, 2), (0, 2), (0, 1)]);
  });

  test('note tags and plain previews', () {
    expect(noteTags('# Tiêu đề\nĐọc #sách và #Sách, #việc-nhà'), ['sách', 'việc-nhà']);
    expect(plainLine('## **Kế hoạch** tuần'), 'Kế hoạch tuần');
    expect(plainLine('- [x] Mua sữa'), 'Mua sữa');
    final n = Note(id: 1, body: '# Ý tưởng\n- một\n- hai #app', createdAt: day, updatedAt: day);
    expect([n.title, n.preview, n.tags], ['Ý tưởng', 'một\nhai #app', ['app']]);
  });

  test('review reminders: Sunday evening and the last evening of the month', () {
    const s = AppSettings(notificationsEnabled: true, taskReminders: false, dailyDigest: false, habitReminders: false, billReminders: false);
    final plan = ReminderPlanner.plan(now: DateTime(2026, 11, 26, 10), settings: s); // Thursday
    expect(plan.map((p) => (p.at, p.title, p.route)), [
      (DateTime(2026, 11, 29, 20), 'Review tuần', '/review'),
      (DateTime(2026, 11, 30, 20, 1), 'Review tháng 11', '/review?kind=month'),
    ]);
    expect(ReminderPlanner.plan(now: DateTime(2026, 11, 26), settings: s.copyWith(reviewReminder: false)), isEmpty);
  });
}
