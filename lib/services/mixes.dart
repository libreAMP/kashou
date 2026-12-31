import 'dart:math';

import 'play_log.dart';

typedef Song = Map<String, dynamic>;

class _Heard {
  _Heard(this.song);

  final Song song;
  int count = 0;
  int lately = 0;
  double weight = 0;
  Duration since = Duration.zero;

  String get artist => song['channel'] as String;
}

const _least = 5;
const _most = 30;

List<Map<String, dynamic>> buildMixes(
  List<Play> plays, {
  required DateTime now,
  bool Function(Song)? skip,
}) {
  final heard = <String, _Heard>{};
  for (final play in plays) {
    final url = '${play['url'] ?? ''}';
    final id = Uri.tryParse(url)?.queryParameters['v'];
    if (id == null || play['title'] == null) continue;
    final entry = heard.putIfAbsent(
        id,
        () => _Heard({
              'id': id,
              'url': url,
              'title': play['title'],
              'channel': play['artist'] ?? '',
              'thumbnail': 'https://i.ytimg.com/vi/$id/mqdefault.jpg',
            }));
    final age = now.difference(
        DateTime.fromMillisecondsSinceEpoch((play['t'] as int) * 1000));
    entry
      ..count += 1
      ..since = age
      ..weight += exp(-age.inDays / 30);
    if (age.inDays < 30) entry.lately++;
  }
  if (skip != null) heard.removeWhere((_, h) => skip(h.song));

  final repeat = heard.values.where((h) => h.lately > 1).toList()
    ..sort((a, b) => b.lately.compareTo(a.lately));
  final forgotten = heard.values
      .where((h) => h.count > 2 && h.since.inDays > 45)
      .toList()
    ..sort((a, b) => b.count.compareTo(a.count));

  final byArtist = <String, List<_Heard>>{};
  for (final h in heard.values) {
    if (h.artist.isNotEmpty) byArtist.putIfAbsent(h.artist, () => []).add(h);
  }
  double weigh(String artist) =>
      byArtist[artist]!.fold(0, (sum, h) => sum + h.weight);
  final artists = byArtist.keys.where((a) => weigh(a) >= 2).toList()
    ..sort((a, b) => weigh(b).compareTo(weigh(a)));
  final today = Random(now.year * 1000 + now.month * 50 + now.day);

  Map<String, dynamic> mix(
          String title, String subtitle, List<Song> songs, String? seed) =>
      {
        'type': 'mix',
        'playlistId': title,
        'title': title,
        'subtitle': subtitle,
        'thumbnail': songs.first['thumbnail'],
        'songs': songs,
        'seed': seed,
      };

  return [
    for (final (i, artist) in artists.take(3).indexed)
      () {
        final songs = [for (final h in byArtist[artist]!) h.song]
          ..shuffle(today);
        return mix('Daily Mix ${i + 1}', '$artist and more',
            songs.take(8).toList(), songs.first['id'] as String);
      }(),
    for (final (title, subtitle, list) in [
      ('On repeat', 'Your last 30 days', repeat),
      ('Forgotten favorites', 'You used to love these', forgotten),
    ])
      if (list.length >= _least)
        mix(title, subtitle, [for (final h in list.take(_most)) h.song], null),
  ];
}

List<Song> blend(List<Song> known, List<Song> fresh) {
  final seen = {for (final s in known) s['id']};
  final rest = fresh.where((s) => seen.add(s['id'])).toList();
  final out = <Song>[];
  for (var i = 0; i < known.length || i * 2 < rest.length; i++) {
    if (i < known.length) out.add(known[i]);
    out.addAll(rest.skip(i * 2).take(2));
  }
  return out;
}
