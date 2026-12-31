import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/services/mixes.dart';

void main() {
  final now = DateTime(2026, 6, 15);
  Map<String, dynamic> play(String id, String artist, int daysAgo) => {
        't': now.subtract(Duration(days: daysAgo)).millisecondsSinceEpoch ~/
            1000,
        'title': id,
        'artist': artist,
        'url': 'https://www.youtube.com/watch?v=$id',
      };
  final plays = [
    for (var s = 0; s < 6; s++) ...[
      for (var n = 0; n < 3; n++) play('old$s', 'Old', 100 - n),
      for (var n = 0; n < 2; n++) play('new$s', 'New', 5 - n),
    ],
    {'t': 1, 'secs': 30},
    {'t': 1, 'title': 'file', 'artist': 'Local'},
  ];

  test('mixes follow what was played', () {
    final mixes = buildMixes(plays, now: now);
    expect(mixes.map((m) => m['title']),
        ['Daily Mix 1', 'On repeat', 'Forgotten favorites']);
    expect(mixes[0]['subtitle'], 'New and more');
    Iterable<String> ids(int i) =>
        (mixes[i]['songs'] as List).map((s) => s['id'] as String);
    expect(ids(1), everyElement(startsWith('new')));
    expect(ids(2), everyElement(startsWith('old')));
  });

  test('a mix stays the same all day and skips disliked songs', () {
    final a = buildMixes(plays, now: now);
    final b = buildMixes(plays, now: now.add(const Duration(hours: 9)));
    expect(a.first['songs'], b.first['songs']);
    final fewer =
        buildMixes(plays, now: now, skip: (s) => s['channel'] == 'New');
    expect(fewer.map((m) => m['title']), ['Forgotten favorites']);
  });

  test('new songs go between known ones without repeats', () {
    Song s(String id) => {'id': id};
    expect(
        blend([s('a'), s('b')], [s('x'), s('a'), s('y'), s('z')])
            .map((s) => s['id']),
        ['a', 'x', 'y', 'b', 'z']);
  });
}
