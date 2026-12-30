import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/services/flac_info.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync());
  tearDown(() => dir.deleteSync(recursive: true));

  test('reads rate depth and gain', () async {
    final tag = latin1.encode('REPLAYGAIN_TRACK_GAIN=-7.50 dB');
    final file = File('${dir.path}/a.flac')
      ..writeAsBytesSync([
        ...latin1.encode('fLaC'),
        ...[0, 0, 0, 34],
        ...List.filled(10, 0),
        ...[0x17, 0x70, 0x03, 0x70],
        ...List.filled(20, 0),
        ...[1, 0, 0, 5, 0, 0, 0, 0, 0],
        ...[0x84, 0, 0, tag.length],
        ...tag,
      ]);
    expect(await readFlacInfo(file.path),
        (sampleRate: 96000, bitDepth: 24, loudnessDb: 3.5));
  });

  test('ignores other files', () async {
    final file = File('${dir.path}/a.flac')..writeAsStringSync('nope');
    expect(await readFlacInfo(file.path), null);
  });
}
