import 'dart:convert';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/calendar/v3.dart' as gcal;

import '../../core/utils/dates.dart';
import '../../data/calendar_sync.dart';
import '../../data/providers.dart';
import '../../data/settings.dart';

/// Web OAuth client id ("serverClientId") from Google Cloud, either built in
/// with `--dart-define=GOOGLE_SERVER_CLIENT_ID=...` or entered in Settings.
const _builtInClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

@immutable
class GcalState {
  const GcalState({this.email, this.lastSync, this.clientId = '', this.syncing = false, this.error, this.summary});

  /// Connected account; null = not connected.
  final String? email;
  final DateTime? lastSync;
  final String clientId;
  final bool syncing;
  final String? error;

  /// Result of the last sync, e.g. "↓ 3 · ↑ 1".
  final String? summary;

  bool get connected => email != null;
  String get effectiveClientId => clientId.isNotEmpty ? clientId : _builtInClientId;

  GcalState copyWith({String? email, DateTime? lastSync, String? clientId, bool? syncing, String? error, String? summary, bool clearEmail = false}) =>
      GcalState(
        email: clearEmail ? null : (email ?? this.email),
        lastSync: clearEmail ? null : (lastSync ?? this.lastSync),
        clientId: clientId ?? this.clientId,
        syncing: syncing ?? this.syncing,
        error: error,
        summary: summary ?? this.summary,
      );

  Map<String, Object?> toJson() => {'email': email, 'lastSync': lastSync?.toIso8601String(), 'clientId': clientId};

  static GcalState fromJson(Map<String, Object?> j) => GcalState(
        email: j['email'] as String?,
        lastSync: DateTime.tryParse('${j['lastSync']}'),
        clientId: j['clientId'] as String? ?? '',
      );
}

/// Two-way sync of the local calendar with the primary Google Calendar.
/// Android & iOS only (web sign-in needs a rendered Google button).
class GoogleCalendarController extends Notifier<GcalState> {
  static const _key = 'gcal.v1';
  static const scopes = [gcal.CalendarApi.calendarScope];

  /// Sync window: a month back, half a year ahead.
  static (DateTime, DateTime) window(DateTime now) => (addDays(dayOf(now), -30), addDays(dayOf(now), 180));

  static bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  bool _initialized = false;

  @override
  GcalState build() {
    final raw = ref.read(sharedPreferencesProvider).getString(_key);
    if (raw == null) return const GcalState();
    try {
      return GcalState.fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
    } catch (_) {
      return const GcalState();
    }
  }

  void _set(GcalState s) {
    state = s;
    ref.read(sharedPreferencesProvider).setString(_key, jsonEncode(s.toJson()));
  }

  Future<void> setClientId(String id) async => _set(state.copyWith(clientId: id.trim()));

  Future<void> _init() async {
    if (_initialized) return;
    final id = state.effectiveClientId;
    await GoogleSignIn.instance.initialize(serverClientId: id.isEmpty ? null : id);
    _initialized = true;
  }

  /// Signs in, asks for calendar access, then syncs.
  Future<void> connect() async {
    _set(state.copyWith(syncing: true));
    try {
      await _init();
      final account = await GoogleSignIn.instance.authenticate(scopeHint: scopes);
      await account.authorizationClient.authorizeScopes(scopes);
      _set(state.copyWith(email: account.email, syncing: false));
      await sync();
    } on GoogleSignInException catch (e) {
      _set(state.copyWith(syncing: false, error: _message(e)));
    } catch (e) {
      _set(state.copyWith(syncing: false, error: 'Không kết nối được: $e'));
    }
  }

  /// Disconnects and unlinks local events (they stay, as local-only).
  Future<void> disconnect() async {
    try {
      await _init();
      await GoogleSignIn.instance.disconnect();
    } catch (_) {}
    final db = ref.read(databaseProvider);
    await db.customStatement('DELETE FROM events WHERE deleted_at IS NOT NULL');
    await db.customStatement('UPDATE events SET external_id = NULL, synced_at = NULL');
    db.markTablesUpdated({db.events});
    _set(GcalState(clientId: state.clientId));
  }

  /// Syncs if connected and the last sync is older than [ifOlderThan].
  Future<void> syncIfDue({Duration ifOlderThan = const Duration(minutes: 15)}) async {
    if (!supported || !state.connected || state.syncing) return;
    if (state.lastSync != null && DateTime.now().difference(state.lastSync!) < ifOlderThan) return;
    await sync();
  }

