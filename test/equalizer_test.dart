// ignore_for_file: experimental_member_use

import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/services/audio_output.dart';
import 'package:kashou/services/equalizer.dart';
import 'package:kashou/services/headphones.dart';
import 'package:kashou/widgets/eq_graph.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _autoEq = '''
Preamp: -6.3 dB
Filter 1: ON LSC Fc 105 Hz Gain 6.5 dB Q 0.70
Filter 2: ON PK Fc 1000 Hz Gain 6 dB Q 1.41
Filter 3: OFF PK Fc 300 Hz Gain 9 dB Q 1
Filter 4: ON HSC Fc 10000 Hz Gain -4.0 dB Q 0.70
''';

void main() {
  test('reads autoeq text and predicts the real response', () {
    final filters = parseFilters(_autoEq);
    expect(filters.map((f) => f.type),
        [FilterType.lowShelf, FilterType.peak, FilterType.highShelf]);
    final db = eqResponse(filters, points: 1001);
    double at(double f) => db[(eqXOf(f) * 1000).round()];
    expect(at(30), closeTo(6.445, 0.05));
    expect(at(105), closeTo(3.286, 0.05));
    expect(at(1000), closeTo(6.002, 0.05));
    expect(at(10000), closeTo(-1.976, 0.05));
  });

  test('each output keeps its own sound', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({
      'eq_settings_v2':
          '{"on":true,"bands":[],"preset":"Mine","saved":{},"bass":0,"treble":0,'
              '"width":1,"crossfeed":0,"headphoneFilters":[]}'
    });
    final eq = Equalizer.instance..useOutput('Speaker');
    await eq.reload();
    expect((eq.output, eq.preset), ('Speaker', 'Mine'));
    eq.usePreset('Rock');
    eq.useOutput('Buds');
    expect(eq.preset, 'Rock');
    eq.usePreset('Jazz');
    eq.useOutput('Speaker');
    expect(eq.preset, 'Rock');
    await Future<void>.delayed(const Duration(milliseconds: 600));
    eq.output = 'Buds';
    await eq.reload();
    expect((eq.output, eq.preset), ('Buds', 'Jazz'));
    eq.perOutput = false;
    eq.useOutput('Speaker');
    expect(eq.preset, 'Jazz');
  });

  test('music goes to headphones before the speaker', () {
    AudioDevice out(AudioDeviceType type, String name) => AudioDevice(
        id: '$type', name: name, isInput: false, isOutput: true, type: type);
    final speaker = out(AudioDeviceType.builtInSpeaker, 'Pixel');
    final ear = out(AudioDeviceType.builtInEarpiece, 'Pixel');
    expect(outputName({ear, speaker}), 'Speaker');
    expect(outputName({speaker, out(AudioDeviceType.bluetoothA2dp, 'Buds')}),
        'Buds');
    expect(outputName({}), isNull);
  });

  test('windows only gets the equalizer filter', () {
    final filters = parseFilters(_autoEq);
    final windows = mpvFilters(filters, -6, width: 1.5, full: false);
    expect(windows, isNot(contains('shelf')));
    expect(windows, isNot(contains('stereo')));
    expect(mpvFilters(filters, -6), contains('lowshelf=f=105.0'));
    expect(mpvFilters([], 0), '');
  });

  test('finds headphones by loose words', () {
    final all = Headphones.parseIndex(
        '- [Sony WF (ANC On)](./x/in-ear/Sony%20WF%20(ANC%20On)) by x on y\n'
        '- [Sennheiser HD 600](./o/over-ear/Sennheiser%20HD%20600) by o\n');
    expect(all.first.path, 'x/in-ear/Sony%20WF%20(ANC%20On)');
    expect(Headphones.search(all, 'hd 600 senn').single.source, 'o');
  });

  testWidgets('dragging inside a list pulls the nearest band', (t) async {
    final got = <(int, double)>[];
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          SizedBox(
            height: 280,
            child: EqGraph(
              bands: const [EqFilter(100), EqFilter(1000), EqFilter(10000)],
              response: List.filled(128, 0),
              selected: 0,
              onSelected: (_) {},
              onChanged: (i, gain) => got.add((i, gain)),
            ),
          ),
          const SizedBox(height: 2000),
        ]),
      ),
    ));
    final g = await t.startGesture(t.getCenter(find.byType(EqGraph)));
    await g.moveBy(const Offset(0, -20));
    await g.moveBy(const Offset(0, -300));
    await g.up();
    expect(got.last, (1, 12.0));
    expect(t.getTopLeft(find.byType(EqGraph)).dy, 0);
  });
}
