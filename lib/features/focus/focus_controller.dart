import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/settings.dart';

enum FocusPhase { idle, focus, rest }

/// The running Pomodoro. Stored as wall-clock times in shared preferences,
/// so it survives the app being closed; a session that ended while away is
/// recorded on the next launch.
class FocusState {
  const FocusState({this.phase = FocusPhase.idle, this.start, this.endsAt, this.planned = 0, this.taskId, this.label = '', this.tags = const []});

  final FocusPhase phase;
  final DateTime? start;
  final DateTime? endsAt;
  final int planned;
  final int? taskId;
  final String label;
  final List<String> tags;

  bool get running => phase != FocusPhase.idle;
  Duration remaining(DateTime now) => endsAt == null || now.isAfter(endsAt!) ? Duration.zero : endsAt!.difference(now);

  Map<String, Object?> toJson() => {
        'phase': phase.name,
        'start': start?.toIso8601String(),
        'endsAt': endsAt?.toIso8601String(),
        'planned': planned,
        'taskId': taskId,
        'label': label,
        'tags': tags,
      };

  static FocusState fromJson(Map<String, Object?> j) => FocusState(
        phase: FocusPhase.values.where((p) => p.name == j['phase']).firstOrNull ?? FocusPhase.idle,
        start: DateTime.tryParse('${j['start']}'),
        endsAt: DateTime.tryParse('${j['endsAt']}'),
        planned: j['planned'] is int ? j['planned'] as int : 0,
        taskId: j['taskId'] as int?,
        label: j['label'] as String? ?? '',
        tags: (j['tags'] as List?)?.whereType<String>().toList() ?? const [],
      );
}

class FocusController extends Notifier<FocusState> {
  static const storageKey = 'focus.v1';
  Timer? _tick;

  @override
  FocusState build() {
    ref.onDispose(() => _tick?.cancel());
    final raw = ref.read(sharedPreferencesProvider).getString(storageKey);
    var s = const FocusState();
    if (raw != null) {
      try {
        s = FocusState.fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
      } catch (_) {}
    }
    if (s.running) Future.microtask(check);
    return s;
  }

  void _save(FocusState s) {
    state = s;
    ref.read(sharedPreferencesProvider).setString(storageKey, jsonEncode(s.toJson()));
    _tick?.cancel();
    if (s.running) _tick = Timer(s.remaining(DateTime.now()) + const Duration(milliseconds: 300), check);
  }

  /// Starts a focus session for [minutes] (default from settings).
  void start({int? taskId, String label = '', List<String> tags = const [], int? minutes}) {
    final m = minutes ?? ref.read(settingsProvider).focusMinutes;
    final now = DateTime.now();
    _save(FocusState(phase: FocusPhase.focus, start: now, endsAt: now.add(Duration(minutes: m)), planned: m, taskId: taskId, label: label, tags: tags));
  }

  void startBreak() {
    final m = ref.read(settingsProvider).breakMinutes;
    final now = DateTime.now();
    _save(FocusState(phase: FocusPhase.rest, start: now, endsAt: now.add(Duration(minutes: m)), planned: m));
  }

  /// Stops early; a focus of at least 1 minute is recorded as incomplete.
  Future<void> stop() async {
    final s = state;
    if (s.phase == FocusPhase.focus && s.start != null) {
      final minutes = DateTime.now().difference(s.start!).inMinutes;
      if (minutes >= 1) await _record(s, minutes, completed: false);
    }
    _save(const FocusState());
  }

  /// Records a finished focus session (called by the timer and on launch).
  Future<void> check() async {
    final s = state;
    if (!s.running || s.remaining(DateTime.now()) > Duration.zero) return;
    if (s.phase == FocusPhase.focus) await _record(s, s.planned, completed: true);
    _save(FocusState(phase: FocusPhase.idle, taskId: s.taskId, label: s.label, tags: s.tags, planned: s.phase == FocusPhase.focus ? -1 : 0));
  }

  /// A focus session just ended (UI offers a break).
  bool get justFinished => state.phase == FocusPhase.idle && state.planned == -1;

  Future<void> _record(FocusState s, int minutes, {required bool completed}) => ref.read(focusRepositoryProvider).add(
        taskId: s.taskId,
        label: s.label,
        tags: s.tags,
        start: s.start!,
        minutes: minutes,
        plannedMinutes: s.planned,
        completed: completed,
      );
}

final focusControllerProvider = NotifierProvider<FocusController, FocusState>(FocusController.new);
