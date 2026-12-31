import 'dart:io';

import 'package:flutter/foundation.dart';

// single source of truth for platform adaptation across the ui
bool isTv = false;

final bool isDesktop =
    !kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS);

final double titleStrip = !kIsWeb && Platform.isMacOS ? 52 : 0;

final bool isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);

bool isTablet = false;

bool get isWideLayout => isDesktop || isTv || isTablet;

bool tvDetected = false;

void applyLayout(String mode) {
  isTv = mode == 'Mobile' ? false : mode == 'TV' || tvDetected;
}
