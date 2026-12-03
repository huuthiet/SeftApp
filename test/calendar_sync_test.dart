import 'package:flutter_test/flutter_test.dart';
import 'package:seft_app/data/calendar_sync.dart';

void main() {
  final from = DateTime(2026, 11, 1), to = DateTime(2027, 1, 1);
  final t0 = DateTime(2026, 12, 1, 10);
  SyncEvent ev(String title, [int day = 5]) => SyncEvent(title: title, start: DateTime(2026, 12, day, 9), end: DateTime(2026, 12, day, 10));

  List<String> describe(List<SyncAction> a) => [
        for (final x in a)
          switch (x) {
            PullNew(:final remote) => 'pullNew ${remote.id}',
            PullUpdate(:final localId) => 'pullUpdate $localId',
            DeleteLocal(:final localId) => 'deleteLocal $localId',
            PushNew(:final local) => 'pushNew ${local.id}',
            PushUpdate(:final local) => 'pushUpdate ${local.id}',
            DeleteRemote(:final local) => 'deleteRemote ${local.id}',
          },
      ];

  test('first sync: pull Google events, push local ones', () {
    final plan = CalendarSyncPlanner.plan(
      local: [LocalEvent(id: 1, event: ev('Họp'), updatedAt: t0)],
      remote: [RemoteEvent(id: 'g1', event: ev('Sinh nhật'), updated: t0)],
      from: from,
      to: to,
    );
    expect(describe(plan), ['pullNew g1', 'pushNew 1']);
  });

  test('changed only on one side', () {
    final synced = DateTime(2026, 12, 2);
    final plan = CalendarSyncPlanner.plan(
      local: [
        // edited here after the last sync
        LocalEvent(id: 1, event: ev('A'), externalId: 'g1', updatedAt: DateTime(2026, 12, 3), syncedAt: synced),
        // untouched here, edited on Google
        LocalEvent(id: 2, event: ev('B'), externalId: 'g2', updatedAt: synced, syncedAt: synced),
        // untouched on both sides
        LocalEvent(id: 3, event: ev('C'), externalId: 'g3', updatedAt: synced, syncedAt: synced),
      ],
      remote: [
        RemoteEvent(id: 'g1', event: ev('A'), updated: DateTime(2026, 12, 1)),
        RemoteEvent(id: 'g2', event: ev('B2'), updated: DateTime(2026, 12, 4)),
        RemoteEvent(id: 'g3', event: ev('C'), updated: DateTime(2026, 12, 1)),
      ],
      from: from,
      to: to,
    );
    expect(describe(plan), ['pushUpdate 1', 'pullUpdate 2']);
  });

  test('changed on both sides: the later edit wins', () {
    final synced = DateTime(2026, 12, 2);
    final plan = CalendarSyncPlanner.plan(
      local: [
        LocalEvent(id: 1, event: ev('A'), externalId: 'g1', updatedAt: DateTime(2026, 12, 3), syncedAt: synced),
        LocalEvent(id: 2, event: ev('B'), externalId: 'g2', updatedAt: DateTime(2026, 12, 3), syncedAt: synced),
      ],
      remote: [
        RemoteEvent(id: 'g1', event: ev('A'), updated: DateTime(2026, 12, 4)), // Google later
        RemoteEvent(id: 'g2', event: ev('B'), updated: DateTime(2026, 12, 2, 12)), // local later
      ],
      from: from,
      to: to,
    );
    expect(describe(plan), ['pullUpdate 1', 'pushUpdate 2']);
  });

  test('deletions both ways', () {
    final synced = DateTime(2026, 12, 2);
    final plan = CalendarSyncPlanner.plan(
      local: [
        LocalEvent(id: 1, event: ev('Xoá ở máy'), externalId: 'g1', syncedAt: synced, deletedAt: DateTime(2026, 12, 3)),
        LocalEvent(id: 2, event: ev('Huỷ trên Google'), externalId: 'g2', syncedAt: synced),
        LocalEvent(id: 3, event: ev('Mất trên Google'), externalId: 'g3', syncedAt: synced),
        LocalEvent(id: 4, event: ev('Ngoài khung', 20), externalId: 'g4', syncedAt: synced).copyWithStart(DateTime(2027, 3, 1)),
        LocalEvent(id: 5, event: ev('Chưa đồng bộ đã xoá'), deletedAt: DateTime(2026, 12, 3)),
      ],
      remote: [
        RemoteEvent(id: 'g1', event: ev('Xoá ở máy'), updated: synced),
        RemoteEvent(id: 'g2', event: ev('Huỷ trên Google'), updated: DateTime(2026, 12, 3), cancelled: true),
      ],
      from: from,
      to: to,
    );
    expect(describe(plan), ['deleteRemote 1', 'deleteLocal 2', 'deleteLocal 3', 'deleteLocal 5']);
  });
}

extension on LocalEvent {
  LocalEvent copyWithStart(DateTime start) => LocalEvent(
        id: id,
        event: SyncEvent(title: event.title, start: start, end: start.add(const Duration(hours: 1))),
        externalId: externalId,
        syncedAt: syncedAt,
      );
}
