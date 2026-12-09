import 'package:drift/drift.dart' show OrderingTerm, Value, driftRuntimeOptions;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seft_app/data/db/database.dart';

import 'generated_migrations/schema.dart';

/// Upgrading must keep existing user data. Schemas are snapshots in
/// `drift_schemas/` (regenerate helpers with
/// `dart run drift_dev schema generate drift_schemas/ test/generated_migrations/`).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('v1 -> latest adds tasks.parent_id and keeps existing tasks', () async {
    final schema = await verifier.schemaAt(1);
    final old = GeneratedHelper().databaseForVersion(schema.newConnection(), 1);
    await old.customStatement(
      "INSERT INTO tasks (title, has_time, tags, priority, postponed_count, created_at) "
      "VALUES ('Việc cũ', 0, '[\"work\"]', 1, 2, 1764633600)",
    );
    await old.close();

    final db = AppDatabase(executor: schema.newConnection());
    await verifier.migrateAndValidate(db, 11);

    final rows = await db.select(db.tasks).get();
    expect(rows.single.title, 'Việc cũ');
    expect(rows.single.tags, ['work']);
    expect(rows.single.postponedCount, 2);
    expect(rows.single.parentId, isNull);

    // New column is usable after the upgrade.
    await db.into(db.tasks).insert(TasksCompanion.insert(title: 'Việc con', parentId: Value(rows.single.id)));
    expect(await db.select(db.tasks).get(), hasLength(2));
    await db.close();
  });

  test('v2 -> latest adds habits.paused_at and keeps habits & logs', () async {
    final schema = await verifier.schemaAt(2);
    final old = GeneratedHelper().databaseForVersion(schema.newConnection(), 2);
    await old.customStatement(
      "INSERT INTO habits (id, name, icon_key, target, unit, sort_order, archived, created_at) "
      "VALUES (1, 'Uống nước', 'water', 8, 'ly', 0, 0, 1764633600)",
    );
    await old.customStatement("INSERT INTO habit_logs (habit_id, day, value, skipped) VALUES (1, 1764633600, 8, 0)");
    await old.close();

    final db = AppDatabase(executor: schema.newConnection());
    await verifier.migrateAndValidate(db, 11);
    final h = await db.select(db.habits).getSingle();
    expect([h.name, h.target, h.unit, h.pausedAt], ['Uống nước', 8, 'ly', null]);
    expect(await db.select(db.habitLogs).get(), hasLength(1));
    await db.close();
  });

  test('v3 -> v4 adds category colors & transfer ids, keeps transactions', () async {
    final schema = await verifier.schemaAt(3);
    final old = GeneratedHelper().databaseForVersion(schema.newConnection(), 3);
    await old.customStatement("INSERT INTO accounts (id, name, initial_balance, sort_order, archived) VALUES (1, 'Tiền mặt', 0, 0, 0)");
    await old.customStatement(
      "INSERT INTO categories (id, name, icon_key, is_income, sort_order) VALUES (1, 'Ăn uống', 'food', 0, 0)",
    );
    await old.customStatement(
      "INSERT INTO transactions (amount, account_id, category_id, note, at) VALUES (-45000, 1, 1, 'phở', 1764633600)",
    );
    await old.close();

    final db = AppDatabase(executor: schema.newConnection());
    await verifier.migrateAndValidate(db, 11);
    final c = await db.select(db.categories).getSingle();
    expect([c.name, c.colorIndex], ['Ăn uống', null]);
    final t = await db.select(db.transactions).getSingle();
    expect([t.amount, t.note, t.transferId], [-45000, 'phở', null]);
    await db.close();
  });

  test('v4 -> v5 adds notes and moves #ghi-chú tasks into them', () async {
    final schema = await verifier.schemaAt(4);
    final old = GeneratedHelper().databaseForVersion(schema.newConnection(), 4);
    Future<void> task(String title, String tags, {String note = 'NULL', String parent = 'NULL'}) => old.customStatement(
          "INSERT INTO tasks (title, note, has_time, tags, priority, postponed_count, created_at, parent_id) "
          "VALUES ('$title', $note, 0, '$tags', 0, 0, 1764633600, $parent)",
        );
    await task('Ý tưởng app', '["ghi-chú"]');
    await task('Sách hay', '["ghi-chú"]', note: "'Atomic Habits'");
    await task('Mua sữa', '["nhà"]');
    await old.close();

    final db = AppDatabase(executor: schema.newConnection());
    await verifier.migrateAndValidate(db, 11);
    final notes = await (db.select(db.notes)..orderBy([(n) => OrderingTerm.asc(n.id)])).get();
    expect(notes.map((n) => n.body), ['Ý tưởng app', 'Sách hay\nAtomic Habits']);
    expect(notes.first.createdAt, DateTime.fromMillisecondsSinceEpoch(1764633600 * 1000));
    expect((await db.select(db.tasks).get()).map((t) => t.title), ['Mua sữa']);
    await db.close();
  });

  test('v5 -> v6 adds habits.reminder_minutes, keeps habits & notes', () async {
    final schema = await verifier.schemaAt(5);
    final old = GeneratedHelper().databaseForVersion(schema.newConnection(), 5);
    await old.customStatement(
      "INSERT INTO habits (id, name, icon_key, target, unit, sort_order, archived, created_at) "
      "VALUES (1, 'Đọc sách', 'book', 1, '', 0, 0, 1764633600)",
    );
    await old.customStatement("INSERT INTO notes (body, pinned, created_at, updated_at) VALUES ('Ý tưởng', 1, 1764633600, 1764633600)");
    await old.close();

    final db = AppDatabase(executor: schema.newConnection());
    await verifier.migrateAndValidate(db, 11);
    final h = await db.select(db.habits).getSingle();
    expect([h.name, h.reminderMinutes], ['Đọc sách', null]);
    await (db.update(db.habits)..where((x) => x.id.equals(1))).write(const HabitsCompanion(reminderMinutes: Value(1200)));
    expect((await db.select(db.habits).getSingle()).reminderMinutes, 1200);
    expect((await db.select(db.notes).getSingle()).pinned, isTrue);
    await db.close();
  });

  test('v6 -> v7 adds phase-2 tables and tasks.duration_minutes', () async {
    final schema = await verifier.schemaAt(6);
    final old = GeneratedHelper().databaseForVersion(schema.newConnection(), 6);
    await old.customStatement(
      "INSERT INTO tasks (title, has_time, tags, priority, postponed_count, created_at) VALUES ('Họp', 1, '[]', 0, 0, 1764633600)",
    );
    await old.close();

    final db = AppDatabase(executor: schema.newConnection());
    await verifier.migrateAndValidate(db, 11);
    final t = await db.select(db.tasks).getSingle();
    expect([t.title, t.durationMinutes], ['Họp', null]);
    await db.into(db.goals).insert(GoalsCompanion.insert(title: 'G', kind: 'manual', target: 1, startDate: DateTime(2026)));
    await db.into(db.dailyLogs).insert(DailyLogsCompanion.insert(day: DateTime(2026, 12, 3), mood: const Value(4)));
    expect(await db.select(db.goals).get(), hasLength(1));
    expect((await db.select(db.dailyLogs).getSingle()).mood, 4);
    await db.close();
  });

  test('v7 -> v8 adds focus sessions and module tables', () async {
    final schema = await verifier.schemaAt(7);
    final old = GeneratedHelper().databaseForVersion(schema.newConnection(), 7);
    await old.customStatement("INSERT INTO goals (title, kind, target, unit, start_date, habit_measure, manual_value, archived, created_at) "
        "VALUES ('G', 'manual', 1, '', 1764633600, 'days', 0, 0, 1764633600)");
    await old.close();

    final db = AppDatabase(executor: schema.newConnection());
    await verifier.migrateAndValidate(db, 11);
    expect((await db.select(db.goals).getSingle()).title, 'G');
    await db.into(db.books).insert(BooksCompanion.insert(title: 'Sách'));
    expect(await db.select(db.books).get(), hasLength(1));
    await db.close();
  });

  test('v8 -> v9 adds Google sync columns to events', () async {
    final schema = await verifier.schemaAt(8);
    final old = GeneratedHelper().databaseForVersion(schema.newConnection(), 8);
    await old.customStatement("INSERT INTO events (title, start, \"end\", all_day) VALUES ('Họp', 1764633600, 1764637200, 0)");
    await old.close();

    final db = AppDatabase(executor: schema.newConnection());
    await verifier.migrateAndValidate(db, 11);
    final e = await db.select(db.events).getSingle();
    expect([e.title, e.externalId, e.deletedAt], ['Họp', null, null]);
    await db.close();
  });

  test('v9 -> v10 adds habits.day_slots', () async {
    final schema = await verifier.schemaAt(9);
    final old = GeneratedHelper().databaseForVersion(schema.newConnection(), 9);
    await old.customStatement("INSERT INTO habits (name, reminder_minutes) VALUES ('Uống nước', 480)");
    await old.close();

    final db = AppDatabase(executor: schema.newConnection());
    await verifier.migrateAndValidate(db, 11);
    final h = await db.select(db.habits).getSingle();
    expect([h.name, h.reminderMinutes, h.daySlots], ['Uống nước', 480, null]);
    await db.close();
  });

  test('heals a database marked v10 that lacks habits.day_slots', () async {
    final schema = await verifier.schemaAt(9);
    final old = GeneratedHelper().databaseForVersion(schema.newConnection(), 9);
    await old.customStatement("INSERT INTO habits (name) VALUES ('Uống nước')");
    await old.customStatement('PRAGMA user_version = 10'); // upgrade "done", column missing
    await old.close();

    final db = AppDatabase(executor: schema.newConnection());
    await db.into(db.habits).insert(HabitsCompanion.insert(name: 'Thiền', daySlots: const Value('at:420')));
    final rows = await db.select(db.habits).get();
    expect(rows.map((h) => (h.name, h.daySlots)), [('Uống nước', null), ('Thiền', 'at:420')]);
    await db.close();
  });

  test('v9 -> v10 after healSchema already added the column does not fail', () async {
    // On web, a page with new code can attach to the worker's open v9 DB and
    // heal it (column added, user_version still 9). The real upgrade runs
    // later, when the worker reopens the DB.
    final schema = await verifier.schemaAt(9);
    final old = GeneratedHelper().databaseForVersion(schema.newConnection(), 9);
    await old.customStatement("INSERT INTO habits (name) VALUES ('Uống nước')");
    await old.customStatement('ALTER TABLE habits ADD COLUMN "day_slots" TEXT NULL');
    await old.customStatement("UPDATE habits SET day_slots = 'at:420'");
    await old.close();

    final db = AppDatabase(executor: schema.newConnection());
    await verifier.migrateAndValidate(db, 11);
    expect((await db.select(db.habits).getSingle()).daySlots, 'at:420');
    await db.close();
  });

  test('v10 -> v11 adds tasks.cancelled_at and keeps tasks', () async {
    final schema = await verifier.schemaAt(10);
    final old = GeneratedHelper().databaseForVersion(schema.newConnection(), 10);
    await old.customStatement("INSERT INTO tasks (title) VALUES ('Đi tập Gym')");
    await old.close();

    final db = AppDatabase(executor: schema.newConnection());
    await verifier.migrateAndValidate(db, 11);
    final t = await db.select(db.tasks).getSingle();
    expect([t.title, t.cancelledAt], ['Đi tập Gym', null]);
    await db.close();
  });

  test('v1 -> latest in one go', () async {
    final schema = await verifier.schemaAt(1);
    final db = AppDatabase(executor: schema.newConnection());
    await verifier.migrateAndValidate(db, 11);
    await db.close();
  });
}
