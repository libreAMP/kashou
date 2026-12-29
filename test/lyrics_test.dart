import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/services/lyrics_service.dart';
import 'package:kashou/widgets/lyrics_view.dart';

const _ttml = '<tt xmlns:ttm="x"><head/><body dur="1:10.0"><div>'
    '<p begin="1:01.0" end="1:03.0"><span begin="1:01.0" end="1:02.0">sum</span>'
    '<span begin="1:02.0" end="1:03.0">mer</span></p>'
    '<p begin="5.0" end="9.0"><span begin="5.0" end="6.0">You</span> '
    '<span begin="6.0" end="7.0">can</span>'
    '<span ttm:role="x-bg"><span begin="7.5" end="8.0">(yeah)</span></span></p>'
    '</div></body></tt>';

void main() {
  test('reads word times and joins split words', () {
    final lines = LyricsService.parseTtml(_ttml, secs: 70);
    expect(lines.map((l) => l.text), ['You can (yeah)', 'summer']);
    expect(
        lines.first.words[1].progress(const Duration(milliseconds: 6500)), 0.5);
    final can = lines.first.words[1];
    expect(lines.first.text.substring(can.from, can.to), 'can');
    expect(lines.last.time, const Duration(seconds: 61));
    expect(LyricsService.parseTtml(_ttml, secs: 90), isEmpty);
  });

  testWidgets('a line keeps its size when it becomes active', (tester) async {
    var now = Duration.zero;
    const long = 'a line long enough to wrap onto a second row on a phone';
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: LyricsView(
          lyrics: LyricsResult(lines: [
            LyricLine(const Duration(seconds: 1), 'first'),
            LyricLine(const Duration(seconds: 2), long),
          ]),
          position: () => now,
          playing: true,
          onSeek: (_) {},
        ),
      ),
    ));
    await tester.pump();
    final before = tester.getSize(find.text(long));
    now = const Duration(seconds: 3);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.getSize(find.text(long)), before);
    }
    await tester.pumpWidget(const SizedBox());
  });
}
