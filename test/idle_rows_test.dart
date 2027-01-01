import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/theme/app_theme.dart';
import 'package:kashou/widgets/stream_song_row.dart';

void main() {
  Widget row(String title, {bool playing = false}) => StreamSongRow(
        artwork: const SizedBox(),
        title: title,
        subtitle: 'artist',
        isCurrent: playing,
        playing: playing,
        onTap: () {},
      );

  Future<void> show(WidgetTester tester, List<Widget> rows) =>
      tester.pumpWidget(MaterialApp(
        theme:
            buildKashouTheme(const ColorScheme.dark(), ThemeData().textTheme),
        home: Scaffold(body: Column(children: rows)),
      ));

  testWidgets('rows that are not playing draw no frames', (tester) async {
    await show(tester, [for (var i = 0; i < 6; i++) row('song $i')]);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('a long title stops rolling after a few rounds', (tester) async {
    await show(tester, [row('a very long song title ' * 6)]);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    for (var i = 0; i < 900; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(tester.binding.transientCallbackCount, 0);
  });
}
