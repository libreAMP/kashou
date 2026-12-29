import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/services/download_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a locked downloads folder falls back to the private one', () async {
    final root = await Directory.systemTemp.createTemp('kashou');
    final shared = await Directory('${root.path}/Downloads').create();
    final docs = await Directory('${root.path}/docs').create();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => switch (call.method) {
        'getDownloadsDirectory' => shared.path,
        'getTemporaryDirectory' => root.path,
        _ => docs.path,
      },
    );

    expect((await DownloadStore.writableDir()).path, shared.path);
    expect(shared.listSync(), isEmpty);
    await DownloadStore.tracks();
    expect(docs.listSync(), isEmpty);

    await Process.run('chmod', ['500', shared.path]);
    final fallback = await DownloadStore.writableDir();
    expect(fallback.path, '${docs.path}/Downloads');

    File('${fallback.path}/song - artist.m4a').writeAsStringSync('x');
    expect((await DownloadStore.tracks()).single.title, 'song');

    await Process.run('chmod', ['700', shared.path]);
    await root.delete(recursive: true);
  }, skip: Platform.isWindows);
}
