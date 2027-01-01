import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/radii.dart';

const _vivid = ColorFilter.matrix([
  0.81, -0.28, -0.03, 0, 128, //
  -0.08, 0.61, -0.03, 0, 128, //
  -0.08, -0.28, 0.86, 0, 128, //
  0, 0, 0, 1, 0, //
]);

Color glassFill(bool dark) => Color(dark ? 0xD12C2C2E : 0xB3FFFFFF);

class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(rXl)),
    this.blur = 24,
    this.tintOpacity = 0.62,
    this.padding = EdgeInsets.zero,
    this.shadow = false,
    this.shadowOffset = const Offset(0, 8),
    this.shadowBlur = 28,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final double blur;
  final double tintOpacity;
  final EdgeInsetsGeometry padding;
  final bool shadow;
  final Offset shadowOffset;
  final double shadowBlur;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final tint = Color.alphaBlend(
      scheme.primary.withValues(alpha: dark ? 0.06 : 0.03),
      scheme.surface,
    ).withValues(alpha: tintOpacity);
    late Widget glass;
    if (usesLiquidGlass(context)) {
      final fill = ColoredBox(
        color: blur == 0 && !dark ? const Color(0xEBFFFFFF) : glassFill(dark),
        child: CustomPaint(
          painter: GlassRimPainter(borderRadius, dark),
          child: Padding(padding: padding, child: child),
        ),
      );
      final blurred = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur);
      glass = ClipRRect(
        borderRadius: borderRadius,
        child: blur == 0
            ? fill
            : BackdropFilter.grouped(
                filter: dark
                    ? blurred
                    : ui.ImageFilter.compose(outer: _vivid, inner: blurred),
                child: fill,
              ),
      );
      if (!dark) {
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            boxShadow: const [
              BoxShadow(
                color: Color(0x1F000000),
                blurRadius: 16,
                blurStyle: BlurStyle.outer,
              ),
            ],
          ),
          child: glass,
        );
      }
    } else {
      final sheen = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: dark ? 0.08 : 0.2),
          Colors.white.withValues(alpha: 0),
          Colors.black.withValues(alpha: dark ? 0.1 : 0.02),
        ],
        stops: const [0, 0.52, 1],
      );

      glass = ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          children: [
            Positioned.fill(
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: ColoredBox(color: tint),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(gradient: sheen),
                ),
              ),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      );
    }

    if (shadow) {
      glass = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.32 : 0.14),
              blurRadius: shadowBlur,
              offset: shadowOffset,
            ),
          ],
        ),
        child: glass,
      );
    }

    return glass;
  }
}

class GlassRimPainter extends CustomPainter {
  const GlassRimPainter(this.radius, this.dark);

  final BorderRadius radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = radius.toRRect(rect);
    Paint edge(double alpha, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: alpha),
          Colors.white.withValues(alpha: 0),
          Colors.white.withValues(alpha: alpha),
        ],
      ).createShader(rect);

    canvas.drawRRect(
        shape,
        edge(dark ? 0.09 : 0.7, 6)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    if (dark) {
      canvas.drawRRect(shape.deflate(0.5), edge(0.18, 1));
      return;
    }
    canvas.drawRRect(
        shape.deflate(0.25),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.5
          ..color = Colors.black.withValues(alpha: 0.1));
  }

  @override
  bool shouldRepaint(GlassRimPainter old) =>
      old.dark != dark || old.radius != radius;
}

class GlassDialogShape extends RoundedRectangleBorder {
  const GlassDialogShape(this.radius, this.dark) : super(borderRadius: radius);

  final BorderRadius radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    canvas
      ..save()
      ..clipRRect(radius.toRRect(rect))
      ..translate(rect.left, rect.top);
    GlassRimPainter(radius, dark).paint(canvas, rect.size);
    canvas.restore();
  }
}