  Future<void> sync({bool interactive = false}) async {
    if (!state.connected || state.syncing) return;
    _set(state.copyWith(syncing: true));
    try {
      await _init();
      final client = GoogleSignIn.instance.authorizationClient;
      final authz = await client.authorizationForScopes(scopes) ?? (interactive ? await client.authorizeScopes(scopes) : null);
      if (authz == null) {
        _set(state.copyWith(syncing: false, error: 'Cần đăng nhập lại Google — bấm "Đồng bộ ngay"'));
        return;
      }
      final http = authz.authClient(scopes: scopes);
      try {
        final summary = await _run(gcal.CalendarApi(http));
        _set(state.copyWith(syncing: false, lastSync: DateTime.now(), summary: summary));
      } finally {
        http.close();
      }
    } on GoogleSignInException catch (e) {
      _set(state.copyWith(syncing: false, error: _message(e)));
    } catch (e) {
      _set(state.copyWith(syncing: false, error: 'Đồng bộ lỗi: $e'));
    }
  }

  Future<String> _run(gcal.CalendarApi api) async {
    final repo = ref.read(eventRepositoryProvider);
    final (from, to) = window(DateTime.now());
    final remote = <RemoteEvent>[];
    String? page;
    do {
      final res = await api.events.list(
        'primary',
        timeMin: from.toUtc(),
        timeMax: to.toUtc(),
        singleEvents: true,
        showDeleted: true,
        maxResults: 2500,
        pageToken: page,
      );
      for (final e in res.items ?? const <gcal.Event>[]) {
        final r = toRemote(e);
        if (r != null) remote.add(r);
      }
      page = res.nextPageToken;
    } while (page != null);

    final plan = CalendarSyncPlanner.plan(local: await repo.allForSync(), remote: remote, from: from, to: to);
    var down = 0, up = 0;
    for (final a in plan) {
      switch (a) {
        case PullNew(:final remote):
          await repo.saveFromRemote(remote);
          down++;
        case PullUpdate(:final localId, :final remote):
          await repo.saveFromRemote(remote, localId: localId);
          down++;
        case DeleteLocal(:final localId):
          await repo.purge(localId);
        case PushNew(:final local):
          final created = await api.events.insert(toGoogle(local.event), 'primary');
          await repo.markSynced(local.id, created.id!);
          up++;
        case PushUpdate(:final local):
          await api.events.patch(toGoogle(local.event), 'primary', local.externalId!);
          await repo.markSynced(local.id, local.externalId!);
          up++;
        case DeleteRemote(:final local):
          try {
            await api.events.delete('primary', local.externalId!);
          } on gcal.DetailedApiRequestError catch (e) {
            if (e.status != 404 && e.status != 410) rethrow; // already gone
          }
          await repo.purge(local.id);
          up++;
      }
    }
    return 'Tải về $down · gửi lên $up';
  }

  static String _message(GoogleSignInException e) => switch (e.code) {
        GoogleSignInExceptionCode.canceled => 'Đã huỷ đăng nhập (nếu bạn không huỷ: kiểm tra Client ID / SHA-1 trong Google Cloud)',
        GoogleSignInExceptionCode.clientConfigurationError => 'Cấu hình Google chưa đúng: ${e.description ?? ''}',
        _ => 'Lỗi Google: ${e.description ?? e.code.name}',
      };

  // ------------------------------------------------------------ mapping

  static RemoteEvent? toRemote(gcal.Event e) {
    if (e.id == null) return null;
    final cancelled = e.status == 'cancelled';
    final allDay = e.start?.date != null;
    DateTime? at(gcal.EventDateTime? t) =>
        t == null ? null : (t.date != null ? DateTime(t.date!.year, t.date!.month, t.date!.day) : t.dateTime?.toLocal());
    final start = at(e.start), end = at(e.end);
    if (!cancelled && (start == null || end == null)) return null;
    return RemoteEvent(
      id: e.id!,
      cancelled: cancelled,
      updated: (e.updated ?? DateTime.now()).toLocal(),
      event: SyncEvent(
        title: (e.summary ?? '').trim().isEmpty ? '(Không tên)' : e.summary!.trim(),
        start: start ?? DateTime.now(),
        end: end ?? DateTime.now(),
        allDay: allDay,
        note: e.description,
      ),
    );
  }

  static gcal.Event toGoogle(SyncEvent e) => gcal.Event(
        summary: e.title,
        description: e.note,
        start: e.allDay ? gcal.EventDateTime(date: dayOf(e.start)) : gcal.EventDateTime(dateTime: e.start.toUtc()),
        end: e.allDay ? gcal.EventDateTime(date: dayOf(e.end)) : gcal.EventDateTime(dateTime: e.end.toUtc()),
      );
}

final googleCalendarProvider = NotifierProvider<GoogleCalendarController, GcalState>(GoogleCalendarController.new);
