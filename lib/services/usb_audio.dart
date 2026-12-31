import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/track.dart';

typedef UsbLive = ({int rate, int? bits});

String usbRate(UsbLive live) =>
    '${live.bits == null ? '' : '${live.bits}-bit '}${khz(live.rate)}';

class UsbAudio extends ChangeNotifier {
  UsbAudio._();

  static final instance = UsbAudio._();
  static final _channel = MethodChannel(Platform.isIOS
      ? 'com.libreamp.kashou/usb'
      : 'com.ryanheise.just_audio.methods');

  bool supported = false;
  String? device;
  List<int> rates = const [];
  UsbLive? _live;
  bool _on = false;
  Object? _song;

  UsbLive? get live => _on ? _live : null;

  String get status {
    if (live case final live?) {
      return 'Playing at ${usbRate(live)}';
    }
    if (device == null) return 'Plug in a USB DAC to use it';
    if (Platform.isIOS) {
      return _on && _song != null
          ? '$device is not at the rate of this song'
          : '$device can follow the rate of each song';
    }
    if (rates.isEmpty) return 'Android has no bit-perfect mode for $device';
    return '$device takes up to ${khz(rates.last)}';
  }

  Future<void> attach() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    _channel.setMethodCallHandler(handle);
    await refresh();
  }

  @visibleForTesting
  Future<void> handle(MethodCall call) async {
    if (call.method != 'usbChanged') return;
    final live = call.arguments as Map?;
    _live = live == null
        ? null
        : (rate: live['rate'] as int, bits: live['bits'] as int?);
    await refresh();
  }

  Future<void> refresh() async {
    try {
      final info = await _channel.invokeMapMethod<String, dynamic>('usbInfo');
      supported = info?['supported'] == true;
      device = info?['device'] as String?;
      rates = [...?info?['rates'] as List?];
    } catch (e) {
      debugPrint('[Usb] no info: $e');
    }
    notifyListeners();
  }

  void use(bool on) {
    if (on == _on) return;
    _on = on;
    _song = null;
    if (Platform.isIOS) {
      if (!on) _send('match', const {});
    } else {
      _send('setBitPerfect', on);
    }
    notifyListeners();
  }

  void match(Track track, String? file) {
    if (!Platform.isIOS || !_on || track.id == _song) return;
    _song = track.id;
    _send('match', {
      'path': file,
      'rate': (track.sampleRate ?? 44100).toDouble(),
    });
  }

  void _send(String method, Object args) => _channel
      .invokeMethod(method, args)
      .catchError((e) => debugPrint('[Usb] $method failed: $e'));
}
