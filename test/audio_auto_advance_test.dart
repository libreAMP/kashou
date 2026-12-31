import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kashou/models/track.dart';
import 'package:kashou/providers/audio_provider.dart';
import 'package:kashou/providers/settings_provider.dart';

class FakeAudioPlayer implements AudioPlayer {
  final positionEvents = StreamController<Duration>.broadcast();
  final bufferedEvents = StreamController<Duration>.broadcast();
  final durationEvents = StreamController<Duration?>.broadcast();
  final stateEvents = StreamController<PlayerState>.broadcast();
  final playbackEvents = StreamController<PlaybackEvent>.broadcast();
  final broken = <String>{};
  bool holdPlay = false;
  final loaded = <String>[];
  final volumes = <double>[];

  bool _playing = false;
  double _volume = 1.0;
  Duration _position = Duration.zero;
  final Duration _duration = Duration.zero;

  int playCalls = 0;
  int loadCalls = 0;

  @override
  Stream<Duration> get positionStream => positionEvents.stream;

  @override
  Stream<Duration> get bufferedPositionStream => bufferedEvents.stream;

  @override
  Stream<Duration?> get durationStream => durationEvents.stream;

  @override
  Stream<PlayerState> get playerStateStream => stateEvents.stream;

  @override
  Stream<PlaybackEvent> get playbackEventStream => playbackEvents.stream;

  @override
  Future<void> setLoopMode(LoopMode mode) async {}

  List<String> list = [];
  int? index;
  String _uri(AudioSource s) =>
      ((s is ClippingAudioSource ? s.child : s) as UriAudioSource).uri.path;
  final indexEvents = StreamController<int?>.broadcast();

  void moveToNext() {
    index = index! + 1;
    indexEvents.add(index);
  }

  @override
  Stream<int?> get currentIndexStream => indexEvents.stream;

  @override
  int? get currentIndex => index;

  @override
  List<IndexedAudioSource> get sequence =>
      [for (final p in list) AudioSource.uri(Uri.parse(p))];

  @override
  Future<Duration?> setAudioSources(List<AudioSource> sources,
      {int? initialIndex,
      Duration? initialPosition,
      bool preload = true,
      ShuffleOrder? shuffleOrder}) async {
    list = sources.map(_uri).toList();
    index = initialIndex;
    return null;
  }

  @override
  Future<void> moveAudioSource(int from, int to) async {
    final playing = list[index!];
    list.insert(to, list.removeAt(from));
    index = list.indexOf(playing);
  }

  @override
  Future<void> removeAudioSourceRange(int start, int end) async {
    list.removeRange(start, end);
    if (index! >= end) index = index! - (end - start);
  }

  @override
  Future<void> insertAudioSource(int at, AudioSource source) async {
    final playing = list[index!];
    list.insert(at, _uri(source));
    index = list.indexOf(playing);
  }

  @override
  bool get playing => _playing;

  @override
  double get volume => _volume;

  @override
  Duration get position => _position;

