import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'desktop_audio_platform.dart';
import 'usb_audio.dart';

enum FilterType { peak, lowShelf, highShelf }

class EqFilter {
  const EqFilter(this.freq,
      {this.type = FilterType.peak, this.gain = 0, this.q = 1.41});

  final FilterType type;
  final double freq;
  final double gain;
  final double q;

  EqFilter copyWith(
          {FilterType? type, double? freq, double? gain, double? q}) =>
      EqFilter(freq ?? this.freq,
          type: type ?? this.type, gain: gain ?? this.gain, q: q ?? this.q);

  List<double> toJson() => [type.index.toDouble(), freq, gain, q];

  factory EqFilter.fromJson(List json) {
    final v = [for (final n in json) (n as num).toDouble()];
    return EqFilter(v[1],
        type: FilterType.values[v[0].toInt()], gain: v[2], q: v[3]);
  }

  List<double> _coefs() {
    const rate = 48000;
    final a = pow(10, gain / 40).toDouble();
    final w = 2 * pi * freq / rate;
    final alpha = sin(w) / (2 * q);
    if (type == FilterType.peak) {
      return [
        1 + alpha * a,
        -2 * cos(w),
        1 - alpha * a,
        1 + alpha / a,
        -2 * cos(w),
        1 - alpha / a,
      ];
    }
    final sign = type == FilterType.lowShelf ? 1 : -1;
    final c = sign * cos(w);
    final root = 2 * sqrt(a) * alpha;
    return [
      a * ((a + 1) - (a - 1) * c + root),
      sign * 2 * a * ((a - 1) - (a + 1) * c),
      a * ((a + 1) - (a - 1) * c - root),
      (a + 1) + (a - 1) * c + root,
      sign * -2 * ((a - 1) + (a + 1) * c),
      (a + 1) + (a - 1) * c - root,
    ];
  }
}

List<double> eqResponse(List<EqFilter> filters, {int points = 128}) {
  final coefs = [
    for (final f in filters)
      if (f.gain != 0) f._coefs()
  ];
  double power(double x, double y, double z, double c1, double c2) =>
      x * x + y * y + z * z + 2 * y * (x + z) * c1 + 2 * x * z * c2;
  return List.generate(points, (i) {
    final w = 2 * pi * eqFreqAt(i / (points - 1)) / 48000;
    final c1 = cos(w);
    final c2 = cos(2 * w);
    var db = 0.0;
    for (final k in coefs) {
      db += 10 *
          log(power(k[0], k[1], k[2], c1, c2) /
              power(k[3], k[4], k[5], c1, c2)) /
          ln10;
    }
    return db;
  });
}

double eqFreqAt(double x) => 20 * pow(1000, x).toDouble();
double eqXOf(double freq) => log(freq / 20) / log(1000);

List<EqFilter> parseFilters(String text) {
  final line = RegExp(
      r'^\s*Filter[^:]*:\s*ON\s+(PK|PEQ|LSC?|HSC?|LSQ|HSQ)\s+Fc\s+([\d.]+)\s*Hz\s+Gain\s+([-+]?[\d.]+)\s*dB(?:\s+Q\s+([\d.]+))?',
      caseSensitive: false,
      multiLine: true);
  final found = <EqFilter>[];
  for (final m in line.allMatches(text).take(16)) {
    final freq = double.tryParse(m[2]!);
    final gain = double.tryParse(m[3]!);
    final q = double.tryParse(m[4] ?? '0.71');
    if (freq == null || gain == null || q == null) continue;
    found.add(EqFilter(
      freq.clamp(20, 20000).toDouble(),
      type: switch (m[1]![0].toUpperCase()) {
        'L' => FilterType.lowShelf,
        'H' => FilterType.highShelf,
        _ => FilterType.peak,
      },
      gain: gain.clamp(-24, 24).toDouble(),
      q: q.clamp(0.1, 20).toDouble(),
    ));
  }
  return found;
}

