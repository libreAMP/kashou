import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/models/track.dart';
import 'package:kashou/providers/library_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  test('liked songs take their cover from the library', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => '/nowhere');
    final gone = song('gone', [9]);
    SharedPreferences.setMockInitialValues({
      'library_cache_v1': jsonEncode([
        song('1', [1, 2]).toMap()
      ]),
      'favorite_tracks_v2': jsonEncode([gone.toMap()]),
    });
    var library = LibraryProvider();
    await library.loaded;
    await library.toggleFavorite(library.allTracks.single);

    final prefs = await SharedPreferences.getInstance();
    final saved = jsonDecode(prefs.getString('favorite_tracks_v2')!) as List;
    expect(saved.map((t) => t['albumArt'] != null), [true, false]);

    library = LibraryProvider();
    await library.loaded;
    expect(library.favoriteTracks.map((t) => t.albumArt), [
      [9],
      [1, 2]
    ]);
  });
}
