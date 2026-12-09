import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/settings.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';

/// Confirm-before / done-after feedback for actions that change data
/// (delete, complete, pay…).
///
/// Capture it before any `await` (like a `ScaffoldMessenger`), so the popup
/// still shows when the calling screen was closed by the action:
///
/// ```dart
/// final fb = ActionFeedback.of(context);
/// if (!await fb.confirm(title: 'Xoá việc này?', destructive: true)) return;
/// await repo.delete(id);
/// fb.done('Đã xoá', onUndo: () => repo.restore(row));
/// ```
///
/// When "Hỏi xác nhận" is off in Settings, [confirm] returns true at once and
/// [done] falls back to a snackbar.
class ActionFeedback {
  ActionFeedback._(this._navigator, this._messenger, this._enabled, this._reduceMotion);

  /// Pops up over the app's own root navigator: the router's (same as the
  /// root one in the app; inside the Widgetbook frame in previews).
  factory ActionFeedback.of(BuildContext context) => ActionFeedback._(
    GoRouter.maybeOf(context)?.routerDelegate.navigatorKey.currentState ?? Navigator.of(context, rootNavigator: true),
    ScaffoldMessenger.maybeOf(context),
    ProviderScope.containerOf(context, listen: false).read(settingsProvider).confirmActions,
    MediaQuery.maybeDisableAnimationsOf(context) ?? false,
  );

  final NavigatorState _navigator;
  final ScaffoldMessengerState? _messenger;
  final bool _enabled;
  final bool _reduceMotion;

  /// How long the done popup stays (longer when it offers undo).
  static const doneDuration = Duration(milliseconds: 1400);
  static const undoDuration = Duration(milliseconds: 3500);

  Duration get _transition => _reduceMotion ? Duration.zero : const Duration(milliseconds: 180);

  /// Asks "Xác nhận / Huỷ". Returns true only when confirmed.
  Future<bool> confirm({
    required String title,
    String? message,
    String confirmLabel = 'Xác nhận',
    String cancelLabel = 'Huỷ',
    bool destructive = false,
    IconData? icon,
  }) async {
    // Deletes are always confirmed; the setting only skips the other asks.
    if (!_navigator.mounted) return true;
    if (!_enabled && !destructive) return true;
    final route = _route<bool>(
        dismissible: true,
        label: title,
        builder: (context) => _ConfirmDialog(
          title: title,
          message: message,
          confirmLabel: confirmLabel,
          cancelLabel: cancelLabel,
          destructive: destructive,
          icon: icon ?? (destructive ? Icons.delete_outline_rounded : Icons.help_outline_rounded),
        ),
    );
    // The "done" popup waits until this dialog has fully faded out: showing
    // both at once looked like a flicker (two cards and two dimmed layers).
    final gone = route.completed.then((_) {});
    _dialogGone = gone;
    gone.whenComplete(() {
      if (identical(_dialogGone, gone)) _dialogGone = null;
    });
    final ok = await _navigator.push<bool>(route);
    return ok ?? false;
  }

  /// While a confirm dialog is still closing: completes when it is gone.
  /// Null otherwise (never chain on an old, already finished future).
  static Future<void>? _dialogGone;

  /// [confirm], then [action], then [done]. Returns true if it ran.
  Future<bool> run({
    required String title,
    String? message,
    String confirmLabel = 'Xác nhận',
    bool destructive = false,
    IconData? icon,
    required Future<void> Function() action,
    required String doneMessage,
    String? detail,
    VoidCallback? onUndo,
  }) async {
    if (!await confirm(title: title, message: message, confirmLabel: confirmLabel, destructive: destructive, icon: icon)) return false;
    await action();
    done(doneMessage, detail: detail, onUndo: onUndo, icon: destructive ? Icons.delete_outline_rounded : Icons.check_rounded);
    return true;
  }

