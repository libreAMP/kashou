import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../providers/audio_provider.dart';
import 'media_library.dart';

class PlayerWidget {
  PlayerWidget._();

  static final instance = PlayerWidget._();
  static const _channel = MethodChannel('com.libreamp.kashou/widget');

  Timer? _wait;
  Object? _shown;
  Uint8List? _art;

  void attach(AudioProvider audio) {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    _channel.setMethodCallHandler(
        (call) => MediaLibrary.instance.press(call.method));
    audio.addListener(() {
      _wait ??= Timer(const Duration(milliseconds: 200), () {
        _wait = null;
        _show(audio);
      });
    });
  }

  void _show(AudioProvider audio) {
    final track = audio.currentTrack;
    final art = track?.albumArt;
    final playing = audio.isPlaying || audio.isLoadingTrack;
    final state = (track?.title, track?.artist, playing);
    if (state == _shown && identical(art, _art)) return;
    final first = _shown == null;
    final newArt = first || !identical(art, _art);
    _shown = state;
    _art = art;
    _channel.invokeMethod('show', {
      'title': track?.title,
      'artist': track?.artist,
      'playing': playing,
      if (newArt) 'art': art,
    }).catchError((_) => _shown = null);
  }
}
