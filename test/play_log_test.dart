import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kashou/services/play_log.dart';
import 'package:kashou/services/scrobbler.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.dir);

  final String dir;

  @override
  Future<String?> getApplicationSupportPath() async => dir;
}

int _at(int year, int month, int day) =>
    DateTime(year, month, day).millisecondsSinceEpoch ~/ 1000;

void main() {
  test('recap counts one month and skips broken lines', () {
    final log = [
      {'t': _at(2026, 11, 30), 'id': 'a', 'title': 'A', 'artist': 'X'},
      {'t': _at(2026, 12, 1), 'id': 'b', 'title': 'B', 'artist': 'Y'},
      {'t': _at(2026, 12, 2), 'id': 'c', 'title': 'C', 'artist': 'X'},
      {'t': _at(2026, 12, 3), 'id': 'c', 'title': 'C', 'artist': 'X'},
      {'t': _at(2026, 12, 3), 'secs': 90},
    ].map(jsonEncode).join('\n');
    final recap = Recap(PlayLog.parse('$log\n{"t":12'), DateTime(2026, 12));
    expect((recap.count, recap.seconds), (3, 90));
    expect((recap.days.length, recap.days[2], recap.peak), (31, 90, 0));
    expect(recap.songs.first.$1['title'], 'C');
    expect(recap.artists, [('X', 2), ('Y', 1)]);
  });

  test('a scrobble waits for the network and goes out once', () async {
    final dir = await Directory.systemTemp.createTemp('scrobble');
    addTearDown(() => dir.delete(recursive: true));
    PathProviderPlatform.instance = _Paths(dir.path);
    var online = true;
    final sent = <dynamic>[];
    final scrobbler = Scrobbler(client: MockClient((req) async {
      if (!online) throw const SocketException('offline');
      if (req.method == 'POST') sent.addAll(jsonDecode(req.body)['payload']);
      return http.Response('{"valid":true,"user_name":"me"}', 200);
    }));
    await scrobbler.add({'t': 1, 'title': 'before', 'artist': 'X'});
    await scrobbler.connectListenBrainz('token');
    online = false;
    await scrobbler.add({'t': 2, 'title': 'one', 'artist': 'X'});
    expect(sent, isEmpty);
    online = true;
    await scrobbler.add({'t': 3, 'title': 'two', 'artist': 'X'});
    await scrobbler.add({'t': 4, 'title': 'odd', 'artist': 'Unknown Artist'});
    expect([for (final s in sent) s['listened_at']], [2, 3]);
  });

  test('signs last.fm calls with sorted params', () {
    expect(Scrobbler.sign({'b': '2', 'a': '1'}, 's'),
        Scrobbler.sign({'a': '1', 'b': '2'}, 's'));
    expect(Scrobbler.sign({'a': '1'}, ''), '8a8bb7cd343aa2ad99b7d762030857a2');
  });
}
