import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class Waveform {
  static const bars = 80;
  static const _channel = MethodChannel('com.libreamp.kashou/waveform');

  static bool get supported =>
      Platform.isAndroid || Platform.isIOS || Platform.isMacOS;

  static Future<Uint8List?> read(String path) async {
    try {
      final song = File(path);
      final dir = Directory('${(await getTemporaryDirectory()).path}/waves');
      final saved =
          File('${dir.path}/${path.hashCode}_${await song.length()}_$bars');
      if (await saved.exists()) return await saved.readAsBytes();
      final levels = await _channel
          .invokeListMethod<double>('read', {'path': path, 'bars': bars});
      if (levels == null) return null;
      final out = scale(levels);
      if (out == null) return null;
      await dir.create(recursive: true);
      await saved.writeAsBytes(out);
      return out;
    } catch (e) {
      debugPrint('[Waveform] unavailable: $e');
      return null;
    }
  }

  @visibleForTesting
  static Uint8List? scale(List<double> levels) {
    final top = levels.fold(0.0, max);
    if (top <= 0) return null;
    return Uint8List.fromList(
        [for (final l in levels) (pow(l / top, 1.4) * 255).round()]);
  }
}
