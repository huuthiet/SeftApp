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

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await Seed.defaults(this);
          if (seedDemoData) await Seed.demo(this);
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
