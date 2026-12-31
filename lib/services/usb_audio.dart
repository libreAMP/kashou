import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/track.dart';

class UsbAudio extends ChangeNotifier {
  UsbAudio._();

  static final instance = UsbAudio._();
  static const _channel = MethodChannel('com.ryanheise.just_audio.methods');

  bool supported = false;
  String? device;
  List<int> rates = const [];
  ({int rate, int bits})? _live;
  bool _on = false;

  ({int rate, int bits})? get live => _on ? _live : null;

  String get status {
    if (live case final live?) {
      return 'Playing at ${live.bits}-bit ${khz(live.rate)}';
    }
    if (device == null) return 'Plug in a USB DAC to use it';
    if (rates.isEmpty) return 'Android has no bit-perfect mode for $device';
    return '$device takes up to ${khz(rates.last)}';
  }

  Future<void> attach() async {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler(handle);
    await refresh();
  }

  @visibleForTesting
  Future<void> handle(MethodCall call) async {
    if (call.method != 'usbChanged') return;
    final live = call.arguments as Map?;
    _live = live == null
        ? null
        : (rate: live['rate'] as int, bits: live['bits'] as int);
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
    _channel
        .invokeMethod('setBitPerfect', on)
        .catchError((e) => debugPrint('[Usb] not switched: $e'));
    notifyListeners();
  }
}
