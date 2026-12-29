import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_theme.dart';
import '../utils/platform.dart';

class TvFocusRing extends StatefulWidget {
  const TvFocusRing({super.key, required this.child});

  final Widget child;

  @override
  State<TvFocusRing> createState() => _TvFocusRingState();
}

class _TvFocusRingState extends State<TvFocusRing>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_follow);
  Rect? _rect;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_wake);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_wake);
    _ticker.dispose();
    super.dispose();
  }

  void _wake() {
    if (!isTv && _rect == null) return;
    _ticker
      ..stop()
      ..start();
  }

  void _follow(Duration elapsed) {
    final node = FocusManager.instance.primaryFocus;
    final rect = _target(node);
    if (rect != _rect) setState(() => _rect = rect);
    if (elapsed < const Duration(milliseconds: 600)) return;
    _ticker.stop();
    if (isTv && node is FocusScopeNode) node.nextFocus();
  }

  Rect? _target(FocusNode? node) {
    if (!isTv || node == null || node is FocusScopeNode) return null;
    if (node.context?.findRenderObject()?.attached != true) return null;
    final rect = node.rect;
    final screen = MediaQuery.sizeOf(context);
    final whole =
        rect.width > screen.width * 0.9 && rect.height > screen.height * 0.5;
    return whole ? null : rect.inflate(4);
  }

  @override
  Widget build(BuildContext context) {
    final rect = _rect;
    final round = rect != null &&
        rect.longestSide < 90 &&
        rect.longestSide - rect.shortestSide < 8;
    return NotificationListener<ScrollNotification>(
      onNotification: (_) {
        if (isTv && !_ticker.isActive) _ticker.start();
        return false;
      },
      child: Stack(
        textDirection: TextDirection.ltr,
        fit: StackFit.expand,
        children: [
          widget.child,
          if (rect != null)
            AnimatedPositioned.fromRect(
              rect: rect,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 120),
              curve: EMotion.standard,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(
                        round ? 45 : math.min(16, rect.shortestSide / 2)),
                    border: Border.all(
                        color: Theme.of(context).colorScheme.primary, width: 3),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
