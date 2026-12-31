import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/track.dart';
import 'ytmusic_service.dart';

typedef Wanted = ({String title, String artist, int seconds});
typedef SharedList = ({
  String name,
  String? cover,
  int total,
  List<Wanted> songs,
});

bool isAppleMusic(String link) =>
    Uri.tryParse(link.trim())?.host == 'music.apple.com';

Future<SharedList> readAppleMusic(String link) async {
  final uri = Uri.parse(link.trim()).replace(scheme: 'https');
  final res = await http.get(uri, headers: const {
    'User-Agent': 'Mozilla/5.0'
  }).timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) throw FormatException('http ${res.statusCode}');
  return compute(parseAppleMusic, utf8.decode(res.bodyBytes));
}

SharedList parseAppleMusic(String page) {
  final raw = RegExp(
          r'<script[^>]*id="?serialized-server-data"?[^>]*>(.*?)</script>',
          dotAll: true)
      .firstMatch(page);
  if (raw == null) throw const FormatException('no playlist data');
  final sections = jsonDecode(raw[1]!)['data'][0]['data']['sections'] as List;
  List items(String kind) => [
        for (final s in sections)
          if (s['itemKind'] == kind) ...?s['items'] as List?
      ];
  final head = items('containerDetailHeaderLockup').first as Map;
  final songs = <Wanted>[
    for (final t in items('trackLockup'))
      (
        title: t['title'] as String,
        artist: t['artistName'] as String? ?? '',
        seconds: ((t['duration'] as num? ?? 0) / 1000).round(),
      ),
  ];
  return (
    name: head['title'] as String,
    cover: RegExp(r'property="og:image" content="([^"]+)"')
        .firstMatch(page)?[1]
        ?.replaceAll('&amp;', '&'),
    total: head['trackCount'] as int? ?? songs.length,
    songs: songs,
  );
}

List<List<String>> _rows(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  void endCell() {
    row.add(cell.toString().trim());
    cell.clear();
  }

  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c != '"') {
        cell.write(c);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        cell.write(c);
        i++;
      } else {
        quoted = false;
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == ',') {
      endCell();
    } else if (c == '\n') {
      endCell();
      rows.add(row);
      row = [];
    } else {
      cell.write(c);
    }
  }
  endCell();
  rows.add(row);
  return rows;
}

List<Wanted> parseCsv(String text) {
  final rows = _rows(text.replaceFirst('\uFEFF', ''));
  final head = [for (final h in rows.first) h.toLowerCase()];
  int column(List<String> names) =>
      names.map(head.indexOf).firstWhere((i) => i >= 0, orElse: () => -1);
  final title = column(['track name', 'title', 'song', 'track', 'name']);
  final artist = column(
      ['artist name(s)', 'artist names', 'artist name', 'artist', 'artists']);
  final length =
      column(['track duration (ms)', 'duration (ms)', 'duration_ms']);
  if (title < 0 || artist < 0) throw const FormatException('no song columns');
  return [
    for (final row in rows.skip(1))
      if (row.length == head.length && row[title].isNotEmpty)
        (
          title: row[title],
          artist: row[artist],
          seconds: length < 0
              ? 0
              : ((int.tryParse(row[length]) ?? 0) / 1000).round(),
        ),
  ];
}

Set<String> _words(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'''['’]'''), '')
    .replaceAll(RegExp(r'[(\[](feat|ft|with)\b[^)\]]*[)\]]'), '')
    .split(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true))
    .where((w) => w.isNotEmpty)
    .toSet();

double _score(Wanted want, Map<String, dynamic> song) {
  final a = _words(want.title);
  final b = _words('${song['title']}');
  if (a.isEmpty || b.isEmpty) return 0;
  final title = a.intersection(b).length / a.union(b).length;
  final artist =
      _words(want.artist).intersection(_words('${song['channel']}')).isNotEmpty;
  final off = want.seconds == 0 || song['duration'] == null
      ? 5
      : (want.seconds - (song['duration'] as int)).abs();
  if (title < 0.5 || off > 30 || !artist && (title < 1 || off > 2)) return 0;
  return title * 2 + (artist ? 1 : 0) - off / 30;
}

Map<String, dynamic>? bestMatch(Wanted want, List<Map<String, dynamic>> songs) {
  Map<String, dynamic>? best;
  var top = 0.0;
  for (final song in songs) {
    final score = _score(want, song);
    if (score <= top) continue;
    top = score;
    best = song;
  }
  return best;
}

Future<List<Track?>> findSongs(
  List<Wanted> songs, {
  required bool Function() wanted,
  required void Function(int done) onProgress,
}) async {
  final found = List<Track?>.filled(songs.length, null);
  var next = 0;
  var done = 0;
  Future<void> worker() async {
    while (wanted() && next < songs.length) {
      final i = next++;
      final song = songs[i];
      final hits = await const YtMusicService()
          .searchSongs('${song.title} ${song.artist}');
      final match = bestMatch(song, hits);
      if (match != null) found[i] = Track.fromVideo(match);
      if (wanted()) onProgress(++done);
    }
  }

  await Future.wait([for (var i = 0; i < 4; i++) worker()]);
  return found;
}
