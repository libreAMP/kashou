import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import 'romanize.dart';

class LyricWord {
  const LyricWord(this.start, this.end, this.from, this.to);

  final Duration start;
  final Duration end;
  final int from;
  final int to;

  double progress(Duration now) {
    if (now <= start) return 0;
    if (now >= end) return 1;
    return (now - start).inMicroseconds / (end - start).inMicroseconds;
  }
}

class LyricLine {
  LyricLine(this.time, this.text, [this.words = const [], String? latin])
      : latin = romanize(text, latin);

  final Duration time;
  final String text;
  final List<LyricWord> words;
  final String? latin;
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

    final timed = await _wordTimed(t, a, secs);
    final retry = timed?.failed ?? false;
    if (timed != null && !retry) return _cache[key] = timed;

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
    if (json == null) {
      return retry ? LyricsResult(failed: true) : _cache[key] = LyricsResult();
    }
    final synced = json['syncedLyrics'] as String?;
    final plain = json['plainLyrics'] as String? ?? '';
    final res = LyricsResult(
      lines: synced != null ? _parseLrc(synced) : const [],
      plain: plain,
    );
    return retry ? res : _cache[key] = res;
  }

  static Future<LyricsResult?> _wordTimed(
      String title, String artist, int secs) async {
    try {
      final resp = await http
          .get(
            Uri.https('lyrics-api.boidu.dev', '/getLyrics', {
              's': title,
              'a': artist,
              if (secs > 0) 'd': '$secs',
            }),
            headers: _ua,
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 429 || resp.statusCode >= 500) {
        return LyricsResult(failed: true);
      }
      if (resp.statusCode != 200) return null;
      final json = jsonDecode(utf8.decode(resp.bodyBytes)) as Map;
      final lines = parseTtml(json['ttml'] as String, secs: secs);
      return lines.isEmpty ? null : LyricsResult(lines: lines);
    } catch (_) {
      return LyricsResult(failed: true);
    }
  }

  static Duration _clock(String? stamp) {
    final secs = stamp!
        .split(':')
        .fold<double>(0, (sum, part) => sum * 60 + double.parse(part));
    return Duration(microseconds: (secs * 1e6).round());
  }

  static List<LyricLine> parseTtml(String ttml, {int secs = 0}) {
    final doc = XmlDocument.parse(ttml);
    final body = doc.findAllElements('body').first;
    final length = body.getAttribute('dur');
    if (secs > 0 &&
        length != null &&
        (_clock(length).inSeconds - secs).abs() > 2) {
      return const [];
    }

    final latin = {
      for (final t in doc.findAllElements('transliteration'))
        if (t.getAttribute('xml:lang')?.endsWith('-Latn') ?? false)
          for (final line in t.findElements('text'))
            line.getAttribute('for'): line.innerText,
    };
    final out = <LyricLine>[];
    for (final p in body.findAllElements('p')) {
      final text = StringBuffer();
      final words = <LyricWord>[];
      void walk(XmlNode node) {
        for (final child in node.children) {
          if (child is XmlText) {
            if (child.value.trim().isEmpty && text.isNotEmpty) text.write(' ');
          } else if (child is XmlElement) {
            if (child.getAttribute('begin') == null) {
              if (text.isNotEmpty) text.write(' ');
              walk(child);
              continue;
            }
            final start = _clock(child.getAttribute('begin'));
            if (words.isNotEmpty && start < words.last.start) continue;
            final from = text.length;
            text.write(child.innerText);
            words.add(LyricWord(
                start, _clock(child.getAttribute('end')), from, text.length));
          }
        }
      }

      walk(p);
      if (words.isEmpty) continue;
      out.add(LyricLine(words.first.start, text.toString().trimRight(), words,
          latin[p.getAttribute('itunes:key')]));
    }
    return out..sort((a, b) => a.time.compareTo(b.time));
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
