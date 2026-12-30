import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'equalizer.dart';

typedef Headphone = ({String name, String path, String source});

class Headphones {
  static const _base =
      'https://raw.githubusercontent.com/jaakkopasanen/AutoEq/master/results';
  static List<Headphone>? _all;

  static Future<String> _get(String path) async {
    final res = await http
        .get(Uri.parse('$_base/$path'))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw HttpException('${res.statusCode}');
    return res.body;
  }

  static List<Headphone> parseIndex(String text) => [
        for (final m
            in RegExp(r'^- \[(.+?)\]\(\./(.+)\) by (.+)$', multiLine: true)
                .allMatches(text))
          (name: m[1]!, path: m[2]!, source: m[3]!)
      ];

  static Future<List<Headphone>> all() async {
    if (_all case final all?) return all;
    final file =
        File('${(await getApplicationSupportDirectory()).path}/autoeq.md');
    final fresh = await file.exists() &&
        DateTime.now().difference(await file.lastModified()).inDays < 30;
    if (!fresh) {
      try {
        await file.writeAsString(await _get('INDEX.md'));
      } catch (_) {
        if (!await file.exists()) rethrow;
      }
    }
    return _all = parseIndex(await file.readAsString());
  }

  static List<Headphone> search(List<Headphone> all, String query) {
    final words = query.toLowerCase().split(RegExp(r'\s+'));
    return all
        .where((h) => words.every(h.name.toLowerCase().contains))
        .take(60)
        .toList();
  }

  static Future<List<EqFilter>> load(Headphone h) async {
    final name = h.path.split('/').last;
    final found =
        parseFilters(await _get('${h.path}/$name%20ParametricEQ.txt'));
    if (found.isEmpty) throw const FormatException('no filters');
    return found;
  }
}
