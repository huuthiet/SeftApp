import 'package:material_ui/material_ui.dart';

/// Text styles — mirror the 8 text styles in Figma (Be Vietnam Pro).
/// Colors are applied by the theme / call site, not here.
abstract final class AppText {
  static const String fontFamily = 'BeVietnamPro';

  static const display = TextStyle(fontFamily: fontFamily, fontSize: 28, fontWeight: FontWeight.w700, height: 36 / 28);
  static const title = TextStyle(fontFamily: fontFamily, fontSize: 20, fontWeight: FontWeight.w600, height: 28 / 20);
  static const headline = TextStyle(fontFamily: fontFamily, fontSize: 16, fontWeight: FontWeight.w600, height: 22 / 16);
  static const body = TextStyle(fontFamily: fontFamily, fontSize: 15, fontWeight: FontWeight.w400, height: 22 / 15);
  static const bodyMedium = TextStyle(fontFamily: fontFamily, fontSize: 15, fontWeight: FontWeight.w500, height: 22 / 15);
  static const label = TextStyle(fontFamily: fontFamily, fontSize: 13, fontWeight: FontWeight.w500, height: 18 / 13);
  static const caption = TextStyle(fontFamily: fontFamily, fontSize: 12, fontWeight: FontWeight.w400, height: 16 / 12);
  static const number = TextStyle(fontFamily: fontFamily, fontSize: 22, fontWeight: FontWeight.w700, height: 28 / 22);
}

/// Spacing & radius tokens — mirror the "Dimension" collection in Figma.
abstract final class AppSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
}

abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
}
