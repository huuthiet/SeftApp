import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'seed.dart';
import 'tables.dart';

export 'tables.dart';

part 'database.g.dart';

@DriftDatabase(tables: [Tasks, Habits, HabitLogs, Accounts, Categories, Transactions, Recurrings])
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
  /// `transactions.transfer_id`.
  /// When bumping: dump the schema first (`dart run drift_dev schema dump
  /// lib/data/db/database.dart drift_schemas/`) and add a migration test.
  @override
  int get schemaVersion => 4;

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
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
