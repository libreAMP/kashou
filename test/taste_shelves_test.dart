import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/providers/recommendation_provider.dart';

Map<String, dynamic> item(String id, String type, [String subtitle = '']) =>
    {'playlistId': id, 'type': type, 'title': id, 'subtitle': subtitle};

void main() {
  test('top artists are ranked by plays and ignore topic and unknown', () {
    final history = [
      for (final a in ['B', 'A - Topic', 'A', 'Unknown', '', 'C', 'A', 'B'])
        {'artist': a},
    ];
    expect(RecommendationProvider.pickTopArtists(history), ['A', 'B', 'C']);
  });

  test('disliked songs go and an artist sinks after three', () {
    final songs = [
      for (final (id, by) in [('1', 'A'), ('2', 'A'), ('3', 'B')])
        {'id': id, 'channel': by},
    ];
    List<Object?> left(Map<String, String> dislikes) => [
          for (final s in RecommendationProvider.dropDisliked(songs, dislikes))
            s['id']
        ];
    expect(left({'1': 'A'}), ['2', '3']);
    expect(left({'1': 'A', 'x': 'a', 'y': 'A'}), ['3', '2']);
  });

  test('taste shelves interleave artists, dedupe and drop your own artists',
      () {
    final pages = [
      {
        'name': 'A',
        'shelves': [
          {
            'items': [
              item('a1', 'album'),
              item('a2', 'album'),
              item('B', 'artist')
            ]
          },
        ],
      },
      {
        'name': 'B',
        'shelves': [
          {
            'items': [
              item('b1', 'album'),
              item('a1', 'album'),
              item('X', 'artist')
            ]
          },
        ],
      },
    ];
    final shelves = RecommendationProvider.buildTasteShelves(pages);
    final albums = (shelves[0]['items'] as List).map((e) => e['playlistId']);
    expect(albums, ['a1', 'b1', 'a2']);
    expect(shelves[0]['items'][0]['subtitle'], 'A • ',
        reason: 'albums say whose they are');
    expect((shelves[1]['items'] as List).map((e) => e['title']), ['X']);
    expect(shelves.length, 2, reason: 'empty playlist shelf is dropped');
  });

  test('shelves with your artists move up and the rest keep their order', () {
    final shelves = [
      {
        'title': 'trending',
        'items': [item('t', 'album', 'Someone')]
      },
      {
        'title': 'new',
        'items': [item('n', 'album', 'Album • Arijit Singh')]
      },
      {
        'title': 'charts',
        'items': [item('c', 'playlist', 'Various')]
      },
    ];
    final ranked =
        RecommendationProvider.rankShelves(shelves, ['Arijit Singh']);
    expect(ranked.map((s) => s['title']), ['new', 'trending', 'charts']);
    expect(RecommendationProvider.rankShelves(shelves, const []), shelves);
  });
}
