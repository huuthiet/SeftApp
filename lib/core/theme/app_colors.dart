import 'package:material_ui/material_ui.dart';

/// Color tokens — mirror the "Color" variable collection in Figma.
/// Access via `context.colors`.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.border,
    required this.text,
    required this.textMuted,
    required this.primary,
    required this.primarySoft,
    required this.onPrimary,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.series,
  });

  final Color bg;
  final Color surface;
  final Color surface2;
  final Color border;
  final Color text;
  final Color textMuted;
  final Color primary;
  final Color primarySoft;
  final Color onPrimary;
  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSoft;

  /// Categorical palette (8 fixed slots, validated for CVD separation in both
  /// modes). Used for category identity — always shown next to a text label.
  final List<Color> series;

  /// Category color for palette [slot]; null → [fallback].
  Color seriesAt(int? slot, Color fallback) => slot == null || slot < 0 || slot >= series.length ? fallback : series[slot];

  static const light = AppColors(
    bg: Color(0xFFF6F5F2),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFEFEDE8),
    border: Color(0xFFE4E1DA),
    text: Color(0xFF1C1B19),
    textMuted: Color(0xFF77736B),
    primary: Color(0xFF4F46E5),
    primarySoft: Color(0xFFE9E7FD),
    onPrimary: Color(0xFFFFFFFF),
    success: Color(0xFF16A34A),
    successSoft: Color(0xFFDCF5E4),
    warning: Color(0xFFEA8A0C),
    warningSoft: Color(0xFFFDEFD9),
    danger: Color(0xFFDC2626),
    dangerSoft: Color(0xFFFCE3E3),
    series: [
      Color(0xFF257DE0), Color(0xFFF47230), Color(0xFF00B894), Color(0xFFF2A600), //
      Color(0xFFEE7FAC), Color(0xFF008A17), Color(0xFF6A4CE2), Color(0xFFEC4647),
    ],
  );

  static const dark = AppColors(
    bg: Color(0xFF111214),
    surface: Color(0xFF1B1C1F),
    surface2: Color(0xFF26272B),
    border: Color(0xFF2F3035),
    text: Color(0xFFF2F1EE),
    textMuted: Color(0xFF9A978F),
    primary: Color(0xFF8B85FF),
    primarySoft: Color(0xFF2A2850),
    onPrimary: Color(0xFFFFFFFF),
    success: Color(0xFF4ADE80),
    successSoft: Color(0xFF173A24),
    warning: Color(0xFFFBBF24),
    warningSoft: Color(0xFF3D2E10),
    danger: Color(0xFFF87171),
    dangerSoft: Color(0xFF401B1B),
    series: [
      Color(0xFF338CED), Color(0xFFE76624), Color(0xFF00A888), Color(0xFFD28E05), //
      Color(0xFFE24D8B), Color(0xFF0AAC23), Color(0xFF9887EF), Color(0xFFEB6263),
    ],
  );

  @override
  AppColors copyWith({
    Color? bg,
    Color? surface,
    Color? surface2,
    Color? border,
    Color? text,
    Color? textMuted,
    Color? primary,
    Color? primarySoft,
    Color? onPrimary,
    Color? success,
    Color? successSoft,
    Color? warning,
    Color? warningSoft,
    Color? danger,
    Color? dangerSoft,
    List<Color>? series,
  }) {
    return AppColors(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surface2: surface2 ?? this.surface2,
      border: border ?? this.border,
      text: text ?? this.text,
      textMuted: textMuted ?? this.textMuted,
      primary: primary ?? this.primary,
      primarySoft: primarySoft ?? this.primarySoft,
      onPrimary: onPrimary ?? this.onPrimary,
      success: success ?? this.success,
      successSoft: successSoft ?? this.successSoft,
      warning: warning ?? this.warning,
      warningSoft: warningSoft ?? this.warningSoft,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
      series: series ?? this.series,
    );
  }

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      bg: l(bg, other.bg),
      surface: l(surface, other.surface),
      surface2: l(surface2, other.surface2),
      border: l(border, other.border),
      text: l(text, other.text),
      textMuted: l(textMuted, other.textMuted),
      primary: l(primary, other.primary),
      primarySoft: l(primarySoft, other.primarySoft),
      onPrimary: l(onPrimary, other.onPrimary),
      success: l(success, other.success),
      successSoft: l(successSoft, other.successSoft),
      warning: l(warning, other.warning),
      warningSoft: l(warningSoft, other.warningSoft),
      danger: l(danger, other.danger),
      dangerSoft: l(dangerSoft, other.dangerSoft),
      series: [for (var i = 0; i < series.length; i++) l(series[i], other.series[i])],
    );
  }
}
