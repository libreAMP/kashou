import 'dart:convert';

import 'package:http/http.dart' as http;

class LyricLine {
  LyricLine(this.time, this.text);

  final Duration time;
  final String text;
}

class LyricsResult {
  LyricsResult({this.lines = const [], this.plain = '', this.failed = false});

  final List<LyricLine> lines;
  final String plain;
  final bool failed;

  bool get isEmpty => lines.isEmpty && plain.trim().isEmpty;
}

class LyricsService {
  static const _ua = {'User-Agent': 'kashou/1.0'};
  static final RegExp _lrcTime = RegExp(r'\[(\d+):(\d+)(?:[.:](\d+))?\]');

  static final _cache = <String, LyricsResult>{};
  static final _junk = RegExp(
      r'\s*[(\[][^)\]]*(official|video|audio|lyric|visualizer|\bmv\b|\bhd\b|\b4k\b|remaster)[^)\]]*[)\]]',
      caseSensitive: false);

  static final _edition = RegExp(
      r'^(\d{4} )?(live|remaster(ed)?|acoustic|radio edit|single|album|demo|mono|stereo|bonus|extended|original)\b',
      caseSensitive: false);

  static Future<LyricsResult> fetch(String title, String artist,
      {Duration? duration}) async {
    var t = title.replaceAll(_junk, '').trim();
    var a = artist
        .replaceAll(RegExp(r'\s*-\s*Topic$|VEVO$', caseSensitive: false), '')
        .trim();
    final dash = t.indexOf(' - ');
    if (dash > 0) {
      final left = t.substring(0, dash).trim();
      final right = t.substring(dash + 3).trim();
      if (_edition.hasMatch(right) && left.toLowerCase() != a.toLowerCase()) {
        t = left;
      } else {
        a = left;
        t = right;
      }
    }
    final secs = duration?.inSeconds ?? 0;
    final key = '$a|$t|$secs';
    final hit = _cache[key];
    if (hit != null) return hit;

    Map<String, dynamic>? json;
    try {
      var resp = await http
          .get(
            Uri.https('lrclib.net', '/api/get', {
              'artist_name': a,
              'track_name': t,
              if (secs > 0) 'duration': '$secs',
            }),
            headers: _ua,
          )
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        json = jsonDecode(resp.body) as Map<String, dynamic>;
      } else {
        final search = await http
            .get(
              Uri.https('lrclib.net', '/api/search', {'q': '$t $a'}),
              headers: _ua,
            )
            .timeout(const Duration(seconds: 10));
        if (search.statusCode != 200) return LyricsResult(failed: true);
        final list = (jsonDecode(search.body) as List)
            .cast<Map<String, dynamic>>()
            .where((m) =>
                secs == 0 || ((m['duration'] as num? ?? 0) - secs).abs() <= 5);
        json = list.firstOrNull;
      }
    } catch (_) {
      return LyricsResult(failed: true);
    }
    if (json == null) return _cache[key] = LyricsResult();
    final synced = json['syncedLyrics'] as String?;
    final plain = json['plainLyrics'] as String? ?? '';
    return _cache[key] = LyricsResult(
      lines: synced != null ? _parseLrc(synced) : const [],
      plain: plain,
    );
  }

  static List<LyricLine> _parseLrc(String lrc) {
    final out = <LyricLine>[];
    for (final line in lrc.split('\n')) {
      final matches = _lrcTime.allMatches(line).toList();
      if (matches.isEmpty) continue;
      final text = line.substring(matches.last.end).trim();
      if (text.isEmpty) continue;
      for (final m in matches) {
        final min = int.tryParse(m.group(1)!) ?? 0;
        final sec = int.tryParse(m.group(2)!) ?? 0;
        final frac = m.group(3);
        final rawMs = frac == null
            ? '0'
            : (frac.length > 3 ? frac.substring(0, 3) : frac.padRight(3, '0'));
        final ms = int.tryParse(rawMs) ?? 0;
        out.add(LyricLine(
          Duration(minutes: min, seconds: sec, milliseconds: ms),
          text,
        ));
      }
    }
    out.sort((a, b) => a.time.compareTo(b.time));
    return out;
  }
}
