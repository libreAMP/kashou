import 'dart:convert';
import 'dart:io';

import 'package:audiotags/audiotags.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';

const _audioExts = {'.m4a', '.webm', '.opus', '.mp3', '.flac', '.ogg', '.aac'};

class DownloadStore {
  static Future<Directory> dir() async {
    // ios wipes tmp so keep them in documents
    if (Platform.isIOS) return (await _privateDir()).create(recursive: true);
    try {
      final downloadsDir = await getDownloadsDirectory();
      if (downloadsDir != null) return downloadsDir;
    } catch (_) {}

    try {
      final externalDir = await getExternalStorageDirectory();
      if (externalDir != null) {
        final musicDir = Directory('${externalDir.path}/Music');
        if (!await musicDir.exists()) {
          await musicDir.create(recursive: true);
        }
        return musicDir;
      }
    } catch (_) {}

    final tempDir = await getTemporaryDirectory();
    final downloadDir = Directory('${tempDir.path}/Downloads');
    if (!await downloadDir.exists()) {
      await downloadDir.create(recursive: true);
    }
    return downloadDir;
  }

  static Future<Directory> _privateDir() async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/Downloads');
  }

  static Future<Directory> writableDir() async {
    final d = await dir();
    try {
      final probe = File('${d.path}/.kashou');
      await probe.writeAsString('');
      await probe.delete();
      return d;
    } on FileSystemException {
      return (await _privateDir()).create(recursive: true);
    }
  }

  static Future<List<File>> _files() async {
    final out = <String, File>{};
    for (final open in [dir, _privateDir]) {
      try {
        for (final f in (await open()).listSync().whereType<File>()) {
          out[f.path] = f;
        }
      } catch (_) {}
    }
    return out.values.toList();
  }

  static Map<String, String> _artIds = {};
  static bool _artIdsLoaded = false;

  // m4a picture tags dont survive the tagger so keep the video id
  static Future<void> _ensureArtIds() async {
    if (_artIdsLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('dl_art');
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _artIds = decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
        }
      }
    } catch (_) {}
    _artIdsLoaded = true;
  }

  static Future<Map<String, String>> loadArtIds() async {
    await _ensureArtIds();
    return _artIds;
  }

  static Future<void> rememberArt(String path, String videoId) async {
    try {
      await _ensureArtIds();
      _artIds[path] = videoId;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('dl_art', jsonEncode(_artIds));
    } catch (_) {}
  }

  static Future<List<Track>> tracks() async {
    final artIds = await loadArtIds();

    final files = (await _files()).where((f) {
      final dot = f.path.lastIndexOf('.');
      return dot > 0 &&
          _audioExts.contains(f.path.substring(dot).toLowerCase());
    }).toList()
      ..sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));

    final out = <Track>[];
    for (final f in files) {
      Tag? tag;
      try {
        tag = await AudioTags.read(f.path);
      } catch (_) {}
      final name = f.uri.pathSegments.last;
      final stem = name.substring(0, name.lastIndexOf('.'));
      final parts = stem.split(' - ');
      final hasArt = tag?.pictures.isNotEmpty ?? false;
      final vid = hasArt ? null : artIds[f.path];
      out.add(Track(
        id: f.path,
        title: tag?.title ?? parts.first,
        artist: tag?.trackArtist ??
            (parts.length > 1 ? parts.sublist(1).join(' - ') : 'Unknown'),
        album: tag?.album ?? 'Downloads',
        path: f.path,
        duration: Duration(seconds: tag?.duration ?? 0),
        albumArt: hasArt ? tag!.pictures.first.bytes : null,
        sourceUrl: vid != null ? 'https://www.youtube.com/watch?v=$vid' : null,
      ));
    }
    return out;
  }
}
