import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/models/track.dart';
import 'package:kashou/services/audio_output.dart';
import 'package:kashou/services/audio_path.dart';
import 'package:kashou/services/equalizer.dart';

Track _song(String path, {double? loudness, String? codec, int? rate}) => Track(
      id: 'a',
      title: 'a',
      artist: '',
      album: '',
      path: path,
      duration: const Duration(seconds: 100),
      loudnessDb: loudness,
      codec: codec,
      sampleRate: rate,
      bitDepth: rate == null ? null : 24,
    );

void main() {
  test('format comes from what is really playing', () {
    expect(
        formatOf(_song('https://r1.googlevideo.com/videoplayback'
            '?mime=audio/webm&clen=1600000&dur=100')),
        'Opus 128 kbps');
    expect(formatOf(_song('/m/a.flac', codec: 'FLAC', rate: 96000)),
        'FLAC 24-bit 96 kHz');
    expect(formatOf(_song('subsonic:x:1', codec: 'FLAC'), shrunk: true),
        'MP3 up to 192 kbps');
    expect(formatOf(_song('/m/a.mp3')), 'MP3');
    expect(formatOf(_song('subsonic:x:1')), 'Compressed stream');
  });

  test('only steps that touch the sound count', () {
    final eq = Equalizer.instance;
    List<String> changes({bool leveling = true, bool casting = false}) => [
          for (final s in audioPath(_song('/m/a.mp3', loudness: 4),
              eq: eq, leveling: leveling, casting: casting))
            if (s.changes) s.title
        ];
    expect(changes(leveling: false), isEmpty);
    expect(changes(), ['Replay Gain']);
    eq.on = true;
    expect(changes(leveling: false), isEmpty);
    eq.bass = 3;
    expect(changes(), ['Equalizer', 'Replay Gain']);
    expect(changes(casting: true), isEmpty);
  });

  test('bit perfect needs a lossless file and a dac that fits it', () {
    final flac = _song('/m/a.flac', codec: 'FLAC', rate: 96000);
    const dac = (rate: 96000, bits: 24);
    expect(fidelity(flac, usb: dac), Fidelity.bitPerfect);
    expect(fidelity(flac, usb: dac, volume: 0.5), Fidelity.lossless);
    expect(fidelity(flac, usb: (rate: 96000, bits: 16)), Fidelity.lossless);
    expect(fidelity(flac, usb: (rate: 96000, bits: null)), Fidelity.lossless);
    expect(fidelity(flac, outputDetail: overBluetooth), Fidelity.bluetooth);
    expect(fidelity(flac, shrunk: true), Fidelity.compressed);
    expect(fidelity(_song('/m/a.mp3'), usb: dac), Fidelity.compressed);
    expect(fidelity(_song('/m/a.m4a', codec: 'AAC')), isNull);
  });
}
