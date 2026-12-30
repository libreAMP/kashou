import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

typedef FlacInfo = ({int sampleRate, int bitDepth, double? loudnessDb});

Future<FlacInfo?> readFlacInfo(String path) async {
  final file = await File(path).open();
  try {
    if (latin1.decode(await file.read(4)) != 'fLaC') return null;
    var rate = 0, depth = 0;
    double? gain;
    while (true) {
      final head = await file.read(4);
      if (head.length < 4) break;
      final size = head[1] << 16 | head[2] << 8 | head[3];
      final type = head[0] & 0x7f;
      if (type == 0) {
        final b = await file.read(size);
        if (b.length < 14) return null;
        rate = b[10] << 12 | b[11] << 4 | b[12] >> 4;
        depth = ((b[12] & 1) << 4 | b[13] >> 4) + 1;
      } else if (type == 4) {
        gain = _trackGain(await file.read(size));
      } else {
        await file.setPosition(await file.position() + size);
      }
      if (head[0] & 0x80 != 0) break;
    }
    if (rate == 0) return null;
    return (
      sampleRate: rate,
      bitDepth: depth,
      loudnessDb: gain == null ? null : -gain - 4,
    );
  } finally {
    await file.close();
  }
}

double? _trackGain(Uint8List bytes) {
  final m =
      RegExp(r'replaygain_track_gain=\s*([+-]?[\d.]+)', caseSensitive: false)
          .firstMatch(latin1.decode(bytes));
  return m == null ? null : double.tryParse(m[1]!);
}
