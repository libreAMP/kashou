import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/services/waveform.dart';
import 'package:kashou/widgets/wave_seek_bar.dart';

void main() {
  test('levels are scaled to the loudest part', () {
    expect(Waveform.scale([0, 0.25, 0.5]), [0, 97, 255]);
    expect(Waveform.scale([0, 0]), isNull);
  });

  testWidgets('dragging the wave seeks once on release', (t) async {
    final dir = Directory.systemTemp.createTempSync('wave');
    final song = File('${dir.path}/a.mp3')..writeAsBytesSync([1]);
    final calls = t.binding.defaultBinaryMessenger;
    calls.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => dir.path);
    calls.setMockMethodCallHandler(
        const MethodChannel('com.libreamp.kashou/waveform'),
        (_) async => [for (var i = 0; i < Waveform.bars; i++) i / 80]);
    final seeks = <double>[];
    await t.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          width: 400,
          child: WaveSeekBar(
            path: song.path,
            value: 0,
            max: 1000,
            onSeek: seeks.add,
            active: Colors.blue,
            inactive: Colors.grey,
            fallback: const Text('plain'),
          ),
        ),
      ),
    ));
    expect(find.text('plain'), findsOneWidget);
    for (var i = 0; i < 200 && find.text('plain').evaluate().isNotEmpty; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(find.text('plain'), findsNothing);
    final box = t.getRect(find.byType(WaveSeekBar));
    final drag = await t.startGesture(box.centerLeft + const Offset(40, 0));
    await drag.moveBy(const Offset(60, 0));
    await drag.moveBy(const Offset(200, 0));
    expect(seeks, isEmpty);
    await drag.up();
    await t.pumpAndSettle();
    expect(seeks.single, closeTo(750, 1));
  });
}
