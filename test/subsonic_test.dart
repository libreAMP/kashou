import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kashou/services/subsonic.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.dir);

  final String dir;

  @override
  Future<String?> getApplicationSupportPath() async => dir;

  @override
  Future<String?> getTemporaryPath() async => dir;
}

http.Response _reply(Map<String, dynamic> body, [String status = 'ok']) =>
    http.Response(
        jsonEncode({
          'subsonic-response': {'status': status, ...body}
        }),
        200);

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync();
    PathProviderPlatform.instance = _Paths(dir.path);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('plain http only at home', () {
    String parse(String s) => Subsonic.parseAddress(s).toString();
    expect(
        parse(' music.example.com/nd/rest/ '), 'https://music.example.com/nd');
    expect(parse('http://192.168.1.5:4533/'), 'http://192.168.1.5:4533');
    expect(parse('http://nas.local'), 'http://nas.local');
    for (final bad in [
      'http://music.example.com',
      'http://8.8.8.8',
      'http://172.32.0.1',
      'ftp://nas',
      'https://me:pw@nas',
      '',
    ]) {
      expect(() => parse(bad), throwsA(isA<ServerError>()), reason: bad);
    }
  });

  test('login stays out of tracks and the password out of the file', () async {
    final sent = <http.Request>[];
    final server = Subsonic(client: MockClient((req) async {
      sent.add(req);
      return req.url.path.contains('Extensions')
          ? _reply({
              'openSubsonicExtensions': [
                {'name': 'formPost'}
              ]
            })
          : _reply({});
    }));
    final auth = Subsonic.passwordAuth('me', 'sesame', 'c19b2d');
    expect(auth['t'], '26719a1196d2a940705a59634eb18eab');
    await server.connect('nas.example.com', auth);

    expect(sent.first.url.queryParameters.containsKey('u'), false);
    expect(sent.last.method, 'POST');
    expect(sent.last.url.query, isEmpty);
    expect(File('${dir.path}/server.json').readAsStringSync(),
        isNot(contains('sesame')));

    final track = server.toTrack({
      'id': 'a:b',
      'coverArt': 'c',
      'suffix': 'flac',
      'bitDepth': 24,
      'samplingRate': 96000,
    });
    expect(track.quality, 'FLAC 24-bit 96 kHz');
    expect(jsonEncode(track.toMap()), isNot(contains(auth['t'])));
    final url = server.streamUri(track.path);
    expect(url.queryParameters, containsPair('id', 'a:b'));
    expect(url.queryParameters, containsPair('format', 'raw'));

    await server.disconnect();
    expect(File('${dir.path}/server.json').existsSync(), false);
    expect(() => server.streamUri(track.path), throwsA(isA<ServerError>()));
  });

  test('a refused login is not kept', () async {
    final server = Subsonic(
        client: MockClient((_) async => _reply({
              'error': {'code': 40}
            }, 'failed')));
    await expectLater(server.connect('nas.example.com', {'apiKey': 'x'}),
        throwsA(isA<ServerError>()));
    expect(server.connected, false);
    expect(File('${dir.path}/server.json').existsSync(), false);
  });
}
