import 'dart:io';

import 'package:http/http.dart' as http;

const _chunk = 4 << 20;

Future<void> downloadRanges(
  String url,
  File file, {
  required bool Function() wanted,
  void Function(double)? onProgress,
}) async {
  final out = await file.open(mode: FileMode.write);
  final client = http.Client();
  var at = 0;
  int? total;
  var fails = 0;
  try {
    while (total == null || at < total) {
      final from = at;
      try {
        final request = http.Request('GET', Uri.parse(url));
        request.headers['User-Agent'] = 'Mozilla/5.0';
        request.headers['Range'] = 'bytes=$at-${at + _chunk - 1}';
        final response =
            await client.send(request).timeout(const Duration(seconds: 20));
        if (response.statusCode != 206) {
          throw HttpException('HTTP ${response.statusCode}');
        }
        total = int.parse(response.headers['content-range']!.split('/').last);
        await for (final bytes
            in response.stream.timeout(const Duration(seconds: 20))) {
          if (!wanted()) throw Exception('canceled');
          await out.writeFrom(bytes);
          at += bytes.length;
          onProgress?.call((at / total).clamp(0.0, 1.0));
        }
        if (at == from) throw const HttpException('empty response');
        fails = 0;
      } on Exception catch (e) {
        if (!wanted() ||
            e is FileSystemException ||
            e is HttpException && at == 0 ||
            ++fails > 3) {
          rethrow;
        }
        await Future.delayed(Duration(seconds: fails));
      }
    }
  } finally {
    client.close();
    await out.close();
  }
}
