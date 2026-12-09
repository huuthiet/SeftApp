import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint;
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
        // Notification buttons write from a background isolate with its own
        // connection: wait for a lock instead of failing with "database is locked".
        native: DriftNativeOptions(setup: (db) => db.execute('PRAGMA busy_timeout = 5000;')),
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
  /// vehicles, bill splitting) · v9: Google Calendar sync columns on events ·
  /// v10: `habits.day_slots` · v11: `tasks.cancelled_at`.
  /// When bumping: dump the schema first (`dart run drift_dev schema dump
  /// lib/data/db/database.dart drift_schemas/`) and add a migration test.
  @override
  int get schemaVersion => 11;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await Seed.defaults(this);
          if (seedDemoData) await Seed.demo(this);
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await _addColumnIfMissing(m, tasks, tasks.parentId);
          }
          if (from < 3) {
            await _addColumnIfMissing(m, habits, habits.pausedAt);
          }
          if (from < 4) {
            await _addColumnIfMissing(m, categories, categories.colorIndex);
            await _addColumnIfMissing(m, transactions, transactions.transferId);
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
            await _addColumnIfMissing(m, habits, habits.reminderMinutes);
          }
          if (from < 7) {
            await _addColumnIfMissing(m, tasks, tasks.durationMinutes);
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
            await _addColumnIfMissing(m, events, events.externalId);
            await _addColumnIfMissing(m, events, events.updatedAt);
            await _addColumnIfMissing(m, events, events.syncedAt);
            await _addColumnIfMissing(m, events, events.deletedAt);
          }
          if (from < 10) {
            await _addColumnIfMissing(m, habits, habits.daySlots);
          }
          if (from < 11) {
            await _addColumnIfMissing(m, tasks, tasks.cancelledAt);
          }
        },
        beforeOpen: (details) async {
          // (healSchema below also covers a migration that was skipped.)
          await customStatement('PRAGMA foreign_keys = ON');
          await healSchema();
        },
      );

  /// Migrations may meet a column that [healSchema] already added (web
  /// shared worker, see there), so adding is idempotent.
  Future<void> _addColumnIfMissing(Migrator m, TableInfo table, GeneratedColumn column) async {
    final rows = await customSelect('PRAGMA table_info("${table.actualTableName}")').get();
    if (rows.any((r) => r.read<String>('name') == column.name)) return;
    await m.addColumn(table, column);
  }

  /// Self-heal: adds any table / column of the current schema that the
  /// stored database lacks. Only adds; never drops.
  ///
  /// Also called at every app start (`main`), not only on open: on web the
  /// database lives in a shared worker that stays open across reloads, so a
  /// page running new code can attach to a database the worker opened (and
  /// "migrated") with old code — `onUpgrade` / `beforeOpen` never run then.
  Future<void> healSchema() async {
    final m = createMigrator();
    for (final table in allTables) {
      final rows = await customSelect('PRAGMA table_info("${table.actualTableName}")').get();
      if (rows.isEmpty) {
        await m.createTable(table);
        continue;
      }
      final existing = {for (final r in rows) r.read<String>('name')};
      for (final column in table.$columns) {
        if (existing.contains(column.name)) continue;
        try {
          await m.addColumn(table, column);
        } catch (e) {
          // A NOT NULL column without default can't be added to old rows.
          debugPrint('Could not add ${table.actualTableName}.${column.name}: $e');
        }
      }
    }
  }
}
