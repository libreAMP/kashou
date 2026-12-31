import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../screens/now_playing_screen.dart';
import 'platform.dart';

// full-height sheet on mobile, centered dialog on desktop
Future<void> openNowPlaying(BuildContext context, {bool lyrics = false}) {
  if (isTv) {
    return Navigator.of(context).push<void>(PageRouteBuilder(
      transitionsBuilder: (_, anim, __, child) =>
          FadeTransition(opacity: anim, child: child),
      pageBuilder: (_, __, ___) => const NowPlayingScreen(),
    ));
  }
  if (isDesktop) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (dialogContext) {
        final size = MediaQuery.of(dialogContext).size;
        final w = math.min(1080.0, size.width - 48);
        final h = math.min(760.0, size.height - 48 - titleStrip);
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          clipBehavior: Clip.antiAlias,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          child: SizedBox(
            width: w,
            height: h,
            child: MediaQuery(
              data: MediaQuery.of(dialogContext).copyWith(size: Size(w, h)),
              child: NowPlayingScreen(lyrics: lyrics),
            ),
          ),
        );
      },
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: false,
    enableDrag: true,
    isDismissible: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.5),
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 260),
      reverseDuration: Duration(milliseconds: 220),
    ),
    constraints: const BoxConstraints.expand(),
    clipBehavior: Clip.none,
    builder: (sheetContext) {
      final mq = MediaQuery.of(sheetContext);
      return MediaQuery(
        data: mq.copyWith(padding: mq.viewPadding),
        child: SizedBox(
          height: mq.size.height,
          width: mq.size.width,
          child: const NowPlayingScreen(),
        ),
      );
    },
  );
}
