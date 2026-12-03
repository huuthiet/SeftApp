import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/calendar/v3.dart' as gcal;
import 'package:seft_app/data/calendar_sync.dart';
import 'package:seft_app/data/db/database.dart';
import 'package:seft_app/data/repositories/phase2_repository.dart';
import 'package:seft_app/features/calendar/google_calendar_sync.dart';

void main() {
  late AppDatabase db;
  late EventRepository repo;
  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(executor: NativeDatabase.memory());
    repo = EventRepository(db);
  });
  tearDown(() => db.close());

  test('deleting: local-only events go at once, synced ones become tombstones', () async {
    final a = await repo.add(title: 'Chỉ trên máy', start: DateTime(2026, 12, 5, 9), end: DateTime(2026, 12, 5, 10));
    final b = await repo.add(title: 'Đã đồng bộ', start: DateTime(2026, 12, 5, 11), end: DateTime(2026, 12, 5, 12));
    await repo.markSynced(b, 'g1');
    await repo.delete(a);
    await repo.delete(b);
    expect(await repo.watchRange(DateTime(2026, 12), DateTime(2027)).first, isEmpty);
    final all = await repo.allForSync();
    expect(all.single.externalId, 'g1');
    expect(all.single.deletedAt, isNotNull);
  });

  test('edits after a sync are detected; remote saves are marked synced', () async {
    final id = await repo.add(title: 'Họp', start: DateTime(2026, 12, 5, 9), end: DateTime(2026, 12, 5, 10));
    expect((await repo.allForSync()).single.changedSinceSync, isTrue);
    await repo.markSynced(id, 'g1');
    expect((await repo.allForSync()).single.changedSinceSync, isFalse);
    await Future<void>.delayed(const Duration(seconds: 1)); // timestamps have second precision
    await repo.update(id, title: 'Họp sớm', start: DateTime(2026, 12, 5, 8), end: DateTime(2026, 12, 5, 9));
    expect((await repo.allForSync()).single.changedSinceSync, isTrue);

    await repo.saveFromRemote(
      RemoteEvent(
        id: 'g2',
        updated: DateTime(2026, 12, 1),
        event: SyncEvent(title: 'Sinh nhật', start: DateTime(2026, 12, 7), end: DateTime(2026, 12, 8), allDay: true),
      ),
    );
    final pulled = (await repo.allForSync()).firstWhere((e) => e.externalId == 'g2');
    expect([pulled.event.title, pulled.event.allDay, pulled.changedSinceSync], ['Sinh nhật', true, false]);
  });

  test('Google event mapping: timed, all-day, cancelled', () {
    final timed = GoogleCalendarController.toRemote(gcal.Event(
      id: 'a',
      summary: ' Họp ',
      updated: DateTime.utc(2026, 12, 1, 3),
      start: gcal.EventDateTime(dateTime: DateTime.utc(2026, 12, 5, 2)),
      end: gcal.EventDateTime(dateTime: DateTime.utc(2026, 12, 5, 3)),
    ))!;
    expect([timed.event.title, timed.event.allDay, timed.event.start], ['Họp', false, DateTime.utc(2026, 12, 5, 2).toLocal()]);

    final allDay = GoogleCalendarController.toRemote(gcal.Event(
      id: 'b',
      start: gcal.EventDateTime(date: DateTime(2026, 12, 7)),
      end: gcal.EventDateTime(date: DateTime(2026, 12, 8)),
    ))!;
    expect([allDay.event.title, allDay.event.allDay, allDay.event.start, allDay.event.end],
        ['(Không tên)', true, DateTime(2026, 12, 7), DateTime(2026, 12, 8)]);

    expect(GoogleCalendarController.toRemote(gcal.Event(id: 'c', status: 'cancelled'))!.cancelled, isTrue);
    expect(GoogleCalendarController.toRemote(gcal.Event(summary: 'no id')), isNull);

    final back = GoogleCalendarController.toGoogle(allDay.event);
    expect([back.start!.date, back.end!.date, back.start!.dateTime], [DateTime(2026, 12, 7), DateTime(2026, 12, 8), null]);
    final backTimed = GoogleCalendarController.toGoogle(timed.event);
    expect(backTimed.start!.dateTime!.isUtc, isTrue);
  });
}
