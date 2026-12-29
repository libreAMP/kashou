import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/models/playlist.dart';
import 'package:kashou/models/track.dart';
import 'package:kashou/providers/audio_provider.dart';
import 'package:kashou/providers/library_provider.dart';
import 'package:kashou/services/media_library.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audio_auto_advance_test.dart' show FakeAudioPlayer;

Track song(String id, String title, String artist) => Track(
      id: id,
      title: title,
      artist: artist,
      album: '$artist album',
      path: '/music/$id.mp3',
      duration: const Duration(minutes: 3),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final songs = [
    song('a', 'Blinding Lights', 'The Weeknd'),
    song('b', 'Starboy', 'The Weeknd'),
    song('c', "Don't Start Now", 'Dua Lipa'),
  ];

  late FakeAudioPlayer player;
  late AudioProvider audio;
  late LibraryProvider library;
  late MediaLibrary media;

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => '/nowhere');
    SharedPreferences.setMockInitialValues({
      'library_cache_v1': jsonEncode([for (final t in songs) t.toMap()]),
      'favorite_tracks_v2': jsonEncode([songs[2].toMap()]),
      'playlists_v1': jsonEncode([
        Playlist(
          id: 'p',
          name: 'Gym Mix',
          tracks: [songs[1], songs[2]],
          createdAt: DateTime(2026),
        ).toMap(),
      ]),
    });
    player = FakeAudioPlayer();
    audio = AudioProvider(player: player);
    library = LibraryProvider();
    media = MediaLibrary()..attach(audio, library);
    await library.loaded;
  });

  test('voice queries find playlists artists and songs', () {
    List<String> ids(String q) =>
        [for (final t in MediaLibrary.match(q, library)) t.id];
    expect(ids('gym mix'), ['b', 'c']);
    expect(ids('my playlist Gym Mix in Kashou'), ['b', 'c']);
    expect(ids('the weeknd'), ['a', 'b']);
    expect(ids('blinding lights by the weeknd'), ['a']);
    expect(ids('dont start now'), ['c']);
    expect(ids('my liked songs'), ['c']);
    expect(ids('something else'), isEmpty);
  });

  test('car folders open and a tapped song queues the folder', () async {
    final root = await media.children(AudioService.browsableRootId);
    expect(root.length, 4);
    expect(root.every((i) => i.playable == false), isTrue);
    final lists = await media.children('playlists');
    final items = await media.children(lists.single.id);
    expect(items.map((i) => i.title), ['Starboy', "Don't Start Now"]);
    expect(await media.playId(items.last.id), isTrue);
    expect(audio.currentTrack?.id, 'c');
    expect(audio.queue.map((t) => t.id), ['b', 'c']);
    expect(await media.playId('liked\nmissing'), isFalse);
  });
}