String mpvFilters(List<EqFilter> filters, double preamp,
    {double width = 1, double crossfeed = 0, bool full = true}) {
  String at(String name, double f, double q, double g) =>
      '$name=f=${f.toStringAsFixed(1)}:t=q:w=${q.toStringAsFixed(6)}:g=${g.toStringAsFixed(2)}';
  final parts = [
    if (preamp != 0) at('equalizer', 11000, 0.00001, preamp),
    for (final f in filters)
      if (f.gain != 0)
        switch (f.type) {
          FilterType.peak => at('equalizer', f.freq, f.q, f.gain),
          FilterType.lowShelf => full
              ? at('lowshelf', f.freq, f.q, f.gain)
              : at('equalizer', f.freq / 4, 0.3, f.gain),
          FilterType.highShelf => full
              ? at('highshelf', f.freq, f.q, f.gain)
              : at('equalizer', min(f.freq * 2.5, 20000), 0.2, f.gain),
        },
    if (full && width != 1)
      'extrastereo=m=${width.toStringAsFixed(2)}:c=disabled',
    if (full && crossfeed != 0)
      'crossfeed=strength=${crossfeed.toStringAsFixed(2)}',
  ];
  return parts.isEmpty ? '' : 'lavfi=[${parts.join(',')}]';
}

class Equalizer extends ChangeNotifier {
  Equalizer._();

  static final instance = Equalizer._();
  static const _key = 'eq_settings_v2';
  static const _channel = MethodChannel('com.ryanheise.just_audio.methods');
  static const maxGain = 12.0;

  static const _flat = [
    EqFilter(31),
    EqFilter(62),
    EqFilter(125),
    EqFilter(250),
    EqFilter(500),
    EqFilter(1000),
    EqFilter(2000),
    EqFilter(4000),
    EqFilter(8000),
    EqFilter(16000),
  ];

