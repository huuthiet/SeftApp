// Widgetbook for SeftApp: every page of the app with demo data, in phone /
// tablet frames, light & dark, any text size.
//
//   flutter run -d chrome -t widgetbook/main.dart
//   flutter build web -t widgetbook/main.dart -o build/widgetbook
import 'package:flutter/widgets.dart';
import 'package:seft_app/core/theme/app_theme.dart';
import 'package:widgetbook/widgetbook.dart';

import 'pages.dart';
import 'preview.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await PreviewData.open();
  runApp(const SeftWidgetbook());
}

class SeftWidgetbook extends StatelessWidget {
  const SeftWidgetbook({super.key});

  @override
  Widget build(BuildContext context) {
    return Widgetbook.material(
      directories: [pagesCategory()],
      addons: [
        ViewportAddon([
          IosViewports.iPhone13,
          IosViewports.iPhoneSE,
          AndroidViewports.samsungGalaxyS20,
          AndroidViewports.samsungGalaxyA50,
          IosViewports.iPad,
          Viewports.none,
        ]),
        // The app's own theme (material_ui), handed to each page preview.
        ThemeAddon(
          themes: [
            WidgetbookTheme(name: 'Sáng', data: AppTheme.light()),
            WidgetbookTheme(name: 'Tối', data: AppTheme.dark()),
          ],
          themeBuilder: (context, theme, child) => PreviewTheme(data: theme, child: child),
        ),
        TextScaleAddon(min: 0.8, max: 2.0, divisions: 6),
        InspectorAddon(),
        ZoomAddon(),
      ],
    );
  }
}
