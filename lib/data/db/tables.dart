import 'dart:convert';

import 'package:drift/drift.dart';

/// Stores `List<String>` as a JSON array in a TEXT column.
class StringListConverter extends TypeConverter<List<String>, String> {
  const StringListConverter();

  @override
  List<String> fromSql(String fromDb) => (jsonDecode(fromDb) as List).cast<String>();

  @override
  String toSql(List<String> value) => jsonEncode(value);
}

// ---------------------------------------------------------------------------
// Tasks
// ---------------------------------------------------------------------------

@DataClassName('TaskRow')
class Tasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get note => text().nullable()();

  /// Due date. When [hasTime] is false only the date part is meaningful.
  DateTimeColumn get due => dateTime().nullable()();
  BoolColumn get hasTime => boolean().withDefault(const Constant(false))();
  TextColumn get tags => text().withDefault(const Constant('[]')).map(const StringListConverter())();

  /// 0 = none, 1 = highest (P1) … 3 = lowest (P3).
  IntColumn get priority => integer().withDefault(const Constant(0))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  IntColumn get postponedCount => integer().withDefault(const Constant(0))();

  // Measured task, e.g. "8/20 trang".
  IntColumn get measureCurrent => integer().nullable()();
  IntColumn get measureTarget => integer().nullable()();
  TextColumn get measureUnit => text().nullable()();

  /// Recurrence rule, see `Recurrence` (e.g. "daily", "weekly:1,3,5", "monthly").
  TextColumn get recurrence => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Parent task for subtasks (schema v2). Deleting a parent deletes its subtasks.
  IntColumn get parentId => integer().nullable().references(Tasks, #id, onDelete: KeyAction.cascade)();

  /// Length of the time block in the calendar (schema v7); null = 30 min.
  IntColumn get durationMinutes => integer().nullable()();

  /// Set when the task was cancelled (schema v11): kept, out of the active
  /// lists, shown under "Đã huỷ" and restorable — unlike delete.
  DateTimeColumn get cancelledAt => dateTime().nullable()();
}

// ---------------------------------------------------------------------------
// Habits
// ---------------------------------------------------------------------------

@DataClassName('HabitRow')
class Habits extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();

  /// Key into `IconRegistry`.
  TextColumn get iconKey => text().withDefault(const Constant('check'))();

  /// Daily goal: 1 for yes/no habits, otherwise a quantity (8 ly, 30 phút…).
  IntColumn get target => integer().withDefault(const Constant(1))();
  TextColumn get unit => text().withDefault(const Constant(''))();

  /// Schedule, see `HabitSchedule`: null = every day, "weekdays:1,3,5",
  /// "weekly:3" (3 times per week), "every:2:d:2026-12-03" (every 2 days).
  TextColumn get schedule => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Set while the habit is paused (schema v3). Paused days are back-filled
  /// as skipped on resume so the streak survives.
  DateTimeColumn get pausedAt => dateTime().nullable()();

  /// Daily reminder time in minutes after midnight (schema v6); null = none.
  IntColumn get reminderMinutes => integer().nullable()();

  /// Times within the day (schema v10), see `DaySlots`: null = once a day,
  /// "every:120:480-1320", "at:420,720,1260".
  TextColumn get daySlots => text().nullable()();
}

@DataClassName('HabitLogRow')
class HabitLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get habitId => integer().references(Habits, #id, onDelete: KeyAction.cascade)();

  /// Local midnight of the logged day.
  DateTimeColumn get day => dateTime()();
  IntColumn get value => integer().withDefault(const Constant(0))();

  /// Skipped with a reason — keeps the streak alive.
  BoolColumn get skipped => boolean().withDefault(const Constant(false))();
  TextColumn get note => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {habitId, day},
      ];
}

// ---------------------------------------------------------------------------
// Finance
// ---------------------------------------------------------------------------

@DataClassName('AccountRow')
class Accounts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get initialBalance => integer().withDefault(const Constant(0))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

@DataClassName('CategoryRow')
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get iconKey => text().withDefault(const Constant('other'))();
  BoolColumn get isIncome => boolean().withDefault(const Constant(false))();

  /// Monthly budget in VND; null = no budget.
  IntColumn get monthlyBudget => integer().nullable()();

  /// Comma-separated quick-add keywords (step 5), e.g. "ăn,cơm,phở".
  TextColumn get keywords => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  /// Slot 0..7 in the categorical palette (`AppColors.series`); null =
  /// default (schema v4). Stored as a slot so light/dark pick their own step.
  IntColumn get colorIndex => integer().nullable()();
}

