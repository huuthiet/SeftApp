import 'package:drift/drift.dart';

import '../db/database.dart';
import '../models.dart';

class NoteRepository {
  NoteRepository(this._db);
  final AppDatabase _db;

  $NotesTable get _n => _db.notes;

  /// Pinned first, then most recently edited.
  Stream<List<Note>> watchAll() => (_db.select(_n)
        ..orderBy([(n) => OrderingTerm.desc(n.pinned), (n) => OrderingTerm.desc(n.updatedAt), (n) => OrderingTerm.desc(n.id)]))
      .watch()
      .map((rows) => rows.map(_toNote).toList());

  Future<Note?> byId(int id) async {
    final r = await (_db.select(_n)..where((n) => n.id.equals(id))).getSingleOrNull();
    return r == null ? null : _toNote(r);
  }

  Future<int> add(String body, {bool pinned = false}) {
    final now = DateTime.now();
    return _db.into(_n).insert(NotesCompanion.insert(
          body: body.trim(),
          pinned: Value(pinned),
          createdAt: Value(now),
          updatedAt: Value(now),
        ));
  }

  Future<void> update(int id, String body) => (_db.update(_n)..where((n) => n.id.equals(id)))
      .write(NotesCompanion(body: Value(body.trim()), updatedAt: Value(DateTime.now())));

  Future<void> setPinned(int id, bool pinned) =>
      (_db.update(_n)..where((n) => n.id.equals(id))).write(NotesCompanion(pinned: Value(pinned)));

  /// Returns the deleted row for undo.
  Future<NoteRow?> delete(int id) => _db.transaction(() async {
        final r = await (_db.select(_n)..where((n) => n.id.equals(id))).getSingleOrNull();
        if (r != null) await (_db.delete(_n)..where((n) => n.id.equals(id))).go();
        return r;
      });

  Future<void> restore(NoteRow row) => _db.into(_n).insert(row.toCompanion(true), mode: InsertMode.insertOrReplace);

  static Note _toNote(NoteRow r) =>
      Note(id: r.id, body: r.body, pinned: r.pinned, createdAt: r.createdAt, updatedAt: r.updatedAt);
}
