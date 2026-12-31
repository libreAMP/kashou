import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/services/playlist_import.dart';

void main() {
  test('reads an apple music page', () {
    final list = parseAppleMusic(
        '<meta property="og:image" content="https://a/b.jpg?l=en&amp;x=1">'
        '<script type="application/json" id="serialized-server-data">'
        '{"data":[{"data":{"sections":['
        '{"itemKind":"containerDetailHeaderLockup","items":[{"title":"Hits","trackCount":2}]},'
        '{"itemKind":"trackLockup","items":[{"title":"Song","artistName":"Band","duration":241562}]}'
        ']}}]}</script>');
    expect(list.name, 'Hits');
    expect(list.cover, 'https://a/b.jpg?l=en&x=1');
    expect(list.total, 2);
    expect(list.songs.single, (title: 'Song', artist: 'Band', seconds: 242));
    expect(() => parseAppleMusic('<html>'), throwsFormatException);
  });

  test('reads a spotify csv', () {
    final songs = parseCsv('\uFEFF"Track URI","Track Name","Artist Name(s)",'
        '"Track Duration (ms)"\r\n'
        '"x","Say ""Hi"", Now","A, B","200000"\r\n');
    expect(
        songs.single, (title: 'Say "Hi", Now', artist: 'A, B', seconds: 200));
    expect(() => parseCsv('a,b\n1,2'), throwsFormatException);
  });

  test('takes the right version or none', () {
    Map<String, dynamic> hit(String title, String by, int secs) =>
        {'title': title, 'channel': by, 'duration': secs};
    const want = (title: 'Coffin Nails', artist: 'MF DOOM', seconds: 175);
    final right = hit('Coffin Nails', 'MF DOOM', 176);
    expect(
        bestMatch(want, [
          hit('Coffin Nails (Slowed + Reverb)', 'MF DOOM', 200),
          right,
          hit('Coffin Nails', 'Karaoke Kings', 190),
        ]),
        right);
    expect(bestMatch(want, [hit('Coffin Nails', 'Karaoke Kings', 190)]), null);
    expect(bestMatch(want, [hit('Doomsday', 'MF DOOM', 175)]), null);
  });
}
