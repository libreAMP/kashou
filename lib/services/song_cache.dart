import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'range_download.dart';
import 'ytdl_service.dart';

typedef _Song = ({File file, int size, double? loudnessDb});

class SongCache extends ChangeNotifier {
  SongCache._();

  static final instance = SongCache._();

  final _songs = <String, _Song>{};
  Directory? _dir;
  int _limit = 0;
  Future<void> _jobs = Future.value();

  int get size => _songs.values.fold(0, (sum, s) => sum + s.size);
  int get count => _songs.length;

  Future<void> load(int limitMb, {Directory? dir}) async {
    try {
      dir ??= Directory('${(await getApplicationCacheDirectory()).path}/songs');
      await dir.create(recursive: true);
      final found = <(File, FileStat)>[];
      await for (final f in dir.list()) {
        if (f is! File) continue;
        if (f.path.endsWith('.part')) {
          await f.delete();
        } else {
          found.add((f, await f.stat()));
        }
      }
      found.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
      _songs.clear();
      for (final (file, stat) in found) {
        final name = file.uri.pathSegments.last.split('@');
        if (name.length != 2) continue;
        final tail = name[1];
        _songs[name[0]] = (
          file: file,
          size: stat.size,
          loudnessDb: double.tryParse(tail.substring(0, tail.lastIndexOf('.'))),
        );
      }
      _dir = dir;
      setLimit(limitMb);
    } catch (e) {
      debugPrint('[Cache] unavailable: $e');
    }
  }

  void setLimit(int mb) {
    _limit = mb << 20;
    _trim();
  }

  String? pathOf(String? id) {
    final song = _songs[id];
    if (song == null) return null;
    if (song.file.existsSync()) return song.file.path;
    _songs.remove(id);
    return null;
  }

  double? loudnessOf(String? id) => _songs[id]?.loudnessDb;

  void touch(String? id) {
    final song = _songs.remove(id);
    if (song == null) return;
    _songs[id!] = song;
    song.file.setLastModified(DateTime.now()).ignore();
  }

  Future<void> save(
    String id,
    Future<ResolvedAudioStream?> Function() resolve, {
    bool Function()? wanted,
  }) =>
      _jobs = _jobs.then((_) => _save(id, resolve, wanted ?? () => true));

  Future<void> _save(
    String id,
    Future<ResolvedAudioStream?> Function() resolve,
    bool Function() wanted,
  ) async {
    bool go() => _limit > 0 && wanted();
    final dir = _dir;
    if (dir == null || !go() || pathOf(id) != null) return;
    final part = File('${dir.path}/$id.part');
    try {
      final stream = await resolve();
      if (stream == null || stream.url.contains('.m3u8')) return;
      await downloadRanges(stream.url, part, wanted: go);
      final webm =
          Uri.parse(stream.url).queryParameters['mime']?.contains('webm') ??
              false;
      final loudness = stream.loudnessDb?.toStringAsFixed(2) ?? '';
      final file = await part
          .rename('${dir.path}/$id@$loudness.${webm ? 'webm' : 'm4a'}');
      _songs[id] = (
        file: file,
        size: await file.length(),
        loudnessDb: stream.loudnessDb,
      );
      _trim();
    } catch (e) {
      debugPrint('[Cache] $id not saved');
      if (await part.exists()) await part.delete();
    }
  }

  void _trim() {
    var total = size;
    for (final id in _songs.keys.toList()) {
      if (total <= _limit) break;
      total -= _songs[id]!.size;
      drop(id);
    }
    notifyListeners();
  }

  void drop(String? id) => _songs.remove(id)?.file.delete().ignore();

  void clear() {
    _songs.keys.toList().forEach(drop);
    notifyListeners();
  }
}
