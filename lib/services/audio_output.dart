// ignore_for_file: experimental_member_use

import 'package:audio_session/audio_session.dart';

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

String? outputName(Set<AudioDevice> devices) {
  for (final type in _rank) {
    for (final device in devices) {
      if (!device.isOutput || device.type != type) continue;
      return switch (type) {
        AudioDeviceType.builtInSpeaker => 'Speaker',
        AudioDeviceType.wiredHeadphones ||
        AudioDeviceType.wiredHeadset =>
          'Wired headphones',
        _ => device.name.isEmpty ? 'Other output' : device.name,
      };
    }
  }
  return null;
}

Stream<String> outputNames(AudioSession session) =>
    session.devicesStream.map(outputName).where((n) => n != null).cast();
