import 'dart:io';
import 'dart:math' show min;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/track.dart';
import 'cast_service.dart';
import 'media_library.dart';

// the buffer size setting maps to player buffer durations, set at construction
AudioLoadConfiguration _loadConfigFor(int bufferSize) {
  final seconds = switch (bufferSize) {
    1024 => 20,
    4096 => 120,
    _ => 50,
  };
  return AudioLoadConfiguration(
    androidLoadControl: AndroidLoadControl(
      minBufferDuration: Duration(seconds: seconds),
      maxBufferDuration: Duration(seconds: seconds * 2),
    ),
    darwinLoadControl: DarwinLoadControl(
      preferredForwardBufferDuration: Duration(seconds: seconds),
    ),
  );
}

Future<Uint8List?> _centerCrop(Uint8List bytes, double aspect) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final src = frame.image;
    final insets = await _sideBarInsets(src);
    final left = src.width * insets[0];
    final regionW = src.width * (1 - insets[0] - insets[1]);
    final h = min(regionW / aspect, src.height.toDouble());
    final w = h * aspect;
    final dx = left + (regionW - w) / 2;
    final dy = (src.height - h) / 2;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImageRect(
      src,
      ui.Rect.fromLTWH(dx, dy, w, h),
      ui.Rect.fromLTWH(0, 0, w, h),
      ui.Paint(),
    );
    final out = await recorder.endRecording().toImage(w.toInt(), h.toInt());
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}

// square uploads ship dark side bars baked into the wide thumbs
Future<List<double>> _sideBarInsets(ui.Image src) async {
  const pw = 64;
  const ph = 36;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawImageRect(
    src,
    ui.Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
    ui.Rect.fromLTWH(0, 0, pw.toDouble(), ph.toDouble()),
    ui.Paint(),
  );
  final probe = await recorder.endRecording().toImage(pw, ph);
  final data = await probe.toByteData(format: ui.ImageByteFormat.rawRgba);
  probe.dispose();
  if (data == null) return const [0, 0];
  final px = data.buffer.asUint8List();
  double lum(int x) {
    var sum = 0;
    for (var y = 0; y < ph; y++) {
      final i = (y * pw + x) * 4;
      sum += (px[i] * 3 + px[i + 1] * 6 + px[i + 2] * 3) ~/ 12;
    }
    return sum / ph;
  }

  if (lum(0) > 24 || lum(pw - 1) > 24) return const [0, 0];
  var first = 0;
  while (first < pw ~/ 2 && lum(first) < 24) {
    first++;
  }
  var last = pw - 1;
  while (last > pw ~/ 2 && lum(last) < 24) {
    last--;
  }
  if (first >= pw ~/ 2 || last <= pw ~/ 2) return const [0, 0];
  final l = first / pw;
  final r = (pw - 1 - last) / pw;
  if (l > 0.35 || r > 0.35) return const [0, 0];
  return [l, r];
}

class AudioPlayerService {
  static AudioHandler? _audioHandler;
  static Future<void>? _init;

  static Future<void> initialize() => _init ??= _initialize();

  static Future<void> _initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final bufferSize = prefs.getInt('buffer_size') ?? 2048;

    // audio_service only implements android/ios/macos; desktop plays
    // straight through the plain player
    if (Platform.isLinux || Platform.isWindows) return;

    try {
      _audioHandler = await AudioService.init(
        builder: () => AudioPlayerHandler(bufferSize),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.libreamp.kashou.audio',
          androidNotificationChannelName: 'Kashou Audio Service',
          androidStopForegroundOnPause: true,
          androidShowNotificationBadge: true,
          androidNotificationIcon: 'drawable/ic_stat_kashou',
          androidBrowsableRootExtras: {
            'android.media.browse.SEARCH_SUPPORTED': true,
          },
        ),
      );
    } catch (e) {
      debugPrint('Error initializing audio service: $e');
    }
  }

  static AudioHandler? get audioHandler => _audioHandler;
}

class AudioPlayerHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  final AndroidLoudnessEnhancer loudness = AndroidLoudnessEnhancer();
  late final AudioPlayer _player;
  Function()? onSkipNext;
  Function()? onSkipPrevious;
  Future<void> Function()? onResume;
  File? _lastArt;
  int _itemSeq = 0;
  int _loads = 0;
  bool _held = false;
  bool _interrupted = false;

  AudioPlayerHandler(int bufferSize) {
    loudness.setEnabled(true);
    _player = AudioPlayer(
      audioLoadConfiguration: _loadConfigFor(bufferSize),
      audioPipeline: AudioPipeline(androidAudioEffects: [loudness]),
    );
    _player.playbackEventStream
        .map(_transformEvent)
        .listen(playbackState.add, onError: (_) {});
  }

  AudioPlayer get player => _player;

  void updateDuration(Duration duration) {
    final current = mediaItem.value;
    if (current != null) {
      mediaItem.add(current.copyWith(duration: duration));
    }
  }

  Future<void> setTrackMediaItem(Track track) async {
    final seq = ++_itemSeq;
    Uri? artUri;
    if (track.albumArt != null) {
      try {
        final tempDir = await getTemporaryDirectory();
        const aspect = 1.0;
        // the name carries the byte length
        final artFile = File(
            '${tempDir.path}/album_art_${track.id.hashCode}_${track.albumArt!.length}_$aspect.jpg');
        if (!await artFile.exists()) {
          final art = await _centerCrop(track.albumArt!, aspect);
          final part = File('${artFile.path}.$seq');
          await part.writeAsBytes(art ?? track.albumArt!);
          await part.rename(artFile.path);
          final old = _lastArt;
          if (old != null && old.path != artFile.path) {
            old.delete().catchError((_) => old);
          }
        }
        _lastArt = artFile;
        artUri = Uri.file(artFile.path);
      } catch (e) {
        debugPrint('Error saving album art to file: $e');
      }
    } else if (track.sourceUrl != null) {
      final videoId = Uri.tryParse(track.sourceUrl!)?.queryParameters['v'];
      if (videoId != null) {
        // hqdefault ships with black bars baked in
        artUri = Uri.parse('https://i.ytimg.com/vi/$videoId/mqdefault.jpg');
      }
    }

    if (seq != _itemSeq) return;
    mediaItem.add(
      MediaItem(
        id: '${track.id}_${track.albumArt?.length ?? 0}',
        title: track.title,
        artist: track.artist,
        album: track.album,
        duration: track.duration > Duration.zero ? track.duration : null,
        artUri: artUri,
      ),
    );
    // some system ui caches the notification until the state changes
    refresh();
    Future.delayed(const Duration(milliseconds: 500), refresh);
  }

  bool get interrupted => _interrupted;
  set interrupted(bool value) {
    _interrupted = value;
    refresh();
  }

  Future<T> holdWhile<T>(Future<T> Function() load) async {
    if (_loads++ == 0) _held = playbackState.value.playing;
    try {
      return await load();
    } finally {
      if (--_loads == 0) {
        _held = false;
        refresh();
      }
    }
  }

  void refresh() => playbackState.add(_transformEvent(_player.playbackEvent));

  static const _voiceActions = {
    MediaAction.playFromMediaId,
    MediaAction.playFromSearch,
  };

  PlaybackState _transformEvent(PlaybackEvent event) {
    // os keeps the session alive on stale controls
    if (mediaItem.value == null) {
      return PlaybackState(
        controls: const [],
        systemActions: _voiceActions,
        processingState: AudioProcessingState.idle,
        playing: false,
      );
    }
    final cast = CastService.instance;
    final playing = cast.isCasting
        ? cast.isCastPlaying
        : _player.playing || _held || _interrupted;
    return PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (playing) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        ..._voiceActions,
        MediaAction.skipToQueueItem,
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
        MediaAction.playPause,
        MediaAction.play,
        MediaAction.pause,
        MediaAction.stop,
        MediaAction.skipToNext,
        MediaAction.skipToPrevious,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: cast.isCasting
          ? AudioProcessingState.ready
          : {
              ProcessingState.idle: playing
                  ? AudioProcessingState.loading
                  : AudioProcessingState.idle,
              ProcessingState.loading: AudioProcessingState.loading,
              ProcessingState.buffering: AudioProcessingState.buffering,
              ProcessingState.ready: AudioProcessingState.ready,
              ProcessingState.completed: AudioProcessingState.completed,
            }[_player.processingState]!,
      playing: playing,
      updatePosition: cast.isCasting ? cast.castPosition : _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _interrupted ? 0 : _player.speed,
      queueIndex: queue.value.isNotEmpty ? 0 : null,
    );
  }

  @override
  Future<void> play() {
    if (mediaItem.value == null) return Future.value();
    if (CastService.instance.isCasting) return CastService.instance.play();
    if (_player.audioSource == null && onResume != null) return onResume!();
    return _player.play();
  }

  @override
  Future<void> pause() async {
    if (CastService.instance.isCasting) return CastService.instance.pause();
    _held = _interrupted = false;
    await _player.pause();
    refresh();
  }

  @override
  Future<void> click([MediaButton button = MediaButton.media]) async {
    switch (button) {
      case MediaButton.media:
        if (playbackState.value.playing) {
          await pause();
        } else {
          await play();
        }
        break;
      case MediaButton.next:
        await skipToNext();
        break;
      case MediaButton.previous:
        await skipToPrevious();
        break;
    }
  }

  @override
  Future<void> stop() async {
    _held = _interrupted = false;
    await CastService.instance.stop();
    await _player.stop();
    mediaItem.add(null);
    playbackState.add(
      PlaybackState(
        controls: const [],
        systemActions: _voiceActions,
        processingState: AudioProcessingState.idle,
        playing: false,
      ),
    );
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => CastService.instance.isCasting
      ? CastService.instance.seek(position)
      : _player.seek(position);

  @override
  Future<List<MediaItem>> getChildren(String parentMediaId,
          [Map<String, dynamic>? options]) =>
      MediaLibrary.instance.children(parentMediaId);

  @override
  Future<List<MediaItem>> search(String query,
          [Map<String, dynamic>? extras]) =>
      MediaLibrary.instance.search(query);

  @override
  Future<void> playFromMediaId(String mediaId,
      [Map<String, dynamic>? extras]) async {
    if (!await MediaLibrary.instance.playId(mediaId)) {
      _fail('Couldnt play that');
    }
  }

  @override
  Future<void> playFromSearch(String query,
      [Map<String, dynamic>? extras]) async {
    if (!await MediaLibrary.instance.playSearch(query)) {
      _fail('Couldnt find $query');
    }
  }

  @override
  Future<void> skipToQueueItem(int index) =>
      MediaLibrary.instance.skipTo(index);

  void _fail(String message) => playbackState.add(playbackState.value.copyWith(
        processingState: AudioProcessingState.error,
        errorMessage: message,
      ));

  @override
  Future<void> skipToNext() async {
    if (onSkipNext != null) {
      onSkipNext!();
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (onSkipPrevious != null) {
      onSkipPrevious!();
    }
  }
}
