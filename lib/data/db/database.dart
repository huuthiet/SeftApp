import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'seed.dart';
import 'tables.dart';

export 'tables.dart';

part 'database.g.dart';

@DriftDatabase(tables: [Tasks, Habits, HabitLogs, Accounts, Categories, Transactions, Recurrings, Notes,
  Goals,
  DailyLogs,
  Events,
  Reviews,
  FocusSessions,
  HealthEntries,
  Workouts,
  WorkoutSets,
  Decks,
  Flashcards,
  Books,
  ShoppingItems,
  Vehicles,
  VehicleLogs,
  SplitGroups,
  SplitExpenses,
])
class AppDatabase extends _$AppDatabase {
  /// [executor] lets tests pass an in-memory database.
  /// [seedDemoData] fills sample tasks/habits/transactions on first creation.
  AppDatabase({QueryExecutor? executor, this.seedDemoData = false}) : super(executor ?? _openConnection());

  final bool seedDemoData;

  static QueryExecutor _openConnection() => driftDatabase(
        name: 'seftapp',
        web: DriftWebOptions(
          sqlite3Wasm: Uri.parse('sqlite3.wasm'),
          driftWorker: Uri.parse('drift_worker.js'),
        ),
      );

  /// v1: initial schema · v2: `tasks.parent_id` (subtasks) ·
  /// v3: `habits.paused_at` · v4: `categories.color_index`,
  /// `transactions.transfer_id` · v5: `notes` table (old "#ghi-chú" tasks
  /// are moved into it) · v6: `habits.reminder_minutes` · v7: goals,
  /// daily_logs, events, reviews, `tasks.duration_minutes` · v8: focus
  /// sessions + optional modules (health, gym, flashcards, books, shopping,
  /// vehicles, bill splitting) · v9: Google Calendar sync columns on events.
  /// When bumping: dump the schema first (`dart run drift_dev schema dump
  /// lib/data/db/database.dart drift_schemas/`) and add a migration test.
  @override
  int get schemaVersion => 9;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await Seed.defaults(this);
          if (seedDemoData) await Seed.demo(this);
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(tasks, tasks.parentId);
          }
          if (from < 3) {
            await m.addColumn(habits, habits.pausedAt);
          }
          if (from < 4) {
            await m.addColumn(categories, categories.colorIndex);
            await m.addColumn(transactions, transactions.transferId);
          }
          if (from < 5) {
            await m.createTable(notes);
            // Quick Add used to store notes as tasks tagged #ghi-chú.
            const tagged = "tags LIKE '%\"ghi-chú\"%' AND parent_id IS NULL";
            await customStatement(
              "INSERT INTO notes (body, pinned, created_at, updated_at) "
              "SELECT CASE WHEN note IS NULL OR TRIM(note) = '' THEN title ELSE title || char(10) || note END, "
              "0, created_at, created_at FROM tasks WHERE $tagged",
            );
            await customStatement('DELETE FROM tasks WHERE $tagged');
          }
          if (from < 6) {
            await m.addColumn(habits, habits.reminderMinutes);
          }
          if (from < 7) {
            await m.addColumn(tasks, tasks.durationMinutes);
            await m.createTable(goals);
            await m.createTable(dailyLogs);
            await m.createTable(events);
            await m.createTable(reviews);
          }
          if (from < 8) {
            for (final TableInfo t in [focusSessions, healthEntries, workouts, workoutSets, decks, flashcards, books, shoppingItems, vehicles, vehicleLogs, splitGroups, splitExpenses]) {
              await m.createTable(t);
            }
          }
          // Only when `events` already existed (from v7); a fresh createTable
          // above already has these columns.
          if (from >= 7 && from < 9) {
            await m.addColumn(events, events.externalId);
            await m.addColumn(events, events.updatedAt);
            await m.addColumn(events, events.syncedAt);
            await m.addColumn(events, events.deletedAt);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
