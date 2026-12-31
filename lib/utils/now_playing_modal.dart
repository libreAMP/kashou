import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../screens/now_playing_screen.dart';
import '../theme/app_theme.dart';
import 'platform.dart';

bool _filled = false;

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
      useSafeArea: false,
      builder: (_) => StatefulBuilder(builder: (dialogContext, setState) {
        final size = MediaQuery.sizeOf(dialogContext);
        final w = _filled ? size.width : math.min(1080.0, size.width - 48);
        final h = _filled
            ? size.height
            : math.min(760.0, size.height - 2 * titleStrip);
        final still = MediaQuery.disableAnimationsOf(dialogContext);
        return Center(
          child: AnimatedContainer(
            duration: still ? Duration.zero : EMotion.medium,
            curve: EMotion.emphasized,
            width: w,
            height: h,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(_filled ? 0 : 28)),
            child: MediaQuery(
              data: MediaQuery.of(dialogContext).copyWith(
                size: Size(w, h),
                padding: EdgeInsets.only(top: _filled ? titleStrip : 0),
              ),
              child: NowPlayingScreen(
                lyrics: lyrics,
                filled: _filled,
                onFill: () => setState(() => _filled = !_filled),
              ),
            ),
          ),
        );
      }),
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
