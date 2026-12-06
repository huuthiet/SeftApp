/// Decides which local notifications to schedule. Pure: given the data and
/// settings it returns the full plan; the scheduler replaces whatever was
/// scheduled before. Re-planning whenever data changes is what keeps habit
/// reminders quiet once the habit is done.
library;

import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../data/models.dart';
import '../../data/settings.dart';

enum ReminderChannel { tasks, habits, bills, review }

/// What the "done" button on a notification does (none: no buttons).
enum ReminderAction { none, habit, task }

class PlannedReminder {
  const PlannedReminder({
    required this.at,
    required this.channel,
    required this.title,
    required this.body,
    required this.route,
    this.action = ReminderAction.none,
    this.doneLabel,
  });
  final DateTime at;
  final ReminderChannel channel;
  final String title;
  final String body;

  /// go_router location opened when the notification is tapped.
  final String route;

  /// Buttons shown on the notification: [doneLabel] ("✓ Đã xong", "+1 cốc")
  /// and "Để sau". Handled in the background, without opening the app.
  final ReminderAction action;
  final String? doneLabel;

  /// Id of the habit / task in [route] ("/habit/5" → 5).
  int? get entityId => int.tryParse(route.split('/').last.split('?').first);

  Map<String, Object?> toJson() => {
        'at': at.toIso8601String(),
        'channel': channel.name,
        'title': title,
        'body': body,
        'route': route,
        'action': action.name,
        'doneLabel': doneLabel,
      };

  static PlannedReminder? fromJson(Object? j) {
    if (j is! Map) return null;
    final at = DateTime.tryParse('${j['at']}');
    final channel = ReminderChannel.values.where((c) => c.name == j['channel']).firstOrNull;
    if (at == null || channel == null || j['title'] is! String || j['route'] is! String) return null;
    return PlannedReminder(
      at: at,
      channel: channel,
      title: j['title'] as String,
      body: j['body'] as String? ?? '',
      route: j['route'] as String,
      action: ReminderAction.values.where((a) => a.name == j['action']).firstOrNull ?? ReminderAction.none,
      doneLabel: j['doneLabel'] as String?,
    );
  }

  @override
  String toString() => '${at.toIso8601String()} [$channel] $title — $body${doneLabel == null ? '' : ' [$doneLabel]'}';
}

/// What "done" from a habit reminder logs: [step] more (null = the whole
/// day's target) and the button label.
({int? step, String label}) habitQuickDone(Habit h) {
  if (!h.slots.isOnce && h.slots.count > 0) {
    final step = (h.target / h.slots.count).ceil().clamp(1, h.target);
    return (step: step, label: h.kind == HabitKind.check || h.unit == 'lần' ? '✓ Xong lần này' : '✓ +$step ${h.unit}');
  }
  if (h.kind == HabitKind.count && h.target > 1) return (step: 1, label: '✓ +1 ${h.unit}');
  return (step: null, label: '✓ Đã xong');
}

abstract final class ReminderPlanner {
  /// iOS keeps at most 64 pending notifications; stay below.
  static const maxPending = 60;

  /// Days ahead planned for habits done several times a day.
  static const slotDays = 2;

