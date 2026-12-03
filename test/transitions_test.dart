import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/app/transitions.dart';

Widget _app({required Widget home, bool reduceMotion = false}) => MaterialApp(
      theme: ThemeData(
        pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: SmoothPageTransitionsBuilder()}),
      ),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion), child: child!),
      home: home,
    );

/// Tabs with a counter each, to check state survives switching.
class _Tabs extends StatefulWidget {
  const _Tabs();
  @override
  State<_Tabs> createState() => _TabsState();
}

class _TabsState extends State<_Tabs> {
  int index = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: TabSwitcher(index: index, children: [for (var i = 0; i < 3; i++) _Counter(key: ValueKey('tab$i'), name: 'Tab $i')]),
        bottomNavigationBar: Row(children: [
          for (var i = 0; i < 3; i++) TextButton(onPressed: () => setState(() => index = i), child: Text('go $i')),
        ]),
      );
}

class _Counter extends StatefulWidget {
  const _Counter({super.key, required this.name});
  final String name;
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int n = 0;
  @override
  Widget build(BuildContext context) =>
      Center(child: TextButton(onPressed: () => setState(() => n++), child: Text('${widget.name}: $n')));
}

double _opacityOf(WidgetTester tester, String text) =>
    tester.widget<Opacity>(find.ancestor(of: find.text(text), matching: find.byType(Opacity)).first).opacity;

void main() {
  testWidgets('page push: new page slides + fades in, old page stays opaque', (tester) async {
    await tester.pumpWidget(_app(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Detail')))),
            child: const Text('Home'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Home'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100)); // mid-transition
    expect(_opacityOf(tester, 'Detail'), inExclusiveRange(0.0, 1.0));
    expect(_opacityOf(tester, 'Home'), 1.0, reason: 'the page below must not fade (that showed the background = flash)');
    final dx = tester.getTopLeft(find.text('Detail')).dx;
    expect(dx, inExclusiveRange(0.0, SmoothPageTransitionsBuilder.distance));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Detail')).dx, 0);
  });

  testWidgets('tabs: slide in the tab direction, keep each tab state', (tester) async {
    await tester.pumpWidget(_app(home: const _Tabs()));
    await tester.tap(find.text('Tab 0: 0'));
    await tester.pump();
    expect(find.text('Tab 0: 1'), findsOneWidget);

    await tester.tap(find.text('go 2'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    // Going right: the new tab comes from the right, the old one leaves left.
    final center = tester.getCenter(find.byType(Scaffold)).dx;
    expect(tester.getCenter(find.text('Tab 2: 0')).dx, greaterThan(center));
    expect(tester.getCenter(find.text('Tab 0: 1')).dx, lessThan(center));
    await tester.pumpAndSettle();
    expect(find.text('Tab 0: 1'), findsNothing); // offstage once done

    await tester.tap(find.text('go 0'));
    await tester.pumpAndSettle();
    expect(find.text('Tab 0: 1'), findsOneWidget, reason: 'state kept across switches');
  });

  testWidgets('reduce motion: tabs and pages switch instantly', (tester) async {
    await tester.pumpWidget(_app(home: const _Tabs(), reduceMotion: true));
    await tester.tap(find.text('go 1'));
    await tester.pump();
    expect(_opacityOf(tester, 'Tab 1: 0'), 1.0);
    expect(tester.getCenter(find.text('Tab 1: 0')).dx, tester.getCenter(find.byType(Scaffold)).dx);
  });
}