  static const _curves = {
    'Flat': [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
    'Classical': [4.5, 3.5, 3.0, 2.0, -1.5, -1.5, 0.0, 2.0, 3.5, 4.0],
    'Dance': [3.5, 6.0, 5.0, 2.0, 0.0, 0.0, -2.0, -2.0, 3.5, 4.5],
    'Folk': [2.5, 1.5, 0.0, 1.5, 2.5, 1.5, 0.0, -1.0, 1.5, 0.0],
    'Heavy Metal': [4.0, 3.0, 0.0, 3.0, 4.0, 3.0, 0.0, -2.0, 3.0, 4.0],
    'Hip Hop': [5.0, 4.0, 1.5, 2.5, -1.0, -1.0, 1.5, -1.0, 2.0, 3.0],
    'Jazz': [3.5, 2.5, 1.0, 2.0, -1.5, -1.5, 0.0, 1.5, 2.5, 3.5],
    'Pop': [-1.5, 1.5, 3.5, 4.0, 3.0, 0.0, -1.5, -1.5, -1.0, -1.0],
    'Rock': [4.5, 3.0, -2.0, -3.5, -1.0, 2.5, 4.0, 5.0, 5.0, 5.0],
  };

  bool on = false;
  List<EqFilter> bands = _flat;
  String? preset = 'Flat';
  Map<String, List<EqFilter>> saved = {};
  double bass = 0;
  double treble = 0;
  double width = 1;
  double crossfeed = 0;
  double? manualPreamp;
  String? headphone;
  List<EqFilter> headphoneFilters = [];
  bool _comparing = false;
  bool perOutput = true;
  String? output;
  Map<String, dynamic> _outputs = {};
  bool _loaded = false;

  static bool get hasStereo => !Platform.isWindows;

  Map<String, List<EqFilter>> get presets => {
        for (final e in _curves.entries)
          e.key: [
            for (var i = 0; i < 10; i++) _flat[i].copyWith(gain: e.value[i])
          ],
        ...saved,
      };

  List<EqFilter> get filters => [
        ...headphoneFilters,
        ...bands,
        EqFilter(105, type: FilterType.lowShelf, gain: bass, q: 0.7),
        EqFilter(8000, type: FilterType.highShelf, gain: treble, q: 0.7),
      ];

  double get preamp => manualPreamp ?? -eqResponse(filters).fold(0.0, max);

  bool get mayClip =>
      manualPreamp != null &&
      eqResponse(filters).reduce(max) + manualPreamp! > 0.1;

  Future<void> load() async {
    AppLifecycleListener(onHide: () {
      if (_comparing) compare(false);
      if (_saveTimer?.isActive ?? false) _save();
    });
    UsbAudio.instance.addListener(_push);
    await reload();
  }

  Future<void> reload() async {
    final prefs = await SharedPreferences.getInstance();
    final connected = output;
    try {
      if (prefs.getString(_key) case final raw?) {
        _read(jsonDecode(raw) as Map<String, dynamic>);
      } else if (prefs.getString('eq_settings_v1') case final raw?) {
        final old = jsonDecode(raw) as Map<String, dynamic>;
        on = old['on'] as bool? ?? false;
        final name = '${old['preset']}'.toLowerCase();
        for (final e in presets.entries) {
          if (e.key.toLowerCase() != name) continue;
          preset = e.key;
          bands = e.value;
        }
      }
    } catch (e) {
      debugPrint('Equalizer settings failed: $e');
    }
    _loaded = true;
    if (connected != null) useOutput(connected);
    _push();
    notifyListeners();
  }

  void useOutput(String name) {
    if (name == output) return;
    if (!_loaded) {
      output = name;
      return;
    }
    if (perOutput) {
      if (output case final old?) _outputs[old] = _sound;
      if (_outputs[name] case final Map<String, dynamic> sound) {
        _readSound(sound);
      }
    }
    output = name;
    _push();
    notifyListeners();
    _save();
  }

  static List<EqFilter> _list(dynamic json) =>
      [for (final f in json as List) EqFilter.fromJson(f as List)];

  void _read(Map<String, dynamic> m) {
    saved = {
      for (final e in (m['saved'] as Map).entries) '${e.key}': _list(e.value)
    };
    perOutput = m['perOutput'] as bool? ?? true;
    output = m['output'] as String?;
    _outputs = {...?m['outputs'] as Map<String, dynamic>?};
    _readSound(m);
  }

  void _readSound(Map<String, dynamic> m) {
    on = m['on'] as bool;
    bands = _list(m['bands']);
    preset = m['preset'] as String?;
    bass = (m['bass'] as num).toDouble();
    treble = (m['treble'] as num).toDouble();
    width = (m['width'] as num).toDouble();
    crossfeed = (m['crossfeed'] as num).toDouble();
    manualPreamp = (m['preamp'] as num?)?.toDouble();
    headphone = m['headphone'] as String?;
    headphoneFilters = _list(m['headphoneFilters']);
  }

  Timer? _saveTimer;
  Timer? _pushTimer;

  void change(VoidCallback edit) {
    edit();
    notifyListeners();
    _pushTimer ??= Timer(
        Duration(
            milliseconds: Platform.isLinux || Platform.isWindows ? 150 : 30),
        () {
      _pushTimer = null;
      _push();
    });
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), _save);
  }

  void setBand(int i, EqFilter band) => change(() {
        bands = List.of(bands)..[i] = band;
        preset = null;
      });

  void usePreset(String name) => change(() {
        bands = presets[name]!;
        preset = name;
      });

  void savePreset(String name) => change(() {
        saved = {...saved, name: bands};
        preset = name;
      });

  void deletePreset(String name) => change(() {
        saved = {...saved}..remove(name);
        if (preset == name) preset = null;
      });

  void setHeadphone(String? name, [List<EqFilter> filters = const []]) =>
      change(() {
        headphone = name;
        headphoneFilters = filters;
        if (name != null) on = true;
      });

  static bool isBuiltIn(String name) => _curves.containsKey(name);

  void compare(bool holding) {
    _comparing = holding;
    _push();
    notifyListeners();
  }

  bool get comparing => _comparing;

  static List<List<double>> _pack(List<EqFilter> l) =>
      [for (final f in l) f.toJson()];

  Map<String, dynamic> get _sound => {
        'on': on,
        'bands': _pack(bands),
        'preset': preset,
        'bass': bass,
        'treble': treble,
        'width': width,
        'crossfeed': crossfeed,
        'preamp': manualPreamp,
        'headphone': headphone,
        'headphoneFilters': _pack(headphoneFilters),
      };

  Future<void> _save() async {
    (await SharedPreferences.getInstance()).setString(
        _key,
        jsonEncode({
          ..._sound,
          'saved': saved.map((k, v) => MapEntry(k, _pack(v))),
          'perOutput': perOutput,
          'output': output,
          'outputs': _outputs,
        }));
  }

  void _push() {
    final active = _comparing ? const <EqFilter>[] : filters;
    final wide = _comparing ? 1.0 : width;
    final feed = _comparing ? 0.0 : crossfeed;
    if (Platform.isLinux || Platform.isWindows) {
      DesktopMediaKitPlayer.setFilters(on
          ? mpvFilters(active, preamp,
              width: wide, crossfeed: feed, full: Platform.isLinux)
          : '');
      return;
    }
    _channel.invokeMethod('setEqualizer', {
      'on': on && UsbAudio.instance.live == null,
      'preamp': preamp,
      'width': wide,
      'crossfeed': feed / 2,
      'bands': [for (final f in active) ...f.toJson()],
    }).catchError((e) => debugPrint('Equalizer failed: $e'));
  }
}
