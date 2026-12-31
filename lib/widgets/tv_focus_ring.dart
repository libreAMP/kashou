import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../utils/platform.dart';
import 'dpad_focus.dart';
import 'player_nav_bar.dart';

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
  Timer? _hold;
  FocusNode? _picked;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_wake);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_wake);
    _hold?.cancel();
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
    if (isTv && (node is FocusScopeNode || node == _picked)) _pick(node!);
  }

  void _pick(FocusNode node) {
    final scope = node is FocusScopeNode ? node : node.enclosingScope!;
    final nodes = scope.traversalDescendants.where((n) =>
        n.context?.findAncestorWidgetOfExactType<PlayerNavRail>() == null);
    if (nodes.isEmpty) return;
    int place(FocusNode n) => n.rect.left.round() * 100000 + n.rect.top.round();
    _picked = nodes.reduce((a, b) => place(b) < place(a) ? b : a)
      ..requestFocus();
  }

  static final _okKeys = {
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.gameButtonA,
  };

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    _picked = null;
    final target = FocusManager.instance.primaryFocus?.context;
    if (!isTv || target == null || !_okKeys.contains(event.logicalKey)) {
      return KeyEventResult.ignored;
    }
    if (target.findAncestorWidgetOfExactType<EditableText>() != null) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) {
      _hold = Timer(const Duration(milliseconds: 500), () {
        if (!target.mounted) return;
        if (Actions.maybeFind<MenuIntent>(target) != null) {
          Actions.invoke(target, const MenuIntent());
        }
      });
    } else if (event is KeyUpEvent) {
      final tapped = _hold?.isActive ?? false;
      _hold?.cancel();
      if (tapped) Actions.maybeInvoke(target, const ActivateIntent());
    }
    return KeyEventResult.handled;
  }

  Rect? _target(FocusNode? node) {
    if (!isTv || node == null || node is FocusScopeNode) return null;
    final box = node.context?.findRenderObject();
    if (box is! RenderBox || !box.attached) return null;
    if (node.context!.findAncestorWidgetOfExactType<OwnFocusLook>() != null) {
      return null;
    }
    final rect = Rect.fromCenter(
      center: box.localToGlobal(box.size.center(Offset.zero)),
      width: box.size.width,
      height: box.size.height,
    );
    final screen = MediaQuery.sizeOf(context);
    final whole =
        rect.width > screen.width * 0.9 && rect.height > screen.height * 0.5;
    return whole ? null : rect.inflate(4);
  }

  @override
  Widget build(BuildContext context) {
    final rect = _rect;
    final round = rect != null &&
        rect.longestSide < 120 &&
        rect.longestSide - rect.shortestSide < 8;
    return NotificationListener<Notification>(
      onNotification: (n) {
        final moved = n is ScrollNotification || n is ScrollMetricsNotification;
        if (isTv && moved && !_ticker.isActive) _ticker.start();
        return false;
      },
      child: Stack(
        textDirection: TextDirection.ltr,
        fit: StackFit.expand,
        children: [
          Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: _onKey,
            child: widget.child,
          ),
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
                        round ? 60 : math.min(16, rect.shortestSide / 2)),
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
