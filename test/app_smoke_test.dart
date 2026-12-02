import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/main.dart';

void main() {
  testWidgets('navigates tabs and adds an expense via quick add', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: SeftApp()));
    await tester.pumpAndSettle();
    expect(find.text('Việc cần làm'), findsOneWidget);

    await tester.tap(find.text('Việc').last);
    await tester.pumpAndSettle();
    expect(find.text('Công việc'), findsOneWidget);

    await tester.tap(find.text('Thói quen').last);
    await tester.pumpAndSettle();
    expect(find.text('Chuỗi dài nhất'), findsOneWidget);

    await tester.tap(find.text('Tài chính').last);
    await tester.pumpAndSettle();
    expect(find.text('Tổng số dư'), findsOneWidget);

    // Quick add an expense
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '-30k bánh mì');
    await tester.pumpAndSettle();
    expect(find.text('Lưu giao dịch'), findsOneWidget);
    await tester.tap(find.text('Lưu giao dịch'));
    await tester.pumpAndSettle();
    expect(find.text('Lưu giao dịch'), findsNothing); // sheet closed
    await tester.dragUntilVisible(find.text('bánh mì'), find.byType(ListView), const Offset(0, -300));
    expect(find.text('bánh mì'), findsOneWidget);
  });
}
