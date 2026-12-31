import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/models/track.dart';
import 'package:kashou/services/audio_path.dart';
import 'package:kashou/services/equalizer.dart';
import 'package:kashou/services/usb_audio.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('status follows the dac and nothing touches the sound', () async {
    Map<String, Object> info = {'supported': true};
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('com.ryanheise.just_audio.methods'),
        (call) async => call.method == 'usbInfo' ? info : null);
    final usb = UsbAudio.instance;
    await usb.refresh();
    expect(usb.status, 'Plug in a USB DAC to use it');
    info = {'supported': true, 'device': 'Dongle', 'rates': <int>[]};
    await usb.refresh();
    expect(usb.status, 'Android has no bit-perfect mode for Dongle');

    info['rates'] = [44100, 192000];
    await usb
        .handle(const MethodCall('usbChanged', {'rate': 96000, 'bits': 24}));
    expect(usb.live, isNull);
    expect(usb.status, 'Dongle takes up to 192 kHz');
    usb.use(true);
    expect(usb.status, 'Playing at 24-bit 96 kHz');

    final eq = Equalizer.instance
      ..on = true
      ..bass = 3;
    final steps = audioPath(
      Track(
        id: 'a',
        title: 'a',
        artist: '',
        album: '',
        path: '/m/a.flac',
        duration: Duration.zero,
        loudnessDb: 4,
      ),
      eq: eq,
      leveling: true,
      casting: false,
      usb: usb.live,
    );
    expect(steps.where((s) => s.changes), isEmpty);
    expect(steps.last.detail, 'Bit-perfect at 24-bit 96 kHz');
    expect(usbRate((rate: 44100, bits: null)), '44.1 kHz');
    usb.use(false);
    expect(usb.live, isNull);
  });
}
