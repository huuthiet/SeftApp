import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/core/utils/keep_value.dart';

final _completers = <int, Completer<String>>{};
final _byMonth = FutureProvider.family<String, int>((ref, m) => (_completers[m] = Completer<String>()).future);
final _month = StateProvider<int>((ref) => 11);

class _View extends ConsumerWidget {
  const _View();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watchKeep(_byMonth(ref.watch(_month)), #month);
    return Text(v ?? 'EMPTY', textDirection: TextDirection.ltr);
  }
}

void main() {
  testWidgets('switching key keeps the last value until the new one loads', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const _View()));
    expect(find.text('EMPTY'), findsOneWidget); // nothing seen yet
    _completers[11]!.complete('Tháng 11');
    await tester.pump();
    await tester.pump();
    expect(find.text('Tháng 11'), findsOneWidget);

    container.read(_month.notifier).state = 12;
    await tester.pump();
    expect(find.text('Tháng 11'), findsOneWidget, reason: 'no "EMPTY" flash while month 12 loads');
    _completers[12]!.complete('Tháng 12');
    await tester.pump();
    await tester.pump();
    expect(find.text('Tháng 12'), findsOneWidget);
  });
}
