import 'dart:io';

import 'package:flutter/foundation.dart';

// single source of truth for platform adaptation across the ui
bool isTv = false;

final bool isDesktop =
    !kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS);

final double titleStrip = !kIsWeb && Platform.isMacOS ? 52 : 0;

final bool isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);

final bool lowMemory = _lowMemory();

bool _lowMemory() {
  if (kIsWeb || !(Platform.isLinux || Platform.isAndroid)) return false;
  try {
    return isLowMemory(File('/proc/meminfo').readAsStringSync());
  } catch (_) {
    return false;
  }
}

bool isLowMemory(String meminfo) {
  final kb = RegExp(r'MemTotal:\s+(\d+)').firstMatch(meminfo)?[1];
  return kb != null && int.parse(kb) < 3 * 1024 * 1024;
}

bool isTablet = false;

bool get isWideLayout => isDesktop || isTv || isTablet;

bool tvDetected = false;

void applyLayout(String mode) {
  isTv = mode == 'Mobile' ? false : mode == 'TV' || tvDetected;
}
