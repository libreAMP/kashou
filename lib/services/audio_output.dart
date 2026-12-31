// ignore_for_file: experimental_member_use

import 'dart:io';

import 'package:audio_session/audio_session.dart';

import '../models/track.dart';

const _rank = [
  AudioDeviceType.bluetoothA2dp,
  AudioDeviceType.bluetoothLe,
  AudioDeviceType.unknown,
  AudioDeviceType.hearingAid,
  AudioDeviceType.usbAudio,
  AudioDeviceType.wiredHeadphones,
  AudioDeviceType.wiredHeadset,
  AudioDeviceType.airPlay,
  AudioDeviceType.carAudio,
  AudioDeviceType.hdmi,
  AudioDeviceType.hdmiArc,
  AudioDeviceType.dock,
  AudioDeviceType.lineAnalog,
  AudioDeviceType.lineDigital,
  AudioDeviceType.auxLine,
  AudioDeviceType.builtInSpeaker,
];

AudioDevice? _pick(Set<AudioDevice> devices) {
  for (final type in _rank) {
    for (final device in devices) {
      if (device.isOutput && device.type == type) return device;
    }
  }
  return null;
}

String? outputName(Set<AudioDevice> devices) {
  final device = _pick(devices);
  return switch (device?.type) {
    null => null,
    AudioDeviceType.builtInSpeaker => 'Speaker',
    AudioDeviceType.wiredHeadphones ||
    AudioDeviceType.wiredHeadset =>
      'Wired headphones',
    _ => device!.name.isEmpty ? 'Other output' : device.name,
  };
}

Stream<String> outputNames(AudioSession session) =>
    session.devicesStream.map(outputName).where((n) => n != null).cast();

const overBluetooth = 'Compressed again to go over Bluetooth';

Future<String?> outputDetail() async {
  if (!Platform.isAndroid && !Platform.isIOS) return null;
  final devices = await (await AudioSession.instance).getDevices();
  final type = _pick(devices)?.type;
  if (type == AudioDeviceType.bluetoothA2dp ||
      type == AudioDeviceType.bluetoothLe) {
    return overBluetooth;
  }
  if (!Platform.isAndroid) return null;
  final rate = await AndroidAudioManager().getOutputSampleRate();
  return rate == null ? null : 'Main mixer runs at ${khz(rate)}';
}
