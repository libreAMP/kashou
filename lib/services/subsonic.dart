import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:path_provider/path_provider.dart';

import '../models/album.dart';
import '../models/track.dart';

class ServerError implements Exception {
  const ServerError(this.message);

  final String message;

  @override
  String toString() => message;
}

class Subsonic extends ChangeNotifier {
  Subsonic({http.Client? client})
      : _client = client ?? http.Client(),
        _art = client ?? IOClient(HttpClient()..maxConnectionsPerHost = 3);

  static final instance = Subsonic();

  final http.Client _client;
  final http.Client _art;
  final _covers = <String, Future<File?>>{};
  Map<String, dynamic>? _login;

  bool get connected => _login != null;
  String get host => Uri.parse(_login?['url'] as String? ?? '').host;
  String get _key =>
      md5.convert(utf8.encode('${_login?['url']}')).toString().substring(0, 8);

  static bool isPrivate(String host) {
    final ip = InternetAddress.tryParse(host);
    if (ip == null) return !host.contains('.') || host.endsWith('.local');
    final b = ip.rawAddress;
    if (ip.isLoopback || ip.isLinkLocal) return true;
    if (b.length == 16) return b[0] & 0xfe == 0xfc;
    return b[0] == 10 ||
        b[0] == 192 && b[1] == 168 ||
        b[0] == 172 && b[1] >> 4 == 1 ||
        b[0] == 100 && b[1] >> 6 == 1;
  }

