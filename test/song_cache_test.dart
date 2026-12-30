import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kashou/models/track.dart';
import 'package:kashou/providers/audio_provider.dart';
import 'package:kashou/services/song_cache.dart';
import 'package:kashou/services/ytdl_service.dart';

class _Player implements AudioPlayer {
  final sources = <AudioSource>[];

  @override
  bool playing = false;

  @override
  Future<Duration?> setAudioSource(AudioSource source,
      {bool preload = true,
      int? initialIndex,
      Duration? initialPosition}) async {
    sources.add(source);
    return null;
  }

  @override
  Future<void> play() async => playing = true;

  @override
  Future<void> pause() async => playing = false;

  @override
  ProcessingState get processingState => ProcessingState.ready;

  @override
  dynamic noSuchMethod(Invocation i) => i.isGetter
      ? '${i.memberName}'.contains('Stream')
          ? const Stream<Never>.empty()
          : null
      : Future<void>.value();
}

void main() {
  final cache = SongCache.instance;
  late Directory dir;
  late HttpServer server;
  var hits = 0;

  Future<ResolvedAudioStream> song() async => ResolvedAudioStream(
      url: 'http://127.0.0.1:${server.port}/a?mime=audio/webm',
      loudnessDb: -3.5);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    hits = 0;
    dir = await Directory.systemTemp.createTemp('songs');
    server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((r) async {
      hits++;
      r.response
        ..statusCode = 206
        ..headers.set('content-range', 'bytes 0-599999/600000')
        ..add(List.filled(600000, 1));
      await r.response.close();
    });
    await cache.load(1, dir: dir);
  });

  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  test('a saved song survives a restart and is fetched once', () async {
    await cache.save('abc', song);
    await cache.save('abc', song);
    expect(hits, 1);
    await cache.load(1, dir: dir);
    expect(File(cache.pathOf('abc')!).lengthSync(), 600000);
    expect(cache.loudnessOf('abc'), -3.5);
  });

  test('the song played longest ago goes first', () async {
    await cache.save('a', song);
    cache.touch('a');
    await cache.save('b', song);
    expect(cache.pathOf('a'), isNull);
    expect(cache.pathOf('b'), isNotNull);
  });

  test('skipped songs and a turned off cache save nothing', () async {
    await cache.save('a', song, wanted: () => false);
    cache.setLimit(0);
    await cache.save('b', song);
    expect(hits, 0);
    expect(dir.listSync(), isEmpty);
  });

  test('a saved song plays from disk', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await dir.create();
    await File('${dir.path}/vid@-2.00.webm').writeAsBytes([1]);
    await cache.load(1, dir: dir);
    final player = _Player();
    const url = 'https://www.youtube.com/watch?v=vid';
    final track = Track(
      id: 'vid',
      title: 'vid',
      artist: '',
      album: '',
      path: url,
      sourceUrl: url,
      duration: const Duration(seconds: 10),
    );
    final audio = AudioProvider(player: player);
    expect(await audio.playTrack(track, playlist: [track]), isTrue);
    final source = player.sources.single;
    final uri = ((source is ClippingAudioSource ? source.child : source)
            as UriAudioSource)
        .uri;
    expect(uri.scheme, 'file');
    expect(audio.currentTrack!.loudnessDb, -2);
  });
}
