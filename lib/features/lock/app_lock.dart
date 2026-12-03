import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../data/settings.dart';
import 'pin_pad.dart';

/// Biometric unlock (fingerprint / Face ID) via local_auth. Not on web.
class Biometrics {
  final _auth = LocalAuthentication();

  static bool get platformSupported => !kIsWeb;

  Future<bool> available() async {
    if (!platformSupported) return false;
    try {
      return await _auth.canCheckBiometrics && await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticate(String reason) async {
    if (!platformSupported) return false;
    try {
      return await AppLock.runExternal(() => _auth.authenticate(localizedReason: reason, biometricOnly: true));
    } catch (_) {
      return false;
    }
  }
}

final biometricsProvider = Provider((_) => Biometrics());

/// Whether the app is currently locked.
class AppLock extends Notifier<bool> {
  /// Set while a system dialog (file picker, biometric prompt) is open, so
  /// leaving the app for it does not lock it again.
  static int _external = 0;

  /// Runs [action] that shows system UI without relocking on return.
  static Future<T> runExternal<T>(Future<T> Function() action) async {
    _external++;
    try {
      return await action();
    } finally {
      // The resume event arrives after the dialog closes.
      Future<void>.delayed(const Duration(seconds: 1), () => _external--);
    }
  }

  @override
  bool build() => ref.read(settingsProvider).lockEnabled;

  void lock() {
    if (ref.read(settingsProvider).lockEnabled && _external == 0) state = true;
  }

  void unlock() => state = false;
}

final appLockProvider = NotifierProvider<AppLock, bool>(AppLock.new);

/// Covers the app with the lock screen while locked; locks again after the
/// app has been in the background for the configured time.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate> with WidgetsBindingObserver {
  DateTime? _backgroundSince;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        if (AppLock._external == 0) _backgroundSince ??= DateTime.now();
      case AppLifecycleState.resumed:
        final since = _backgroundSince;
        _backgroundSince = null;
        final after = ref.read(settingsProvider).lockAfterSeconds;
        if (since != null && DateTime.now().difference(since).inSeconds >= after) {
          ref.read(appLockProvider.notifier).lock();
        }
      default:
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = ref.watch(appLockProvider);
    return Stack(children: [
      // Hidden from accessibility & focus while locked.
      ExcludeSemantics(excluding: locked, child: TickerMode(enabled: !locked, child: widget.child)),
      if (locked) const Positioned.fill(child: _LockOverlay()),
    ]);
  }
}

/// The lock screen sits above the app's navigator, so it brings its own
/// overlay (needed by tooltips) instead of using the navigator's.
class _LockOverlay extends StatefulWidget {
  const _LockOverlay();

  @override
  State<_LockOverlay> createState() => _LockOverlayState();
}

class _LockOverlayState extends State<_LockOverlay> {
  final _entry = OverlayEntry(builder: (_) => const LockScreen());

  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [_entry]);
}

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  String? _error;
  int _failures = 0;
  DateTime? _blockedUntil;
  Timer? _timer;

  static const _maxTries = 5;
  static const _blockFor = Duration(seconds: 30);

  @override
  void initState() {
    super.initState();
    if (ref.read(settingsProvider).biometric) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _biometric());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool get _blocked => _blockedUntil != null && DateTime.now().isBefore(_blockedUntil!);

  Future<void> _biometric() async {
    final ok = await ref.read(biometricsProvider).authenticate('Mở khoá SeftApp');
    if (ok && mounted) ref.read(appLockProvider.notifier).unlock();
  }

  void _check(String pin) {
    if (ref.read(settingsProvider).checkPin(pin)) {
      ref.read(appLockProvider.notifier).unlock();
      return;
    }
    _failures++;
    if (_failures >= _maxTries) {
      _failures = 0;
      _blockedUntil = DateTime.now().add(_blockFor);
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!_blocked) t.cancel();
        if (mounted) setState(() {});
      });
    }
    setState(() => _error = 'Sai mã PIN${_failures > 0 ? ' (còn ${_maxTries - _failures} lần)' : ''}');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = ref.watch(settingsProvider);
    final wait = _blocked ? _blockedUntil!.difference(DateTime.now()).inSeconds + 1 : 0;
    return Material(
      color: c.bg,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.lock_outline_rounded, size: 40, color: c.primary),
              const SizedBox(height: 16),
              PinPad(
                length: s.pinLength,
                title: 'SeftApp đang khoá',
                subtitle: 'Nhập mã PIN để mở',
                error: _blocked ? 'Nhập sai nhiều lần — thử lại sau $wait giây' : _error,
                enabled: !_blocked,
                onCompleted: _check,
                extra: s.biometric
                    ? IconButton(
                        tooltip: 'Mở bằng sinh trắc học',
                        onPressed: _biometric,
                        icon: Icon(Icons.fingerprint_rounded, size: 32, color: c.primary),
                      )
                    : null,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Full-screen PIN flows used from Settings. Returns true on success.
enum PinFlow { create, change, disable }

class PinSetupScreen extends ConsumerStatefulWidget {
  const PinSetupScreen({super.key, required this.flow});
  final PinFlow flow;

  @override
  ConsumerState<PinSetupScreen> createState() => _PinSetupScreenState();
}

enum _Step { verify, enter, confirm }

class _PinSetupScreenState extends ConsumerState<PinSetupScreen> {
  late _Step _step = widget.flow == PinFlow.create ? _Step.enter : _Step.verify;
  int _length = 4;
  String? _first;
  String? _error;

  Future<void> _onPin(String pin) async {
    final settings = ref.read(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    switch (_step) {
      case _Step.verify:
        if (!settings.checkPin(pin)) {
          setState(() => _error = 'Sai mã PIN');
          return;
        }
        if (widget.flow == PinFlow.disable) {
          await notifier.setPin(null);
          if (mounted) Navigator.of(context).pop(true);
          return;
        }
        setState(() {
          _step = _Step.enter;
          _error = null;
        });
      case _Step.enter:
        setState(() {
          _first = pin;
          _step = _Step.confirm;
          _error = null;
        });
      case _Step.confirm:
        if (pin != _first) {
          setState(() {
            _step = _Step.enter;
            _first = null;
            _error = 'Hai lần nhập không khớp — nhập lại';
          });
          return;
        }
        await notifier.setPin(pin);
        if (mounted) Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final current = ref.watch(settingsProvider).pinLength;
    final (title, subtitle) = switch (_step) {
      _Step.verify => ('Nhập mã PIN hiện tại', null),
      _Step.enter => ('Đặt mã PIN mới', '$_length số'),
      _Step.confirm => ('Nhập lại mã PIN', null),
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(switch (widget.flow) {
          PinFlow.create => 'Bật khoá ứng dụng',
          PinFlow.change => 'Đổi mã PIN',
          PinFlow.disable => 'Tắt khoá ứng dụng',
        }),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PinPad(
              key: ValueKey(_step),
              length: _step == _Step.verify ? current : _length,
              title: title,
              subtitle: subtitle,
              error: _error,
              onCompleted: _onPin,
            ),
            if (_step == _Step.enter) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => setState(() => _length = _length == 4 ? 6 : 4),
                child: Text(_length == 4 ? 'Dùng mã 6 số' : 'Dùng mã 4 số', style: TextStyle(color: c.primary)),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
