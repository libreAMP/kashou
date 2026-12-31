import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/models/track.dart';
import 'package:kashou/screens/downloads_screen.dart';
import 'package:kashou/services/download_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('a saved song asks before it is deleted', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final dir = Directory.systemTemp.createTempSync('kashou');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/song.m4a')..writeAsStringSync('x');
    final jobs = DownloadManager.instance.jobs;
    addTearDown(jobs.clear);
    jobs.add(DownloadJob(
      track: Track(
        id: 'a',
        title: 'Song',
        artist: 'Someone',
        album: '',
        path: file.path,
        duration: Duration.zero,
      ),
      status: 'done',
    ));

    await tester.pumpWidget(const MaterialApp(home: DownloadsScreen()));
    await tester.pump(const Duration(seconds: 1));

    Future<void> answer(String label) async {
      await tester.tap(find.byTooltip('Delete'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text(label));
      await tester.pump(const Duration(seconds: 1));
    }

    await answer('Cancel');
    expect(file.existsSync(), isTrue);
    expect(jobs, hasLength(1));

    await answer('Delete');
    expect(file.existsSync(), isFalse);
    expect(jobs, isEmpty);
  });
}
