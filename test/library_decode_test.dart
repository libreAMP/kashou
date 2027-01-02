import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/models/track.dart';
import 'package:kashou/providers/library_provider.dart';

Track song(String id, List<int> art) => Track(
      id: id,
      title: id,
      artist: 'a',
      album: 'b',
      path: '/$id.mp3',
      duration: Duration.zero,
      albumArt: Uint8List.fromList(art),
    );

void main() {
  test('songs with the same cover share it in memory', () {
    final raw = jsonEncode([
      for (final t in [
        song('1', [1, 2]),
        song('2', [1, 2]),
        song('3', [3])
      ])
        t.toMap()
    ]);
    final [one, two, three] = decodeTracks(raw);
    expect(one.albumArt, [1, 2]);
    expect(identical(one.albumArt, two.albumArt), isTrue);
    expect(three.albumArt, [3]);
  });
}
