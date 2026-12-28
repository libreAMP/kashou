import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/widgets/transport_shortcuts.dart';

void main() {
  testWidgets('shortcuts leave text fields and buttons alone', (tester) async {
    var toggles = 0, skips = 0, presses = 0;
    final field = FocusNode();
    final button = FocusNode();
    await tester.pumpWidget(MaterialApp(
      home: TransportShortcuts(
        onToggle: () => toggles++,
        onNext: () => skips++,
        onPrevious: () {},
        child: Scaffold(
          body: Column(children: [
            TextField(focusNode: field),
            TextButton(
              focusNode: button,
              onPressed: () => presses++,
              child: const Text('x'),
            ),
          ]),
        ),
      ),
    ));
    Future<void> press() async {
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
    }

    await press();
    expect((toggles, skips, presses), (1, 1, 0));
    field.requestFocus();
    await press();
    expect((toggles, skips, presses), (1, 1, 0));
    button.requestFocus();
    await press();
    expect((toggles, skips, presses), (1, 2, 1));
    field.requestFocus();
    await tester.pump();
    field.unfocus();
    await press();
    expect((toggles, skips, presses), (2, 3, 1));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}