  /// Shows a centred "done" popup that closes by itself (or on tap).
  /// [onUndo] adds a "Hoàn tác" button and keeps it open a little longer.
  void done(String message, {String? detail, VoidCallback? onUndo, IconData icon = Icons.check_rounded}) {
    if (!_enabled) {
      _messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(detail == null ? message : '$message. $detail'),
            action: onUndo == null ? null : SnackBarAction(label: 'Hoàn tác', onPressed: onUndo),
          ),
        );
      return;
    }
    if (!_navigator.mounted) return;
    late final Route<void> route;
    route = _route<void>(
      dismissible: true,
      label: message,
      // No extra dimming: the card's shadow is enough, and a second dimmed
      // layer right after the dialog's own made the screen pulse.
      barrier: Colors.transparent,
      builder: (context) => _DonePopup(
        message: message,
        detail: detail,
        icon: icon,
        onClose: () => _close(route),
        onUndo: onUndo == null
            ? null
            : () {
                _close(route);
                onUndo();
              },
      ),
    );
    // Wait for the current frame: when the action also navigated (go / pop),
    // a route pushed before the navigator rebuilds would be dropped with the
    // page it was pushed over.
    (_dialogGone ?? Future<void>.value()).then((_) => SchedulerBinding.instance.endOfFrame).then((_) {
      if (!_navigator.mounted) return;
      _navigator.push(route);
      Timer(onUndo == null ? doneDuration : undoDuration, () => _close(route));
    });
  }

  void _close(Route<void> route) {
    if (!route.isActive || !_navigator.mounted) return;
    if (route.isCurrent) {
      _navigator.pop();
    } else {
      _navigator.removeRoute(route);
    }
  }

  RawDialogRoute<T> _route<T>({required bool dismissible, required String label, required WidgetBuilder builder, Color barrier = Colors.black54}) =>
      RawDialogRoute<T>(
        barrierDismissible: dismissible,
        barrierLabel: label,
        barrierColor: barrier,
        transitionDuration: _transition,
        pageBuilder: (context, _, _) => builder(context),
        transitionBuilder: (context, animation, _, child) {
          final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(scale: Tween(begin: 0.92, end: 1.0).animate(curved), child: child),
          );
        },
      );
}

class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.destructive,
    required this.icon,
  });

  final String title;
  final String? message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final accent = destructive ? c.danger : c.primary;
    final soft = destructive ? c.dangerSoft : c.primarySoft;
    return Dialog(
      backgroundColor: c.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: soft, shape: BoxShape.circle),
                child: Icon(icon, color: accent, size: 28),
              ),
              const SizedBox(height: AppSpace.lg),
              Text(
                title,
                style: AppText.headline.copyWith(color: c.text),
                textAlign: TextAlign.center,
              ),
              if (message != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(
                  message!,
                  style: AppText.body.copyWith(color: c.textMuted),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: AppSpace.xl),
              Row(
                children: [
                  Expanded(
                    // Same height as the confirm button: a shorter one was
                    // easy to miss (taps just below it did nothing).
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
                      onPressed: () => Navigator.of(context).pop(false),
                      child: Text(cancelLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: accent, minimumSize: const Size(0, 50)),
                      onPressed: () => Navigator.of(context).pop(true),
                      child: Text(confirmLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DonePopup extends StatelessWidget {
  const _DonePopup({required this.message, required this.detail, required this.icon, required this.onClose, required this.onUndo});

  final String message;
  final String? detail;
  final IconData icon;
  final VoidCallback onClose;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 240, maxWidth: 320),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.xl),
              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 32, offset: Offset(0, 12))],
            ),
            child: Material(
              color: c.surface,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.xl),
                onTap: onClose,
                child: Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(24, 24, 24, onUndo == null ? 24 : 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(color: c.success, shape: BoxShape.circle),
                          child: Icon(
                            icon,
                            color: ThemeData.estimateBrightnessForColor(c.success) == Brightness.light ? Colors.black87 : Colors.white,
                            size: 32,
                          ),
                        ),
                        const SizedBox(height: AppSpace.md),
                        Text(
                          message,
                          style: AppText.headline.copyWith(color: c.text),
                          textAlign: TextAlign.center,
                        ),
                        if (detail != null) ...[
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            detail!,
                            style: AppText.label.copyWith(color: c.textMuted),
                            textAlign: TextAlign.center,
                          ),
                        ],
                        if (onUndo != null) ...[
                          const SizedBox(height: AppSpace.sm),
                          TextButton.icon(onPressed: onUndo, icon: const Icon(Icons.undo_rounded, size: 18), label: const Text('Hoàn tác')),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
