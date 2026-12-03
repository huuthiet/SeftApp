import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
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

  test('v1 -> v2 adds tasks.parent_id and keeps existing tasks', () async {
    final schema = await verifier.schemaAt(1);
    final old = GeneratedHelper().databaseForVersion(schema.newConnection(), 1);
    await old.customStatement(
      "INSERT INTO tasks (title, has_time, tags, priority, postponed_count, created_at) "
      "VALUES ('Việc cũ', 0, '[\"work\"]', 1, 2, 1764633600)",
    );
    await old.close();

    final db = AppDatabase(executor: schema.newConnection());
    await verifier.migrateAndValidate(db, 2);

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
}
