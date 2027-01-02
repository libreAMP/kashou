import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/track.dart';
import '../providers/audio_provider.dart';
import 'scrobbler.dart';

typedef Play = Map<String, dynamic>;

class PlayLog {
  PlayLog._();

  static final instance = PlayLog._();

  AudioProvider? _audio;
  Future<void> _writes = Future.value();
  Track? _track;
  Duration _last = Duration.zero;
  int _heard = 0;
  int _unsaved = 0;
  bool _counted = false;

  void attach(AudioProvider audio) {
    _audio?.removeListener(_onChange);
    _audio?.positionTick.removeListener(_onTick);
    _audio = audio
      ..addListener(_onChange)
      ..positionTick.addListener(_onTick);
  }

  void _onChange() {
    final audio = _audio!;
    if (!audio.isPlaying || audio.currentTrack?.id != _track?.id) _save();
  }

  void _onTick() {
    final audio = _audio!;
    final now = audio.positionTick.value;
    final track = audio.currentTrack;
    final step = (now - _last).inSeconds;
    _last = now;
    if (track == null) return;
    if (track.id != _track?.id || _counted && step < 0 && now.inSeconds < 3) {
      _save();
      _track = track;
      _heard = 0;
      _counted = false;
      return;
    }
    if (step < 1 || step > 2 || !audio.isPlaying) return;
    _heard += step;
    _unsaved += step;
    final length = max(track.duration.inSeconds, audio.duration.inSeconds);
    if (_counted || length < 30 || _heard < min(240, length / 2)) return;
    _counted = true;
    final play = {
      't': DateTime.now().millisecondsSinceEpoch ~/ 1000 - _heard,
      'id': track.id,
      'title': track.title,
      'artist': track.artist.replaceFirst(RegExp(r'\s*-\s*Topic$'), ''),
      'album': track.album,
      if (track.isOnline)
        'url': track.isServer ? track.path : track.sourceUrl ?? track.path,
      if (track.thumbnailUrl != null) 'art': track.thumbnailUrl,
    };
    _append(play);
    Scrobbler.instance.add(play);
    audio.cacheCurrent();
  }

  void _save() {
    if (_unsaved == 0) return;
    _append({
      't': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'secs': _unsaved,
    });
    _unsaved = 0;
  }

  Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/plays.jsonl');

  void _append(Play play) => _writes = _writes.then((_) async {
        await (await _file())
            .writeAsString('${jsonEncode(play)}\n', mode: FileMode.append);
      }).catchError((Object e) => debugPrint('[Plays] not saved: $e'));

  Future<List<Play>> read() async {
    _save();
    await _writes;
    final file = await _file();
    if (!await file.exists()) return [];
    return compute(parse, await file.readAsString());
  }

  static List<Play> parse(String text) {
    final out = <Play>[];
    for (final line in const LineSplitter().convert(text)) {
      try {
        out.add(jsonDecode(line) as Play);
      } catch (_) {}
    }
    return out;
  }

  Future<void> replace(List<Play> plays) => _writes = _writes.then((_) async {
        await (await _file())
            .writeAsString(plays.map((p) => '${jsonEncode(p)}\n').join());
      });

  Future<void> clear() => _writes = _writes.then((_) async {
        final file = await _file();
        if (await file.exists()) await file.delete();
      });
}

class Recap {
  Recap(List<Play> plays, DateTime month)
      : days = List.filled(DateTime(month.year, month.month + 1, 0).day, 0) {
    for (final play in plays) {
      final at = DateTime.fromMillisecondsSinceEpoch((play['t'] as int) * 1000);
      if (at.year != month.year || at.month != month.month) continue;
      final secs = play['secs'] as int? ?? 0;
      seconds += secs;
      days[at.day - 1] += secs;
      hours[at.hour] += secs;
      if (play['title'] == null) continue;
      count++;
      _songs.putIfAbsent('${play['id']}', () => []).add(play);
      final artist = '${play['artist']}';
      _artists[artist] = (_artists[artist] ?? 0) + 1;
    }
  }

  final List<int> days;
  final hours = List.filled(24, 0);
  int seconds = 0;
  int count = 0;
  final _songs = <String, List<Play>>{};
  final _artists = <String, int>{};

  int get peak => hours.indexOf(hours.reduce(max));

  List<(Play, int)> get songs => [
        for (final s in _songs.values) (s.last, s.length)
      ]..sort((a, b) => b.$2.compareTo(a.$2));

  List<(String, int)> get artists => [
        for (final MapEntry(:key, :value) in _artists.entries) (key, value)
      ]..sort((a, b) => b.$2.compareTo(a.$2));
}
