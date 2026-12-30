import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/models/track.dart';
import 'package:kashou/providers/library_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a song is liked or disliked but never both and survives a restart',
      () async {
    SharedPreferences.setMockInitialValues({});
    final song = Track(
      id: 'a',
      title: 'a',
      artist: 'A',
      album: '',
      path: 'https://www.youtube.com/watch?v=abcdefghijk',
      duration: Duration.zero,
    );
    final library = LibraryProvider();
    await library.loaded;

    await library.toggleFavorite(song);
    await library.toggleDislike(song);
    expect(library.isTrackFavorite('a'), isFalse);
    expect(library.dislikes, {'abcdefghijk': 'A'});

    final reopened = LibraryProvider();
    await reopened.loaded;
    expect(reopened.isDisliked(song), isTrue);

    await reopened.toggleFavorite(song);
    expect(reopened.isDisliked(song), isFalse);
  });
}
