import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

import '../models/track.dart';
import 'audio_output.dart';
import 'equalizer.dart';
import 'usb_audio.dart';

typedef AudioStep = ({
  IconData icon,
  String title,
  String detail,
  bool changes,
});

String _rate(String codec, num bytes, num seconds) => seconds <= 0 || bytes <= 0
    ? codec
    : '$codec ${(bytes * 8 / seconds / 1000).round()} kbps';

String formatOf(Track track, {String? cached, bool shrunk = false}) {
  if (shrunk) return 'MP3 up to 192 kbps';
  if (cached != null) {
    return _rate(cached.endsWith('webm') ? 'Opus' : 'AAC',
        File(cached).lengthSync(), track.duration.inSeconds);
  }
  if (track.path.contains('googlevideo')) {
    final query = Uri.parse(track.path).queryParameters;
    return _rate(
        '${query['mime']}'.contains('webm') ? 'Opus' : 'AAC',
        num.tryParse(query['clen'] ?? '') ?? 0,
        num.tryParse(query['dur'] ?? '') ?? 0);
  }
  if (track.quality case final quality? when track.codec != null) {
    return quality;
  }
  final dot = track.path.lastIndexOf('.');
  final codec = track.codec ??
      (track.isOnline || dot < 0 || track.path.length - dot > 5
          ? 'Compressed stream'
          : track.path.substring(dot + 1).toUpperCase());
  final kbps = track.bitrate ?? 0;
  return kbps > 0 ? '$codec $kbps kbps' : codec;
}

enum Fidelity {
  bitPerfect('Bit-perfect', 'Your DAC gets every bit of the file'),
  lossless('Lossless file', 'Your system handles the last step'),
  bluetooth('Lossless file', 'Bluetooth compresses it on the way out'),
  compressed('Compressed', 'Some detail was dropped to save space');

  const Fidelity(this.title, this.detail);

  final String title;
  final String detail;
}

Fidelity? fidelity(
  Track track, {
  String? cached,
  bool shrunk = false,
  double volume = 1,
  double tempo = 1,
  UsbLive? usb,
  String? outputDetail,
}) {
  final codec = formatOf(track, cached: cached, shrunk: shrunk).split(' ')[0];
  if (track.videoId == null &&
      (track.path.toLowerCase().endsWith('.m4a') ||
          const {'M4A', 'WMA', 'WV', 'WavPack'}.contains(codec))) {
    return null;
  }
  if (!const {'FLAC', 'ALAC', 'WAV', 'AIFF', 'AIF', 'APE', 'TTA'}
      .contains(codec)) {
    return Fidelity.compressed;
  }
  if (usb == null) {
    return outputDetail == overBluetooth
        ? Fidelity.bluetooth
        : Fidelity.lossless;
  }
  final depth = track.bitDepth ?? 32;
  return depth <= 24 && depth <= (usb.bits ?? 0) && volume == 1 && tempo == 1
      ? Fidelity.bitPerfect
      : Fidelity.lossless;
}

List<AudioStep> audioPath(
  Track track, {
  required Equalizer eq,
  required bool leveling,
  required bool casting,
  String? cached,
  bool shrunk = false,
  double volume = 1,
  double tempo = 1,
  UsbLive? usb,
  String? outputDetail,
}) {
  final db = track.loudnessDb;
  final shift = !leveling || db == null || usb != null
      ? 0.0
      : db > 0
          ? -db
          : Platform.isAndroid
              ? min(-db, 10.0)
              : 0.0;
  final cut = (usb?.bits ?? 32) < (track.bitDepth ?? 0);
  final source = (
    icon: track.isOnline && cached == null
        ? Icons.cloud_outlined
        : Icons.folder_open_rounded,
    title: cached != null
        ? 'Song cache'
        : track.isOnline
            ? track.source
            : 'File on this device',
    detail: formatOf(track, cached: cached, shrunk: shrunk),
    changes: false,
  );
  if (casting) {
    return [
      source,
      (
        icon: Icons.cast,
        title: 'Cast device',
        detail: 'It plays the song itself so the equalizer cant reach it',
        changes: false,
      ),
    ];
  }
  return [
    source,
    (
      icon: Icons.equalizer_rounded,
      title: 'Equalizer',
      detail: !eq.on
          ? 'Off'
          : usb != null
              ? 'Skipped for the USB DAC'
              : [
                  eq.preset ?? 'Custom',
                  if (eq.headphone case final name?) 'fixed for $name',
                  if (eq.preamp.abs() >= 0.05)
                    'input ${eq.preamp.toStringAsFixed(1)} dB',
                ].join(', '),
      changes: usb == null &&
          eq.on &&
          (eq.filters.any((f) => f.gain != 0) ||
              eq.preamp != 0 ||
              eq.width != 1 ||
              eq.crossfeed != 0),
    ),
    (
      icon: Icons.volume_up_rounded,
      title: 'Replay Gain',
      detail: !leveling
          ? 'Off'
          : usb != null
              ? 'Skipped for the USB DAC'
              : db == null
                  ? 'No loudness info for this song'
                  : shift.abs() < 0.05
                      ? 'Already at the right level'
                      : '${shift < 0 ? 'Down' : 'Up'} ${shift.abs().toStringAsFixed(1)} dB',
      changes: shift.abs() >= 0.05,
    ),
    if (volume != 1 || tempo != 1)
      (
        icon: Icons.tune_rounded,
        title: 'Volume and tempo',
        detail: '${(volume * 100).round()}% volume, '
            '${(tempo * 100).round()}% tempo',
        changes: true,
      ),
    (
      icon: Icons.headphones_rounded,
      title: eq.output ?? 'System output',
      detail: usb != null
          ? usb.bits == null
              ? 'DAC runs at the song rate ${usbRate(usb)}'
              : '${cut ? 'Cut down to' : 'Bit-perfect at'} ${usbRate(usb)}'
          : outputDetail ?? 'Your system takes it from here',
      changes: cut,
    ),
  ];
}
