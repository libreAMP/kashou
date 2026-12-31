import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'play_log.dart';

typedef Backup = Map<String, dynamic>;

const _songLists = {'favorite_tracks_v2', 'playlists_v1', 'stream_history_v1'};

const _keys = {
  ..._songLists,
  'disliked_songs',
  'recent_tracks',
  'search_history',
  'custom_music_paths',
  'eq_settings_v2',
  'library_sort',
  'library_tab_order',
  'appearance',
  'theme_mode',
  'use_material_you',
  'pure_black',
  'reduce_animations',
  'theme_source',
  'accent_color',
  'font_family',
  'layout_mode',
  'enable_gapless',
  'enable_crossfade',
  'crossfade_duration',
  'enable_replay_gain',
  'enable_casting',
  'autoplay',
  'latin_lyrics',
  'stream_quality',
  'skip_non_music',
  'skip_silence',
  'buffer_size',
  'song_cache_mb',
  'minimal_bottom_bar',
  'wave_seek_bar',
  'enable_search_history',
};

Object? _withoutStreams(Object? json) => switch (json) {
      List l => [for (final v in l) _withoutStreams(v)],
      Map m => {
          for (final e in m.entries)
            e.key: e.key == 'path' && '${e.value}'.contains('googlevideo')
                ? m['sourceUrl'] ?? ''
                : _withoutStreams(e.value),
        },
      _ => json,
    };

Uint8List _pack(Backup backup) {
  final prefs = backup['prefs'] as Map;
  for (final key in _songLists) {
    if (prefs[key] case final String raw) {
      prefs[key] = jsonEncode(_withoutStreams(jsonDecode(raw)));
    }
  }
  return Uint8List.fromList(gzip.encode(utf8.encode(jsonEncode(backup))));
}

Backup _unpack(Uint8List bytes) {
  final backup = jsonDecode(utf8.decode(gzip.decode(bytes))) as Backup;
  if (backup['kashou'] != 1) throw const FormatException('not a backup');
  final prefs = backup['prefs'] as Map;
  for (final key in _songLists) {
    if (prefs[key] case final String raw) jsonDecode(raw) as List;
  }
  return backup;
}

Future<File> _cover(String id) async =>
    File('${(await getApplicationDocumentsDirectory()).path}/playlist_$id.jpg');

List _playlists(Map prefs) =>
    jsonDecode(prefs['playlists_v1'] as String? ?? '[]') as List;

Future<Uint8List> createBackup() async {
  final prefs = await SharedPreferences.getInstance();
  final values = {
    for (final key in _keys)
      if (prefs.get(key) case final value?) key: value,
  };
  final covers = <String, String>{};
  for (final p in _playlists(values)) {
    final file = await _cover('${p['id']}');
    if (await file.exists()) {
      covers['${p['id']}'] = base64Encode(await file.readAsBytes());
    }
  }
  return compute(_pack, {
    'kashou': 1,
    'at': DateTime.now().millisecondsSinceEpoch,
    'prefs': values,
    'covers': covers,
    'plays': await PlayLog.instance.read(),
  });
}

Future<Backup> readBackup(Uint8List bytes) => compute(_unpack, bytes);

({DateTime at, int playlists, int liked, int plays}) describeBackup(Backup b) {
  final prefs = b['prefs'] as Map;
  final plays = b['plays'] as List;
  return (
    at: DateTime.fromMillisecondsSinceEpoch(b['at'] as int),
    playlists: _playlists(prefs).length,
    liked: (jsonDecode(prefs['favorite_tracks_v2'] as String? ?? '[]') as List)
        .length,
    plays: plays.where((p) => p['title'] != null).length,
  );
}

Future<void> restoreBackup(Backup backup) async {
  final values = backup['prefs'] as Map;
  final playlists = _playlists(values);
  final covers = backup['covers'] as Map;
  for (final p in playlists) {
    final data = covers['${p['id']}'];
    if (data == null) continue;
    final file = await _cover('${p['id']}'.replaceAll(RegExp(r'\W'), ''));
    await file.writeAsBytes(base64Decode(data as String));
    p['coverImage'] = file.path;
  }
  final prefs = await SharedPreferences.getInstance();
  for (final key in _keys) {
    final value = key == 'playlists_v1' ? jsonEncode(playlists) : values[key];
    await switch (value) {
      final bool v => prefs.setBool(key, v),
      final int v => prefs.setInt(key, v),
      final double v => prefs.setDouble(key, v),
      final String v => prefs.setString(key, v),
      final List v => prefs.setStringList(key, v.cast<String>()),
      _ => prefs.remove(key),
    };
  }
  await PlayLog.instance.replace((backup['plays'] as List).cast<Play>());
}