  static List<PlannedReminder> plan({
    required DateTime now,
    required AppSettings settings,
    List<Task> tasks = const [],
    List<Habit> habits = const [],
    List<Recurring> recurrings = const [],
    int days = 7,
    DateTime? focusEndsAt,
    String focusTitle = 'Hết phiên tập trung',
    List<PlannedReminder> snoozed = const [],
  }) {
    if (!settings.notificationsEnabled) return const [];
    final t0 = dayOf(now);
    final horizon = addDays(t0, days);
    final out = <PlannedReminder>[];
    DateTime at(DateTime day, int minutes) => DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
    final open = tasks.where((t) => !t.done && t.due != null).toList();

    // Timed tasks.
    if (settings.taskReminders) {
      for (final t in open.where((t) => t.hasTime)) {
        final when = t.due!.subtract(Duration(minutes: settings.taskLeadMinutes));
        if (!when.isAfter(now) || !when.isBefore(horizon)) continue;
        out.add(PlannedReminder(
          at: when,
          channel: ReminderChannel.tasks,
          title: t.title,
          body: settings.taskLeadMinutes == 0 ? 'Đến giờ · ${formatTime(t.due!)}' : 'Lúc ${formatTime(t.due!)} (còn ${settings.taskLeadMinutes} phút)',
          route: '/task/${t.id}',
          action: ReminderAction.task,
          doneLabel: '✓ Hoàn thành',
        ));
      }
    }

    // Morning digest of each day's tasks.
    if (settings.dailyDigest) {
      for (var i = 0; i < days; i++) {
        final day = addDays(t0, i);
        final when = at(day, settings.digestMinutes);
        if (!when.isAfter(now)) continue;
        final list = open.where((t) => dayOf(t.due!) == day).toList()
          ..sort((a, b) => (a.hasTime ? a.due! : day).compareTo(b.hasTime ? b.due! : day));
        if (list.isEmpty) continue;
        final names = list.take(3).map((t) => t.hasTime ? '${t.title} (${formatTime(t.due!)})' : t.title).join(', ');
        out.add(PlannedReminder(
          at: when,
          channel: ReminderChannel.tasks,
          title: 'Hôm nay có ${list.length} việc',
          body: list.length > 3 ? '$names, …' : names,
          route: '/tasks',
        ));
      }
    }

    // Habits at their own time, skipped when done / skipped / not expected.
    if (settings.habitReminders) {
      // Several times a day: one reminder per slot, quiet once that slot's
      // share is done. Only today and tomorrow (re-planned on every change and
      // app start) so they don't eat the notification budget.
      for (final h in habits.where((h) => h.active && !h.slots.isOnce && h.slots.remind)) {
        final slots = h.slots.minutes;
        for (var i = 0; i < days && i < slotDays; i++) {
          final day = addDays(t0, i);
          if (!h.schedule.showOn(day) || day.isBefore(dayOf(h.createdAt))) continue;
          final log = h.logs[day];
          if (log != null && (log.skipped || log.value >= h.target)) continue;
          if (h.schedule.isWeekly && startOfWeek(day) == startOfWeek(t0) && h.weekDone >= h.schedule.times) continue;
          final value = log?.value ?? 0;
          for (final (k, m) in slots.indexed) {
            final when = at(day, m);
            if (!when.isAfter(now) || value >= h.slots.expectedBy(k, h.target)) continue;
            out.add(PlannedReminder(
              at: when,
              channel: ReminderChannel.habits,
              title: h.name,
              body: 'Lần ${k + 1}/${slots.length} · ${DaySlots.hm(m)}${value > 0 ? ' · đã làm $value/${h.target} ${h.unit}' : ''}',
              route: '/habit/${h.id}',
              action: ReminderAction.habit,
              doneLabel: habitQuickDone(h).label,
            ));
          }
        }
      }
      for (final h in habits.where((h) => h.active && h.slots.isOnce && h.reminderMinutes != null)) {
        for (var i = 0; i < days; i++) {
          final day = addDays(t0, i);
          final when = at(day, h.reminderMinutes!);
          if (!when.isAfter(now) || !h.schedule.showOn(day)) continue;
          if (day.isBefore(dayOf(h.createdAt))) continue;
          final log = h.logs[day];
          if (log != null && (log.skipped || log.value >= h.target)) continue;
          // "N times per week": stop once this week's quota is met.
          if (h.schedule.isWeekly && startOfWeek(day) == startOfWeek(t0) && h.weekDone >= h.schedule.times) continue;
          final progress = i == 0 && h.kind != HabitKind.check && h.value > 0 ? ' · ${h.value}/${h.target} ${h.unit}' : '';
          out.add(PlannedReminder(
            at: when,
            channel: ReminderChannel.habits,
            title: h.name,
            body: h.streak > 0 && i == 0 ? 'Giữ chuỗi ${h.streak} ${h.streakUnit}$progress' : 'Đến giờ rồi$progress',
            route: '/habit/${h.id}',
            action: ReminderAction.habit,
            doneLabel: habitQuickDone(h).label,
          ));
        }
      }
    }

    // Bills: N days before the next due date, at the bill time.
    if (settings.billReminders) {
      for (final r in recurrings.where((r) => r.active && !r.isIncome)) {
        final due = dayOf(r.nextDue);
        final when = at(addDays(due, -settings.billDaysBefore), settings.billMinutes);
        if (!when.isAfter(now) || !when.isBefore(horizon)) continue;
        final dayText = settings.billDaysBefore == 0 ? 'hôm nay' : formatDayInSentence(due, now: when);
        out.add(PlannedReminder(
          at: when,
          channel: ReminderChannel.bills,
          title: '${r.name} · ${formatVnd(r.amount.abs())}',
          body: r.autoRenew ? 'Tự động ghi $dayText' : 'Đến hạn $dayText',
          route: '/finance/recurring',
        ));
      }
    }

    // A running Pomodoro.
    if (focusEndsAt != null && focusEndsAt.isAfter(now)) {
      out.add(PlannedReminder(at: focusEndsAt, channel: ReminderChannel.tasks, title: focusTitle, body: 'Nghỉ một chút nhé', route: '/focus'));
    }

    // Review: Sunday evening (week) and the month's last evening.
    if (settings.reviewReminder) {
      for (var i = 0; i < days; i++) {
        final day = addDays(t0, i);
        final when = at(day, 20 * 60);
        if (!when.isAfter(now)) continue;
        if (day.weekday == DateTime.sunday) {
          out.add(PlannedReminder(
            at: when,
            channel: ReminderChannel.review,
            title: 'Review tuần',
            body: 'Nhìn lại tuần này và chọn ưu tiên tuần tới',
            route: '/review',
          ));
        }
        if (addDays(day, 1).month != day.month) {
          out.add(PlannedReminder(
            at: when.add(const Duration(minutes: 1)),
            channel: ReminderChannel.review,
            title: 'Review tháng ${day.month}',
            body: 'Tổng kết tháng: việc, thói quen, chi tiêu, tâm trạng',
            route: '/review?kind=month',
          ));
        }
      }
    }

    // "Để sau": asked again later, unless done in the meantime.
    for (final p in snoozed) {
      if (!p.at.isAfter(now)) continue;
      final id = p.entityId;
      if (p.action == ReminderAction.task) {
        final t = tasks.where((t) => t.id == id).firstOrNull;
        if (t == null || t.done || !settings.taskReminders) continue;
      } else if (p.action == ReminderAction.habit) {
        final h = habits.where((h) => h.id == id).firstOrNull;
        if (h == null || !h.active || !settings.habitReminders) continue;
        final log = h.logs[dayOf(p.at)];
        if (log != null && (log.skipped || log.value >= h.target)) continue;
      }
      out.add(p);
    }

    out.sort((a, b) => a.at.compareTo(b.at));
    return out.length > maxPending ? out.sublist(0, maxPending) : out;
  }
}
