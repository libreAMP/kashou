import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kashou/models/track.dart';
import 'package:kashou/providers/library_provider.dart';
import 'package:kashou/services/backup.dart';
import 'package:kashou/services/play_log.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.dir);

  final String dir;

  @override
  Future<String?> getApplicationSupportPath() async => dir;

  @override
  Future<String?> getApplicationDocumentsPath() async => dir;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a backup brings everything back without private data', () async {
    final old = await Directory.systemTemp.createTemp('old');
    PathProviderPlatform.instance = _Paths(old.path);
    SharedPreferences.setMockInitialValues({
      'crossfade_duration': 4.5,
      'pure_black': true,
      'accent_color': 7,
      'last_session': 'secret',
    });
    await File('${old.path}/server.json').writeAsString('hunter2');
    final library = LibraryProvider();
    await library.loaded;
    const watch = 'https://www.youtube.com/watch?v=x';
    final song = Track(
      id: 'x',
      title: 'Song',
      artist: 'Band',
      album: '',
      path: 'https://r1.googlevideo.com/videoplayback?ip=1.2.3.4',
      sourceUrl: watch,
      duration: const Duration(minutes: 3),
    );
    await library.toggleFavorite(song);
    await library.importPlaylist('Mix', [song]);
    final id = library.playlists.single.id;
    await File('${old.path}/playlist_$id.jpg').writeAsBytes([1, 2]);
    await PlayLog.instance.replace([
      {'t': 1, 'title': 'Song'}
    ]);

    final bytes = await createBackup();
    final text = utf8.decode(gzip.decode(bytes));
    for (final leak in ['1.2.3.4', 'hunter2', 'secret']) {
      expect(text, isNot(contains(leak)));
    }

    final fresh = await Directory.systemTemp.createTemp('new');
    PathProviderPlatform.instance = _Paths(fresh.path);
    SharedPreferences.setMockInitialValues({'font_family': 'Lato'});
    final backup = await readBackup(bytes);
    expect(describeBackup(backup).liked, 1);
    await restoreBackup(backup);
    await library.reload();

    expect(library.favoriteTracks.single.path, watch);
    final list = library.playlists.single;
    expect(list.tracks.single.path, watch);
    expect(File(list.coverImage!).readAsBytesSync(), [1, 2]);
    expect(list.coverImage, startsWith(fresh.path));
    expect(await PlayLog.instance.read(), hasLength(1));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('crossfade_duration'), 4.5);
    expect(prefs.getBool('pure_black'), isTrue);
    expect(prefs.getInt('accent_color'), 7);
    expect(prefs.getString('font_family'), isNull);
  });

  test('other files are turned away', () {
    expect(readBackup(Uint8List.fromList([1, 2, 3])), throwsA(anything));
    expect(readBackup(Uint8List.fromList(gzip.encode(utf8.encode('{}')))),
        throwsA(anything));
  });
}
