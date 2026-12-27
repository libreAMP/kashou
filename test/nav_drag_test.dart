import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/theme/app_theme.dart';
import 'package:kashou/widgets/player_nav_bar.dart';

void main() {
  testWidgets('holding the pill and sliding picks another tab', (tester) async {
    var index = 0;
    final picks = <int>[];
    await tester.pumpWidget(MaterialApp(
      theme: buildKashouTheme(
          const ColorScheme.dark(), ThemeData.dark().textTheme,
          appearance: AppAppearance.liquidGlass),
      home: StatefulBuilder(
        builder: (context, setState) => Scaffold(
          bottomNavigationBar: PlayerNavBar(
            items: const [
              NavItem(Icons.explore, Icons.explore, 'Stream'),
              NavItem(Icons.folder, Icons.folder, 'Local'),
              NavItem(Icons.album, Icons.album, 'Library'),
            ],
            selectedIndex: index,
            onDestinationSelected: (i) {
              picks.add(i);
              setState(() => index = i);
            },
            hasPlayer: false,
            onPlayerTap: () {},
            onPlayerDismiss: () {},
          ),
        ),
      ),
    ));

    final from = tester.getCenter(find.text('Stream').last);
    final finger = await tester.startGesture(from);
    await tester.pump(const Duration(seconds: 1));
    await finger.moveTo(tester.getCenter(find.text('Local').last));
    await tester.pump();
    await finger.moveTo(tester.getCenter(find.text('Library').last));
    await tester.pump(const Duration(milliseconds: 100));
    expect(picks, isEmpty);
    await finger.up();
    await tester.pumpAndSettle();
    expect(picks, [2]);

    await tester.tapAt(tester.getCenter(find.text('Local').last));
    await tester.pumpAndSettle();
    expect(picks, [2, 1]);

    final back =
        await tester.startGesture(tester.getCenter(find.text('Local').last));
    await back.moveTo(from);
    await back.moveTo(tester.getCenter(find.text('Local').last));
    await back.up();
    await tester.pumpAndSettle();
    expect(picks, [2, 1]);

    final flick =
        await tester.startGesture(tester.getCenter(find.text('Local').last));
    await flick.moveTo(from);
    await flick.up();
    await tester.pumpAndSettle();
    expect(picks, [2, 1, 0]);
  });
}
