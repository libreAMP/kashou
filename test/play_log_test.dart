import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/services/play_log.dart';

int _at(int year, int month, int day) =>
    DateTime(year, month, day).millisecondsSinceEpoch ~/ 1000;

void main() {
  test('recap counts one month and skips broken lines', () {
    final log = [
      {'t': _at(2026, 11, 30), 'id': 'a', 'title': 'A', 'artist': 'X'},
      {'t': _at(2026, 12, 1), 'id': 'b', 'title': 'B', 'artist': 'Y'},
      {'t': _at(2026, 12, 2), 'id': 'c', 'title': 'C', 'artist': 'X'},
      {'t': _at(2026, 12, 3), 'id': 'c', 'title': 'C', 'artist': 'X'},
      {'t': _at(2026, 12, 3), 'secs': 90},
    ].map(jsonEncode).join('\n');
    final recap = Recap(PlayLog.parse('$log\n{"t":12'), DateTime(2026, 12));
    expect((recap.count, recap.seconds), (3, 90));
    expect((recap.days.length, recap.days[2], recap.peak), (31, 90, 0));
    expect(recap.songs.first.$1['title'], 'C');
    expect(recap.artists, [('X', 2), ('Y', 1)]);
  });
}
