import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

typedef SkipSegment = ({Duration from, Duration to});

Future<List<SkipSegment>> fetchSkipSegments(String videoId,
    {http.Client? client}) async {
  final prefix =
      sha256.convert(utf8.encode(videoId)).toString().substring(0, 4);
  final uri = Uri.https('sponsor.ajay.app', '/api/skipSegments/$prefix',
      {'categories': '["music_offtopic"]'});
  final c = client ?? http.Client();
  try {
    final res = await c.get(uri).timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) return const [];
    final video = (jsonDecode(res.body) as List)
        .where((v) => v['videoID'] == videoId)
        .firstOrNull;
    return [
      for (final s in video?['segments'] as List? ?? const [])
        if (s['actionType'] == 'skip')
          (from: _seconds(s['segment'][0]), to: _seconds(s['segment'][1])),
    ];
  } finally {
    if (client == null) c.close();
  }
}

Duration _seconds(num s) => Duration(milliseconds: (s * 1000).round());
