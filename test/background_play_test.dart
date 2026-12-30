import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kashou/services/audio_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AudioPlayerHandler handler;
  late List<PlaybackState> states;

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('com.ryanheise.audio_session'),
            (call) async => null);
    handler = AudioPlayerHandler(2048);
    handler.mediaItem.add(const MediaItem(id: 'a', title: 'a'));
    handler.player.play();
    await pumpEventQueue();
    states = [];
    handler.playbackState.skip(1).listen(states.add);
  });

  test('stays in the foreground between songs', () async {
    await handler.holdWhile(() async {
      await handler.player.pause();
      await pumpEventQueue();
      handler.player.play();
    });
    await pumpEventQueue();
    expect(states, isNotEmpty);
    expect(states.every((s) => s.playing), isTrue);
    expect(states.any((s) => s.processingState == AudioProcessingState.idle),
        isFalse);
  });

  test('lets go when nothing could play', () async {
    await handler.holdWhile(() => handler.player.pause());
    await pumpEventQueue();
    expect(states.last.playing, isFalse);
  });

  test('pausing wins over a load and a call', () async {
    await handler.holdWhile(() async {
      await handler.pause();
      await pumpEventQueue();
      expect(states.last.playing, isFalse);
    });
    handler.interrupted = true;
    expect(handler.playbackState.value.playing, isTrue);
    await handler.pause();
    expect(handler.playbackState.value.playing, isFalse);
  });
}
