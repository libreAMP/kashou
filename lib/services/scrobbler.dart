import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class ScrobbleError implements Exception {
  const ScrobbleError(this.message);

  final String message;

  @override
  String toString() => message;
}

class Scrobbler extends ChangeNotifier {
  Scrobbler({http.Client? client}) : _client = client ?? http.Client();

  static final instance = Scrobbler();

  final http.Client _client;
  Map<String, dynamic> _data = {};
  Future<void> _writes = Future.value();
  bool _sending = false;

  String? get listenBrainz => _data['lb']?['name'] as String?;
  String? get lastFm => _data['fm']?['name'] as String?;

  Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/scrobble.json');

  Future<void> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return;
      _data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      notifyListeners();
      await _send();
    } catch (_) {
      debugPrint('[Scrobble] saved login unreadable');
    }
  }

  Future<void> _save() {
    final text = jsonEncode(_data);
    return _writes = _writes.then((_) async {
      final file = await _file();
      if (!await file.exists()) {
        await file.writeAsString('');
        if (Platform.isLinux) await Process.run('chmod', ['600', file.path]);
      }
      await file.writeAsString(text, flush: true);
    }).catchError((Object _) => debugPrint('[Scrobble] not saved'));
  }

  Future<void> disconnect(String service) async {
    _data.remove(service);
    notifyListeners();
    await _save();
  }

  Future<void> connectListenBrainz(String token) async {
    final http.Response res;
    try {
      res = await _client.get(
        Uri.https('api.listenbrainz.org', '/1/validate-token'),
        headers: {'Authorization': 'Token $token'},
      ).timeout(const Duration(seconds: 15));
    } catch (_) {
      throw const ScrobbleError('Couldnt reach ListenBrainz');
    }
    final body = _json(res);
    if (body['valid'] != true) {
      throw const ScrobbleError('That token didnt work');
    }
    _data['lb'] = {'token': token, 'name': body['user_name'], 'queue': []};
    notifyListeners();
    await _save();
  }

  static String sign(Map<String, String> params, String secret) {
    final keys = params.keys.toList()..sort();
    final text = [for (final k in keys) '$k${params[k]}'].join();
    return md5.convert(utf8.encode('$text$secret')).toString();
  }

  Future<Map<String, dynamic>> _lastFm(
      Map<String, String> params, String key, String secret) async {
    params = {...params, 'api_key': key};
    final http.Response res;
    try {
      res = await _client
          .post(Uri.https('ws.audioscrobbler.com', '/2.0/'), body: {
        ...params,
        'api_sig': sign(params, secret),
        'format': 'json',
      }).timeout(const Duration(seconds: 15));
    } catch (_) {
      throw const ScrobbleError('Couldnt reach Last.fm');
    }
    return _json(res);
  }

  Future<String> lastFmToken(String key, String secret) async {
    final res = await _lastFm({'method': 'auth.getToken'}, key, secret);
    if (res['token'] case final String token) return token;
    throw const ScrobbleError('That key and secret didnt work');
  }

  Future<void> connectLastFm(String key, String secret, String token) async {
    final res = await _lastFm(
        {'method': 'auth.getSession', 'token': token}, key, secret);
    final session = res['session'];
    if (session is! Map) {
      throw const ScrobbleError('Allow Kashou on the Last.fm page first');
    }
    _data['fm'] = {
      'key': key,
      'secret': secret,
      'session': session['key'],
      'name': session['name'],
      'queue': [],
    };
    notifyListeners();
    await _save();
  }

  static Map<String, dynamic> _json(http.Response res) {
    try {
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      return const {};
    }
  }

  Future<void> add(Map<String, dynamic> play) async {
    if (_data.isEmpty || '${play['artist']}'.startsWith('Unknown')) return;
    for (final service in _data.values) {
      final queue = service['queue'] as List..add(play);
      if (queue.length > 1000) queue.removeRange(0, queue.length - 1000);
    }
    await _save();
    await _send();
  }

  Future<void> _send() async {
    if (_sending) return;
    _sending = true;
    try {
      for (final name in _data.keys.toList()) {
        final service = _data[name] as Map;
        final queue = service['queue'] as List;
        while (queue.isNotEmpty && identical(_data[name], service)) {
          final batch = queue.sublist(0, min(50, queue.length));
          final done = name == 'lb'
              ? await _toListenBrainz(service, batch)
              : await _toLastFm(service, batch);
          if (!done) break;
          queue.removeRange(0, batch.length);
          await _save();
        }
      }
    } catch (_) {
      debugPrint('[Scrobble] kept for later');
    } finally {
      _sending = false;
    }
  }

  Future<bool> _toListenBrainz(Map service, List batch) async {
    final res = await _client
        .post(
          Uri.https('api.listenbrainz.org', '/1/submit-listens'),
          headers: {
            'Authorization': 'Token ${service['token']}',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'listen_type': 'import',
            'payload': [
              for (final play in batch)
                {
                  'listened_at': play['t'],
                  'track_metadata': {
                    'artist_name': play['artist'],
                    'track_name': play['title'],
                    if ('${play['album'] ?? ''}'.isNotEmpty)
                      'release_name': play['album'],
                    'additional_info': {'media_player': 'Kashou'},
                  },
                },
            ],
          }),
        )
        .timeout(const Duration(seconds: 15));
    return res.statusCode == 200 || res.statusCode == 400;
  }

  Future<bool> _toLastFm(Map service, List batch) async {
    final res = await _lastFm({
      'method': 'track.scrobble',
      'sk': '${service['session']}',
      for (final (i, play) in batch.indexed) ...{
        'artist[$i]': '${play['artist']}',
        'track[$i]': '${play['title']}',
        'timestamp[$i]': '${play['t']}',
        if ('${play['album'] ?? ''}'.isNotEmpty)
          'album[$i]': '${play['album']}',
      },
    }, '${service['key']}', '${service['secret']}');
    return res.containsKey('scrobbles') || res['error'] == 6;
  }
}