@DataClassName('TxnRow')
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// VND. Negative = expense, positive = income.
  IntColumn get amount => integer()();
  IntColumn get accountId => integer().references(Accounts, #id)();
  IntColumn get categoryId => integer().nullable().references(Categories, #id, onDelete: KeyAction.setNull)();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get at => dateTime()();
  IntColumn get recurringId => integer().nullable().references(Recurrings, #id, onDelete: KeyAction.setNull)();

  /// Both legs of a transfer between accounts share this id (the id of the
  /// outgoing leg). Transfers are excluded from income/expense (schema v4).
  IntColumn get transferId => integer().nullable()();
}

/// Recurring bills / income (rent, Netflix, salary…).
@DataClassName('RecurringRow')
class Recurrings extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();

  /// VND. Negative = expense.
  IntColumn get amount => integer()();
  IntColumn get accountId => integer().nullable().references(Accounts, #id, onDelete: KeyAction.setNull)();
  IntColumn get categoryId => integer().nullable().references(Categories, #id, onDelete: KeyAction.setNull)();

  /// "monthly" | "yearly" | "weekly".
  TextColumn get frequency => text().withDefault(const Constant('monthly'))();
  DateTimeColumn get nextDue => dateTime()();
  BoolColumn get autoRenew => boolean().withDefault(const Constant(false))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
}

// ---------------------------------------------------------------------------
// Notes (schema v5)
// ---------------------------------------------------------------------------

/// Free-form notes from Quick Add ("note: …") or the notes screen.
@DataClassName('NoteRow')
class Notes extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get body => text()();
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

// ---------------------------------------------------------------------------
// Phase 2 (schema v7): goals, daily log, calendar events, reviews
// ---------------------------------------------------------------------------

/// A goal measured by a habit, tasks with a tag, an account balance, or
/// manual updates. See `GoalProgress`.
@DataClassName('GoalRow')
class Goals extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();

  /// "Why this matters" — shown again when falling behind.
  TextColumn get why => text().nullable()();

  /// "habit" | "task" | "money" | "manual".
  TextColumn get kind => text()();
  IntColumn get target => integer()();
  TextColumn get unit => text().withDefault(const Constant(''))();
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get deadline => dateTime().nullable()();

  IntColumn get habitId => integer().nullable().references(Habits, #id, onDelete: KeyAction.setNull)();

  /// For habit goals: "days" (done days) or "sum" (sum of logged values).
  TextColumn get habitMeasure => text().withDefault(const Constant('days'))();

  /// For task goals: completed tasks carrying this tag.
  TextColumn get tag => text().nullable()();
  IntColumn get accountId => integer().nullable().references(Accounts, #id, onDelete: KeyAction.setNull)();
  IntColumn get manualValue => integer().withDefault(const Constant(0))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// One row per day: mood & energy (1–5) and the journal.
@DataClassName('DailyLogRow')
class DailyLogs extends Table {
  /// Local midnight.
  DateTimeColumn get day => dateTime()();
  IntColumn get mood => integer().nullable()();
  IntColumn get energy => integer().nullable()();
  TextColumn get grateful => text().nullable()();
  TextColumn get wentWell => text().nullable()();
  TextColumn get improve => text().nullable()();
  TextColumn get journal => text().nullable()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {day};
}

/// Local calendar events.
@DataClassName('EventRow')
class Events extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  DateTimeColumn get start => dateTime()();
  DateTimeColumn get end => dateTime()();
  BoolColumn get allDay => boolean().withDefault(const Constant(false))();
  TextColumn get note => text().nullable()();

  // Google Calendar sync (schema v9).
  /// Google event id once synced.
  TextColumn get externalId => text().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  DateTimeColumn get syncedAt => dateTime().nullable()();

  /// Deleted locally but not yet on Google (tombstone).
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

/// Weekly / monthly review answers (numbers are computed live).
@DataClassName('ReviewRow')
class Reviews extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// "week" | "month".
  TextColumn get kind => text()();
  DateTimeColumn get periodStart => dateTime()();
  TextColumn get good => text().withDefault(const Constant(''))();
  TextColumn get bad => text().withDefault(const Constant(''))();
  TextColumn get next => text().withDefault(const Constant(''))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column>> get uniqueKeys => [
        {kind, periodStart},
      ];
}

// ---------------------------------------------------------------------------
// Phase 3 (schema v8): focus sessions + optional modules
// ---------------------------------------------------------------------------

/// A Pomodoro / focus session, optionally for a task. Title and tags are
/// copied so stats survive deleting the task.
@DataClassName('FocusSessionRow')
class FocusSessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get taskId => integer().nullable().references(Tasks, #id, onDelete: KeyAction.setNull)();
  TextColumn get label => text().withDefault(const Constant(''))();
  TextColumn get tags => text().withDefault(const Constant('[]')).map(const StringListConverter())();
  DateTimeColumn get start => dateTime()();
  IntColumn get minutes => integer()();
  IntColumn get plannedMinutes => integer()();

  /// Ran to the end (false = stopped early).
  BoolColumn get completed => boolean().withDefault(const Constant(true))();
}

/// Health: weight (kg), sleep (hours)… one value per metric per entry.
@DataClassName('HealthEntryRow')
class HealthEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get day => dateTime()();

  /// "weight" | "sleep".
  TextColumn get metric => text()();
  RealColumn get value => real()();
  TextColumn get note => text().nullable()();
}

@DataClassName('WorkoutRow')
class Workouts extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get day => dateTime()();
  TextColumn get note => text().nullable()();
}

@DataClassName('WorkoutSetRow')
class WorkoutSets extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get workoutId => integer().references(Workouts, #id, onDelete: KeyAction.cascade)();
  TextColumn get exercise => text()();
  IntColumn get reps => integer()();
  RealColumn get weight => real().withDefault(const Constant(0))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

@DataClassName('DeckRow')
class Decks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
}

/// Flashcard with SM-2 scheduling state.
@DataClassName('CardRow')
class Flashcards extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get deckId => integer().references(Decks, #id, onDelete: KeyAction.cascade)();
  TextColumn get front => text()();
  TextColumn get back => text()();
  RealColumn get ease => real().withDefault(const Constant(2.5))();
  IntColumn get intervalDays => integer().withDefault(const Constant(0))();
  IntColumn get reps => integer().withDefault(const Constant(0))();
  IntColumn get lapses => integer().withDefault(const Constant(0))();
  DateTimeColumn get due => dateTime()();
}

@DataClassName('BookRow')
class Books extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get author => text().withDefault(const Constant(''))();

  /// "want" | "reading" | "done".
  TextColumn get status => text().withDefault(const Constant('want'))();
  IntColumn get pages => integer().nullable()();
  IntColumn get currentPage => integer().withDefault(const Constant(0))();
  DateTimeColumn get startedAt => dateTime().nullable()();
  DateTimeColumn get finishedAt => dateTime().nullable()();

  /// 1–5, null = not rated.
  IntColumn get rating => integer().nullable()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('ShoppingItemRow')
class ShoppingItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get list => text().withDefault(const Constant('Đi chợ'))();
  TextColumn get name => text()();
  TextColumn get qty => text().withDefault(const Constant(''))();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('VehicleRow')
class Vehicles extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

/// Fuel / service / other cost for a vehicle; linked to its transaction.
@DataClassName('VehicleLogRow')
class VehicleLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get vehicleId => integer().references(Vehicles, #id, onDelete: KeyAction.cascade)();

  /// "fuel" | "service" | "other".
  TextColumn get kind => text()();
  DateTimeColumn get day => dateTime()();
  IntColumn get odometer => integer().nullable()();
  RealColumn get liters => real().nullable()();
  IntColumn get cost => integer()();
  TextColumn get note => text().nullable()();
  IntColumn get txnId => integer().nullable().references(Transactions, #id, onDelete: KeyAction.setNull)();
}

@DataClassName('SplitGroupRow')
class SplitGroups extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();

  /// Member names; "Tôi" is always the first.
  TextColumn get members => text().map(const StringListConverter())();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

@DataClassName('SplitExpenseRow')
class SplitExpenses extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get groupId => integer().references(SplitGroups, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  IntColumn get amount => integer()();
  TextColumn get payer => text()();

  /// Members sharing equally.
  TextColumn get participants => text().map(const StringListConverter())();
  DateTimeColumn get day => dateTime()();

  /// A settlement ("A trả B") rather than a shared expense.
  BoolColumn get settlement => boolean().withDefault(const Constant(false))();
}
