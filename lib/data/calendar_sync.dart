/// Two-way sync between local events and Google Calendar, as a pure plan.
/// The executor (`features/calendar/google_calendar_sync.dart`) fetches the
/// remote events, asks [CalendarSyncPlanner] what to do, and applies it.
///
/// Rules:
/// - Local tombstones (deleted here) delete the Google event.
/// - Cancelled Google events delete the local copy.
/// - Changed on both sides since the last sync: the later edit wins.
/// - A synced event missing from Google (inside the window) was deleted there.
/// - Local events never synced are created on Google.
library;

class SyncEvent {
  const SyncEvent({
    required this.title,
    required this.start,
    required this.end,
    this.allDay = false,
    this.note,
  });
  final String title;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String? note;
}

class LocalEvent {
  const LocalEvent({
    required this.id,
    required this.event,
    this.externalId,
    this.updatedAt,
    this.syncedAt,
    this.deletedAt,
  });
  final int id;
  final SyncEvent event;
  final String? externalId;
  final DateTime? updatedAt;
  final DateTime? syncedAt;
  final DateTime? deletedAt;

  bool get changedSinceSync => syncedAt == null || (updatedAt != null && updatedAt!.isAfter(syncedAt!));
}

class RemoteEvent {
  const RemoteEvent({required this.id, required this.event, required this.updated, this.cancelled = false});
  final String id;
  final SyncEvent event;
  final DateTime updated;
  final bool cancelled;
}

sealed class SyncAction {
  const SyncAction();
}

/// Create a local copy of a Google event.
class PullNew extends SyncAction {
  const PullNew(this.remote);
  final RemoteEvent remote;
}

/// Overwrite a local event with the Google version.
class PullUpdate extends SyncAction {
  const PullUpdate(this.localId, this.remote);
  final int localId;
  final RemoteEvent remote;
}

/// Remove a local event (deleted on Google), or purge a synced tombstone.
class DeleteLocal extends SyncAction {
  const DeleteLocal(this.localId);
  final int localId;
}

/// Create the event on Google, then store its id locally.
class PushNew extends SyncAction {
  const PushNew(this.local);
  final LocalEvent local;
}

/// Overwrite the Google event with the local version.
class PushUpdate extends SyncAction {
  const PushUpdate(this.local);
  final LocalEvent local;
}

/// Delete on Google, then purge the local tombstone.
class DeleteRemote extends SyncAction {
  const DeleteRemote(this.local);
  final LocalEvent local;
}

abstract final class CalendarSyncPlanner {
  /// [remote] must be every Google event overlapping [from, to) (including
  /// cancelled ones), so absence means "deleted on Google".
  static List<SyncAction> plan({
    required List<LocalEvent> local,
    required List<RemoteEvent> remote,
    required DateTime from,
    required DateTime to,
  }) {
    final out = <SyncAction>[];
    final byExternal = {for (final l in local) if (l.externalId != null) l.externalId!: l};
    final seen = <String>{};

    for (final r in remote) {
      seen.add(r.id);
      final l = byExternal[r.id];
      if (r.cancelled) {
        if (l != null) out.add(DeleteLocal(l.id));
        continue;
      }
      if (l == null) {
        out.add(PullNew(r));
      } else if (l.deletedAt != null) {
        out.add(DeleteRemote(l));
      } else if (l.changedSinceSync && !(l.updatedAt ?? DateTime(1970)).isBefore(r.updated)) {
        out.add(PushUpdate(l));
      } else if (l.syncedAt == null || r.updated.isAfter(l.syncedAt!)) {
        out.add(PullUpdate(l.id, r));
      }
    }

    bool inWindow(SyncEvent e) => e.start.isBefore(to) && e.end.isAfter(from);
    for (final l in local) {
      if (l.externalId == null) {
        // Never synced: create on Google, or just purge a local-only tombstone.
        out.add(l.deletedAt != null ? DeleteLocal(l.id) : PushNew(l));
      } else if (!seen.contains(l.externalId) && inWindow(l.event)) {
        // Gone from Google: drop the local copy (and any tombstone).
        out.add(DeleteLocal(l.id));
      }
    }
    return out;
  }
}