  static Uri parseAddress(String text) {
    text = text.trim();
    final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        !const ['http', 'https'].contains(uri.scheme)) {
      throw const ServerError('That address doesnt look right');
    }
    if (uri.scheme == 'http' && !isPrivate(uri.host)) {
      throw const ServerError(
          'Use https for servers outside your home network');
    }
    return Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: uri.path.replaceFirst(RegExp(r'(/rest)?/*$'), ''),
    );
  }

  static Map<String, String> passwordAuth(String user, String password,
      [String? salt]) {
    final random = Random.secure();
    salt ??= [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0')
    ].join();
    return {
      'u': user,
      's': salt,
      't': md5.convert(utf8.encode('$password$salt')).toString(),
    };
  }

  Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/server.json');

  Future<void> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return;
      _login = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      notifyListeners();
    } catch (_) {
      debugPrint('[Server] saved login unreadable');
    }
  }

  Future<void> connect(String address, Map<String, String> auth) async {
    final url = parseAddress(address).toString();
    var post = false;
    try {
      final res = await _call('getOpenSubsonicExtensions', const {},
          {'url': url, 'auth': const <String, String>{}, 'post': false});
      post = [
        for (final e in res['openSubsonicExtensions'] as List? ?? const [])
          (e as Map)['name']
      ].contains('formPost');
    } on ServerError catch (_) {}
    final login = {'url': url, 'auth': auth, 'post': post};
    await _call('ping', const {}, login);
    final file = await _file();
    await file.writeAsString('');
    if (Platform.isLinux) await Process.run('chmod', ['600', file.path]);
    await file.writeAsString(jsonEncode(login), flush: true);
    _login = login;
    _covers.clear();
    notifyListeners();
  }

  Future<void> disconnect() async {
    _login = null;
    _covers.clear();
    notifyListeners();
    final file = await _file();
    if (await file.exists()) await file.delete();
    final covers = await _coverDir();
    if (await covers.exists()) await covers.delete(recursive: true);
  }

  static Uri _uri(Map<String, dynamic> login, String method,
      [Map<String, String>? query]) {
    final base = Uri.parse(login['url'] as String);
    return base.replace(
        path: '${base.path}/rest/$method.view', queryParameters: query);
  }

  static Map<String, String> _params(
          Map<String, dynamic> login, Map<String, String> params) =>
      {
        ...Map<String, String>.from(login['auth'] as Map),
        'v': '1.16.1',
        'c': 'Kashou',
        'f': 'json',
        ...params,
      };

  Future<http.Response> _send(http.Client client, String method,
      Map<String, String> params, Map<String, dynamic> login) async {
    final all = _params(login, params);
    final post = login['post'] == true;
    final req = http.Request(
        post ? 'POST' : 'GET', _uri(login, method, post ? null : all))
      ..followRedirects = false;
    if (post) req.bodyFields = all;
    try {
      final res = await http.Response.fromStream(await client.send(req))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode == 200) return res;
      throw ServerError(switch (res.statusCode) {
        >= 300 && < 400 => 'That address redirects, use the final one',
        429 => 'The server is busy, try again soon',
        _ => 'No music server at that address',
      });
    } on ServerError {
      rethrow;
    } on TlsException {
      throw const ServerError('The server certificate isnt trusted');
    } catch (_) {
      throw const ServerError('Couldnt reach the server');
    }
  }

  Future<Map<String, dynamic>> _call(String method,
      [Map<String, String> params = const {},
      Map<String, dynamic>? login]) async {
    login ??= _login;
    if (login == null) throw const ServerError('No server connected');
    final res = await _send(_client, method, params, login);
    final Map<String, dynamic> body;
    try {
      body = (jsonDecode(utf8.decode(res.bodyBytes))
          as Map)['subsonic-response'] as Map<String, dynamic>;
    } catch (_) {
      throw const ServerError('No music server at that address');
    }
    if (body['status'] == 'ok') return body;
    throw ServerError(switch ((body['error'] as Map?)?['code']) {
      40 => 'Wrong name or password. If they are right wait 20 seconds',
      41 || 42 => 'This server needs an API key',
      44 => 'That API key doesnt work',
      50 => 'Your account isnt allowed to do that',
      70 => 'Not on the server anymore',
      _ => 'The server said no',
    });
  }

  static List<Map<String, dynamic>> _list(Object? from, String key) =>
      ((from as Map?)?[key] as List? ?? const []).cast<Map<String, dynamic>>();

  Future<List<Map<String, dynamic>>> albums(String type) async => _list(
      (await _call(
          'getAlbumList2', {'type': type, 'size': '30'}))['albumList2'],
      'album');

  Future<List<Map<String, dynamic>>> playlists() async =>
      _list((await _call('getPlaylists'))['playlists'], 'playlist');

  Future<({List<Map<String, dynamic>> albums, List<Track> songs})> search(
      String query) async {
    final found = (await _call('search3', {
      'query': query,
      'artistCount': '0',
      'songCount': '50',
    }))['searchResult3'];
    return (
      albums: _list(found, 'album'),
      songs: _list(found, 'song').map(toTrack).toList(),
    );
  }

  Future<Album> open(Map<String, dynamic> item, {bool playlist = false}) async {
    final id = '${item['id']}';
    final full = (await _call(playlist ? 'getPlaylist' : 'getAlbum',
        {'id': id}))[playlist ? 'playlist' : 'album'];
    final art = await cover(coverUrl(item));
    return Album(
      id: id,
      name: '${item['name'] ?? ''}',
      artist: '${item['artist'] ?? item['owner'] ?? ''}',
      year: item['year'] as int?,
      albumArt: await art?.readAsBytes(),
      tracks: _list(full, playlist ? 'entry' : 'song').map(toTrack).toList(),
    );
  }

  String? coverUrl(Map<String, dynamic> item) =>
      item['coverArt'] == null ? null : 'subsonic:$_key:${item['coverArt']}';

  Track toTrack(Map<String, dynamic> s) {
    final gain = (s['replayGain'] as Map?)?['trackGain'] as num? ?? 0;
    final depth = s['bitDepth'] as int? ?? 0;
    return Track(
      id: 'subsonic:$_key:${s['id']}',
      path: 'subsonic:$_key:${s['id']}',
      title: s['title'] as String? ?? 'Unknown',
      artist: s['artist'] as String? ?? '',
      album: s['album'] as String? ?? '',
      duration: Duration(seconds: s['duration'] as int? ?? 0),
      thumbnailUrl: coverUrl(s),
      trackNumber: s['track'] as int?,
      year: s['year'] as int?,
      genre: s['genre'] as String?,
      bitrate: s['bitRate'] as int?,
      sampleRate: s['samplingRate'] as int?,
      bitDepth: depth == 0 ? null : depth,
      codec: (s['suffix'] as String?)?.toUpperCase(),
      loudnessDb: gain == 0 ? null : -gain.toDouble() - 4,
    );
  }

  String? _idOf(String path) {
    final prefix = 'subsonic:$_key:';
    return connected && path.startsWith(prefix)
        ? path.substring(prefix.length)
        : null;
  }

  Uri streamUri(String path, {bool lowData = false}) {
    final id = _idOf(path);
    if (id == null) throw const ServerError('That server isnt connected');
    return _uri(
        _login!,
        'stream',
        _params(_login!, {
          'id': id,
          ...lowData
              ? {'format': 'mp3', 'maxBitRate': '192'}
              : {'format': 'raw'},
        }));
  }

  Future<Directory> _coverDir() async =>
      Directory('${(await getTemporaryDirectory()).path}/covers');

  Future<File?>? cover(String? url) =>
      url == null ? null : _covers[url] ??= _fetchCover(url);

  Future<File?> _fetchCover(String url) async {
    final id = _idOf(url);
    if (id == null) return null;
    try {
      final dir = await _coverDir();
      final file = File('${dir.path}/${md5.convert(utf8.encode(url))}');
      if (await file.exists()) return file;
      final res =
          await _send(_art, 'getCoverArt', {'id': id, 'size': '600'}, _login!);
      if (!'${res.headers['content-type']}'.startsWith('image/')) return null;
      await dir.create(recursive: true);
      final part = File('${file.path}.part');
      await part.writeAsBytes(res.bodyBytes);
      return await part.rename(file.path);
    } catch (_) {
      _covers.remove(url);
      return null;
    }
  }
}
