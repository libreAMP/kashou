import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kashou/utils/toast.dart';

void main() {
  testWidgets('a toast shown in the background goes away', (tester) async {
    await tester.pumpWidget(
        MaterialApp(navigatorKey: toastNavigatorKey, home: const SizedBox()));
    showToast('hi');
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('hi'), findsNothing);
  });

  testWidgets('undo runs once', (tester) async {
    await tester.pumpWidget(
        MaterialApp(navigatorKey: toastNavigatorKey, home: const SizedBox()));
    var undone = 0;
    showToast('hi', onUndo: () => undone++);
    await tester.pump();
    await tester.tap(find.text('Undo'));
    await tester.tap(find.text('Undo'));
    await tester.pump(const Duration(seconds: 6));
    expect(undone, 1);
    expect(find.text('hi'), findsNothing);
  });
}
