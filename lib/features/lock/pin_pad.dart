import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';

/// PIN entry: dots + numeric keypad. Calls [onCompleted] once [length]
/// digits are entered, then clears itself.
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.length,
    required this.title,
    required this.onCompleted,
    this.subtitle,
    this.error,
    this.extra,
    this.enabled = true,
  });

  final int length;
  final String title;
  final String? subtitle;
  final String? error;
  final ValueChanged<String> onCompleted;

  /// Bottom-left key, e.g. the biometric button.
  final Widget? extra;
  final bool enabled;

  @override
  State<PinPad> createState() => PinPadState();
}

class PinPadState extends State<PinPad> {
  String _pin = '';

  void clear() => setState(() => _pin = '');

  void _digit(String d) {
    if (!widget.enabled || _pin.length >= widget.length) return;
    HapticFeedback.selectionClick();
    setState(() => _pin += d);
    if (_pin.length == widget.length) {
      final pin = _pin;
      // Let the last dot fill before the callback replaces the screen.
      Future<void>.delayed(const Duration(milliseconds: 120), () {
        if (!mounted) return;
        widget.onCompleted(pin);
        setState(() => _pin = '');
      });
    }
  }

  void _backspace() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget key(String d) => _Key(
          label: d,
          semantics: d,
          onTap: widget.enabled ? () => _digit(d) : null,
        );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.title, textAlign: TextAlign.center, style: AppText.title.copyWith(color: c.text)),
        if (widget.subtitle != null) ...[
          const SizedBox(height: 6),
          Text(widget.subtitle!, textAlign: TextAlign.center, style: AppText.body.copyWith(color: c.textMuted)),
        ],
        const SizedBox(height: 24),
        Semantics(
          label: 'Đã nhập ${_pin.length} trên ${widget.length} số',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < widget.length; i++)
                Container(
                  width: 14,
                  height: 14,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < _pin.length ? c.primary : Colors.transparent,
                    border: Border.all(color: widget.error != null ? c.danger : c.primary, width: 2),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 40,
          child: Center(
            child: widget.error == null
                ? null
                : Text(widget.error!, textAlign: TextAlign.center, style: AppText.label.copyWith(color: c.danger)),
          ),
        ),
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(mainAxisSize: MainAxisSize.min, children: [for (final d in row) key(d)]),
        Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 88, height: 72, child: Center(child: widget.extra)),
          key('0'),
          SizedBox(
            width: 88,
            height: 72,
            child: Center(
              child: IconButton(
                tooltip: 'Xoá',
                onPressed: _pin.isEmpty ? null : _backspace,
                icon: Icon(Icons.backspace_outlined, color: c.text),
              ),
            ),
          ),
        ]),
      ],
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.label, required this.semantics, this.onTap});
  final String label;
  final String semantics;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: 88,
      height: 72,
      child: Center(
        child: Material(
          color: c.surface,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 64,
              height: 64,
              child: Center(child: Text(label, style: AppText.display.copyWith(color: c.text, fontSize: 26))),
            ),
          ),
        ),
      ),
    );
  }
}
