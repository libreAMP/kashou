import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/platform.dart';

typedef Spot = ({Widget art, String title, String? subtitle});

final _spot = ValueNotifier<Spot?>(null);
Timer? _wait;

void showSpot(Spot spot) {
  _wait?.cancel();
  _wait = Timer(const Duration(milliseconds: 250), () => _spot.value = spot);
}

class SpotFocus extends StatelessWidget {
  const SpotFocus({super.key, required this.spot, required this.child});

  final Spot spot;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isTv) return child;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) {
        if (focused) showSpot(spot);
      },
      child: child,
    );
  }
}

class SpotBackdrop extends StatelessWidget {
  const SpotBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topRight,
      child: FractionallySizedBox(
        widthFactor: 0.7,
        heightFactor: 1,
        child: ValueListenableBuilder(
          valueListenable: _spot,
          builder: (context, spot, _) => AnimatedSwitcher(
            duration: EMotion.slow,
            child: spot == null
                ? const SizedBox.expand()
                : RepaintBoundary(
                    key: ValueKey((spot.title, spot.subtitle)),
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (box) => const RadialGradient(
                        center: Alignment(0.7, -0.8),
                        radius: 0.8,
                        colors: [Color(0x99000000), Colors.transparent],
                      ).createShader(box),
                      child: SizedBox.expand(
                        child: ClipRect(
                          child: ImageFiltered(
                            imageFilter: ui.ImageFilter.blur(
                                sigmaX: 14,
                                sigmaY: 14,
                                tileMode: TileMode.clamp),
                            child: FittedBox(
                              fit: BoxFit.cover,
                              child: SizedBox.square(
                                  dimension: 240, child: spot.art),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class SpotTitle extends StatelessWidget {
  const SpotTitle({super.key, required this.idle});

  final String idle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder(
      valueListenable: _spot,
      builder: (context, spot, _) => AnimatedSwitcher(
        duration: EMotion.medium,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.bottomLeft,
          children: [...previous, if (current != null) current],
        ),
        child: Column(
          key: ValueKey(spot?.title),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              spot?.title ?? idle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.displaySmall
                  ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.8),
            ),
            if (spot?.subtitle case final subtitle?)
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
          ],
        ),
      ),
    );
  }
}