  @override
  Duration get duration => _duration;

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    int? initialIndex,
    bool preload = true,
    Duration? initialPosition,
  }) async {
    loadCalls++;
    final child = source is ClippingAudioSource ? source.child : source;
    if (child is UriAudioSource && broken.contains(child.uri.toString())) {
      processingState = ProcessingState.idle;
      throw Exception('dead stream');
    }
    if (child is UriAudioSource) loaded.add(child.uri.pathSegments.last);
    processingState = ProcessingState.ready;
    list = [_uri(source)];
    index = 0;
    _position = Duration.zero;
    positionEvents.add(_position);
    return null;
  }

  @override
  Future<void> play() async {
    playCalls++;
    _playing = true;
    stateEvents.add(PlayerState(true, ProcessingState.ready));
    if (holdPlay) await Completer<void>().future;
  }

  @override
  ProcessingState processingState = ProcessingState.ready;

  @override
  Future<void> pause() async {
    _playing = false;
    stateEvents.add(PlayerState(false, ProcessingState.ready));
  }

  @override
  Future<void> stop() async {
    _playing = false;
    stateEvents.add(PlayerState(false, ProcessingState.idle));
  }

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume;
    volumes.add(volume);
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    _position = position ?? Duration.zero;
    positionEvents.add(_position);
  }

  @override
  Future<void> dispose() async {
    await positionEvents.close();
    await bufferedEvents.close();
    await durationEvents.close();
    await stateEvents.close();
    await playbackEvents.close();
    await indexEvents.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Track track(String id, String path) => Track(
      id: id,
      title: id,
      artist: '',
      album: '',
      path: path,
      duration: const Duration(seconds: 10),
    );

Future<void> settle() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('new stream advances when completed is late', () async {
    final player = FakeAudioPlayer();
    final provider = AudioProvider(player: player);
    final a = track('a', 'https://example.com/a.m4a');
    final b = track('b', 'https://example.com/b.m4a');

    await provider.playTrack(a, playlist: [a, b]);
    expect(provider.currentTrack?.id, 'a');
    expect(player.playCalls, 1);

    // fresh stream reaches the end without a completed event
    player.positionEvents.add(const Duration(seconds: 10));
    await settle();

    expect(provider.currentTrack?.id, 'b');
    expect(player.playCalls, 2);
  });

  test('played stream advances on completed', () async {
    final player = FakeAudioPlayer();
    final provider = AudioProvider(player: player);
    final a = track('a', 'https://example.com/a.m4a');
    final b = track('b', 'https://example.com/b.m4a');

    await provider.playTrack(a, playlist: [a, b]);
    expect(provider.currentTrack?.id, 'a');

    player.stateEvents.add(PlayerState(true, ProcessingState.completed));
    await settle();

    expect(provider.currentTrack?.id, 'b');
    expect(player.playCalls, 2);
  });

  test('position at end does not double advance', () async {
    final player = FakeAudioPlayer();
    final provider = AudioProvider(player: player);
    final a = track('a', 'https://example.com/a.m4a');
    final b = track('b', 'https://example.com/b.m4a');

    await provider.playTrack(a, playlist: [a, b]);
    player.positionEvents.add(const Duration(seconds: 10));
    player.positionEvents.add(const Duration(seconds: 10));
    await settle();

    expect(provider.currentTrack?.id, 'b');
    expect(player.playCalls, 2);
  });

  test('skip moves past a dead stream', () async {
    final player = FakeAudioPlayer();
    final provider = AudioProvider(player: player);
    final a = track('a', 'https://example.com/a.m4a');
    final b = track('b', 'https://example.com/b.m4a');
    final c = track('c', 'https://example.com/c.m4a');
    player.broken.add(b.path);

    await provider.playTrack(a, playlist: [a, b, c]);
    await provider.skipNext();

    expect(provider.currentTrack?.id, 'c');
    expect(provider.currentIndex, 2);
  });

  test('gapless player list follows queue edits', () async {
    final player = FakeAudioPlayer();
    final settings = SettingsProvider();
    await settle();
    final provider = AudioProvider(player: player, settingsProvider: settings);
    final a = track('a', '/m/a.mp3');
    final b = track('b', '/m/b.mp3');
    final c = track('c', '/m/c.mp3');
    final d = track('d', '/m/d.mp3');

    await provider.playTrack(a, playlist: [a, b, c]);
    expect(player.list, ['/m/a.mp3', '/m/b.mp3', '/m/c.mp3']);

    provider.playTrackNext(c);
    provider.addTracksToQueue([d]);
    provider.moveQueueItem(3, 1);
    await settle();

    expect(provider.queue.map((t) => t.id), ['a', 'd', 'c', 'b']);
    expect(player.list, [for (final t in provider.queue) t.path]);
    expect(player.index, 0);
  });

  test('playTrack returns while the song is still playing', () async {
    final player = FakeAudioPlayer()..holdPlay = true;
    final provider = AudioProvider(player: player);
    final a = track('a', 'https://example.com/a.m4a');

    final ok = await provider
        .playTrack(a, playlist: [a]).timeout(const Duration(seconds: 2));
    expect(ok, isTrue);
    expect(provider.isLoadingTrack, isFalse);
    expect(provider.streamHistory, hasLength(1));
  });

  test('failed skip keeps showing the old song', () async {
    final player = FakeAudioPlayer();
    final provider = AudioProvider(player: player);
    final list = [
      for (final id in ['a', 'b']) track(id, 'https://example.com/$id.m4a')
    ];
    await provider.playTrack(list[0], playlist: list);
    await player.pause();
    player.broken.add(list[1].path);
    await provider.skipNext();
    expect(provider.currentTrack?.id, 'a');
    expect(provider.currentIndex, 0);
  });

  test('failed song goes back to the one still in the player', () async {
    final player = FakeAudioPlayer();
    final provider = AudioProvider(player: player);
    final a = track('a', 'https://example.com/a.m4a');
    final list = [
      for (final id in ['b', 'c'])
        track(id, 'https://www.youtube.com/watch?v=$id')
    ];
    await provider.playTrack(a, playlist: [a]);
    final b = provider.playTrack(list[0], playlist: list);
    expect(await provider.playTrack(list[1], playlist: list), isFalse);
    await b;
    expect(provider.currentTrack?.id, 'a');
    expect(player.playing, isTrue);
  });

  test('old song still ticking does not count as the new one', () async {
    final player = FakeAudioPlayer();
    final provider = AudioProvider(player: player);
    final a = track('a', 'https://example.com/a.m4a');
    final b = track('b', 'https://www.youtube.com/watch?v=b');
    await provider.playTrack(a, playlist: [a]);
    final play = provider.playTrack(b, playlist: [b]);
    player.positionEvents.add(const Duration(seconds: 4));
    expect(await play, isFalse);
    expect(provider.currentTrack?.id, 'a');
    expect(provider.queue.map((t) => t.id), ['a']);
    expect(player.playing, isTrue);
  });

  test('dead link brings the old song back where it was', () async {
    final player = FakeAudioPlayer();
    final provider = AudioProvider(player: player);
    final [a, b, c] = [
      for (final id in ['a', 'b', 'c']) track(id, 'https://example.com/$id.m4a')
    ];
    player.broken.addAll([b.path, c.path]);
    await provider.playTrack(a, playlist: [a, b, c]);
    await provider.seek(const Duration(seconds: 4));
    await settle();
    await provider.playTrack(b, playlist: [b]);
    expect(provider.currentTrack?.id, 'a');
    expect(player.playing, isTrue);
    expect(player.position.inSeconds, 4);

    await settle();
    await provider.skipNext();
    expect(provider.currentTrack?.id, 'a');
    expect(player.playing, isTrue);
    expect(player.position.inSeconds, 4);
  });

  test('skip during a crossfade never loads the skipped song', () async {
    SharedPreferences.setMockInitialValues(
        {'enable_crossfade': true, 'crossfade_duration': 1.0});
    final settings = SettingsProvider();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final player = FakeAudioPlayer()..holdPlay = true;
    final provider = AudioProvider(player: player, settingsProvider: settings);
    final list = [
      for (final id in ['a', 'b', 'c']) track(id, '/tmp/$id.mp3')
    ];
    await provider.playTrack(list[0], playlist: list);
    await settle();
    final b = provider.playTrack(list[1], playlist: list);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    await provider.playTrack(list[2], playlist: list);
    await b;
    expect(player.loaded, isNot(contains('b.mp3')));
    expect(player.loaded.last, 'c.mp3');
    expect(player.volume, 1.0);
  });

  test('shuffled gapless playlist loads each song once', () async {
    SharedPreferences.setMockInitialValues({'enable_gapless': true});
    final settings = SettingsProvider();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final player = FakeAudioPlayer();
    final provider = AudioProvider(player: player, settingsProvider: settings);
    final first = [
      for (final id in ['a', 'b', 'c']) track(id, '/tmp/$id.mp3')
    ];
    final next = [
      for (final id in ['d', 'e', 'f', 'g']) track(id, '/tmp/$id.mp3')
    ];
    await provider.playTrack(first[0], playlist: first);
    provider.setShuffleMode(ShuffleMode.songs);
    await settle();
    await provider.playTrack(next[0], playlist: next);
    await settle();
    expect(player.list, provider.queue.map((t) => t.path).toList());
    expect(player.list.toSet(), hasLength(4));
  });

  test('queue comes back after a restart', () async {
    final list = [
      for (final id in ['a', 'b']) track(id, 'https://example.com/$id.m4a')
    ];
    final before = AudioProvider(player: FakeAudioPlayer());
    await before.playTrack(list[1], playlist: list);
    await before.seek(const Duration(seconds: 6));
    await Future<void>.delayed(const Duration(milliseconds: 1200));

    final player = FakeAudioPlayer();
    final after = AudioProvider(player: player);
    await after.restoreSession(const []);
    expect(after.queue.map((t) => t.id), ['a', 'b']);
    expect(after.currentTrack?.id, 'b');
    expect(after.position, const Duration(seconds: 6));
    expect(player.playCalls, 0);

    await after.togglePlayPause();
    await settle();
    expect(player.playCalls, 1);
    expect(player.position, const Duration(seconds: 6));
  });

  test('sleep at the end of a song does not start the next', () async {
    final player = FakeAudioPlayer();
    final provider = AudioProvider(player: player);
    final list = [
      for (final id in ['a', 'b']) track(id, 'https://example.com/$id.m4a')
    ];
    await provider.playTrack(list[0], playlist: list);
    provider.sleepWhenTrackEnds();
    player.stateEvents.add(PlayerState(true, ProcessingState.completed));
    await settle();
    player.stateEvents.add(PlayerState(false, ProcessingState.completed));
    await settle();
    expect(player.playing, isFalse);
    expect(provider.currentTrack?.id, 'a');
    expect(provider.sleepAfterTrack, isFalse);
  });

  test('next stream waits in the player and takes over', () async {
    final player = FakeAudioPlayer();
    final settings = SettingsProvider();
    await settle();
    final provider = AudioProvider(
        player: player, settingsProvider: settings, lineUpStreams: true);
    final list = [
      for (final id in ['a', 'b', 'c']) track(id, 'https://example.com/$id.m4a')
    ];
    await provider.playTrack(list[0], playlist: list);
    await settle();
    expect(player.list, ['/a.m4a', '/b.m4a']);

    player.positionEvents.add(const Duration(seconds: 10));
    await settle();
    expect(player.loadCalls, 1);

    player.moveToNext();
    await settle();
    await settle();
    expect(provider.currentTrack?.id, 'b');
    expect(player.loadCalls, 1);
    expect(player.list, ['/b.m4a', '/c.m4a']);

    provider.playTrackNext(track('d', 'https://example.com/d.m4a'));
    await settle();
    await settle();
    expect(player.list, ['/b.m4a', '/d.m4a']);

    provider.setRepeatMode(RepeatMode.one);
    await settle();
    expect(player.list, ['/b.m4a']);
    provider.setRepeatMode(RepeatMode.off);
    await settle();
    expect(player.list, ['/b.m4a', '/d.m4a']);
    provider.sleepWhenTrackEnds();
    await settle();
    expect(player.list, ['/b.m4a']);
  });
}
