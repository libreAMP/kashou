import 'dart:math';

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import '../utils/platform.dart';
import '../widgets/glass_surface.dart';
import 'radii.dart';

enum AppAppearance { material, liquidGlass }

class KashouAppearance extends ThemeExtension<KashouAppearance> {
  const KashouAppearance(this.value);

  final AppAppearance value;

  @override
  KashouAppearance copyWith({AppAppearance? value}) =>
      KashouAppearance(value ?? this.value);

  @override
  KashouAppearance lerp(KashouAppearance? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}

const double kPageMaxWidth = 1600;

double get glassTitleSize => isDesktop ? 14 : 16;
double get glassSubtitleSize => isDesktop ? 12 : 14;

bool usesLiquidGlass(BuildContext context) =>
    Theme.of(context).extension<KashouAppearance>()?.value ==
    AppAppearance.liquidGlass;

// m3 expressive motion tokens
abstract class EMotion {
  static const Duration fast = Duration(milliseconds: 200);
  static const Duration medium = Duration(milliseconds: 350);
  static const Duration slow = Duration(milliseconds: 500);

  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = SpringCurve(0.6, 800);
  static const Curve spring = SpringCurve(0.8, 380);
}

class SpringCurve extends Curve {
  const SpringCurve(this.damping, this.stiffness);

  final double damping;
  final double stiffness;

  @override
  double transformInternal(double t) {
    final speed = sqrt(stiffness);
    final wave = speed * sqrt(1 - damping * damping);
    final x = t * EMotion.medium.inMilliseconds / 1000;
    return 1 -
        exp(-damping * speed * x) *
            (cos(wave * x) + damping * speed / wave * sin(wave * x));
  }
}

SliderThemeData m3eSliderTheme(
  BuildContext context, {
  double trackHeight = 16,
  Size thumbSize = const Size(4, 44),
  bool centered = false,
}) {
  final scheme = Theme.of(context).colorScheme;
  final pressedThumb = Size(2, thumbSize.height);
  SliderTrackShape track = const GappedSliderTrackShape();
  if (centered) track = const CenteredTrackShape();
  return SliderThemeData(
    trackHeight: trackHeight,
    tickMarkShape: const StepDotTickMark(),
    trackShape: track,
    trackGap: 6,
    thumbShape: const HandleThumbShape(),
    thumbSize: WidgetStateProperty.resolveWith<Size?>(
      (states) =>
          states.contains(WidgetState.pressed) ? pressedThumb : thumbSize,
    ),
    activeTrackColor: scheme.primary,
    inactiveTrackColor: scheme.surfaceContainerHighest,
    thumbColor: scheme.primary,
    overlayColor: scheme.primary.withValues(alpha: 0.12),
    overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
    valueIndicatorShape: const RoundedRectSliderValueIndicatorShape(),
    showValueIndicator: ShowValueIndicator.onDrag,
  );
}

// flutter skips tick marks it thinks are too dense
class StepDotTickMark extends SliderTickMarkShape {
  const StepDotTickMark({this.radius = 1.5});

  final double radius;

  @override
  Size getPreferredSize({
    required SliderThemeData sliderTheme,
    required bool isEnabled,
  }) =>
      const Size(1, 1);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    required bool isEnabled,
  }) {
    RoundSliderTickMarkShape(tickMarkRadius: radius).paint(
      context,
      center,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      textDirection: textDirection,
      thumbCenter: thumbCenter,
      isEnabled: isEnabled,
    );
  }
}

class CenteredTrackShape extends SliderTrackShape with BaseSliderTrackShape {
  const CenteredTrackShape();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final track = getPreferredRect(
        parentBox: parentBox, offset: offset, sliderTheme: sliderTheme);
    final gap = (sliderTheme.trackGap ?? 0) + 2;
    final x = thumbCenter.dx;
    final middle = track.center.dx;
    final outer = Radius.circular(track.height / 2);
    const inner = Radius.circular(2);
    void bar(double left, double right, Color? color) {
      if (right <= left) return;
      context.canvas.drawRRect(
        RRect.fromLTRBAndCorners(left, track.top, right, track.bottom,
            topLeft: left == track.left ? outer : inner,
            bottomLeft: left == track.left ? outer : inner,
            topRight: right == track.right ? outer : inner,
            bottomRight: right == track.right ? outer : inner),
        Paint()..color = color!,
      );
    }

    final low = min(x, middle);
    final high = max(x, middle);
    bar(track.left, low == x ? x - gap : middle - 2,
        sliderTheme.inactiveTrackColor);
    bar(high == x ? x + gap : middle + 2, track.right,
        sliderTheme.inactiveTrackColor);
    bar(low == x ? x + gap : middle, high == x ? x - gap : middle,
        sliderTheme.activeTrackColor);
  }
}

ThemeData buildKashouTheme(
  ColorScheme scheme,
  TextTheme text, {
  AppAppearance appearance = AppAppearance.material,
}) {
  final glass = appearance == AppAppearance.liquidGlass;
  final dark = scheme.brightness == Brightness.dark;
  var boldText = text.copyWith(
    headlineMedium: text.headlineMedium?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -0.5,
    ),
    headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
    titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
  );

  if (isDesktop) {
    boldText = boldText.copyWith(
      titleMedium: boldText.titleMedium?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
      titleSmall: boldText.titleSmall?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: boldText.bodyLarge?.copyWith(fontSize: 15),
      bodyMedium: boldText.bodyMedium?.copyWith(fontSize: 13.5),
      bodySmall: boldText.bodySmall?.copyWith(fontSize: 12.5),
      labelLarge: boldText.labelLarge?.copyWith(fontSize: 13.5),
      labelMedium: boldText.labelMedium?.copyWith(fontSize: 12.5),
      displaySmall: boldText.displaySmall?.copyWith(fontSize: 30),
      headlineLarge: boldText.headlineLarge?.copyWith(fontSize: 26),
      headlineMedium: boldText.headlineMedium?.copyWith(fontSize: 23),
      headlineSmall: boldText.headlineSmall?.copyWith(fontSize: 19),
      titleLarge: boldText.titleLarge?.copyWith(fontSize: 18),
    );
  }
  if (isTv) {
    boldText = boldText.copyWith(
      headlineSmall: boldText.headlineSmall?.copyWith(fontSize: 22),
      titleSmall: boldText.titleSmall?.copyWith(fontSize: 16),
      bodySmall: boldText.bodySmall?.copyWith(fontSize: 14),
      labelMedium: boldText.labelMedium?.copyWith(fontSize: 14),
      labelSmall: boldText.labelSmall?.copyWith(fontSize: 14),
    );
  }
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    textTheme: boldText,
    extensions: [KashouAppearance(appearance)],
    splashFactory: glass ? NoSplash.splashFactory : InkSparkle.splashFactory,
    dialogTheme: DialogThemeData(
      backgroundColor: glass ? glassFill(dark) : null,
      elevation: glass ? 0 : null,
      shape: glass
          ? GlassDialogShape(BorderRadius.circular(30), dark)
          : RoundedRectangleBorder(borderRadius: BorderRadius.circular(rXl)),
      titleTextStyle: boldText.headlineMedium?.copyWith(
        color: scheme.onSurface,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
      contentTextStyle: boldText.bodyMedium?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(rXl)),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(rXl),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4)),
      ),
      textStyle: boldText.bodyMedium?.copyWith(color: scheme.onSurface),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(rXl),
            side: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
        ),
      ),
    ),
    filledButtonTheme: appearance == AppAppearance.liquidGlass
        ? FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.onSurface.withValues(alpha: 0.08),
              foregroundColor: scheme.primary,
              elevation: 0,
              textStyle: boldText.labelLarge?.copyWith(
                  fontSize: glassTitleSize, fontWeight: FontWeight.w600),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          )
        : null,
    inputDecorationTheme: appearance == AppAppearance.liquidGlass
        ? InputDecorationTheme(
            filled: true,
            fillColor: scheme.onSurface.withValues(alpha: 0.08),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none),
          )
        : null,
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: glass
          ? GlassDialogShape(BorderRadius.circular(22), dark)
          : RoundedRectangleBorder(borderRadius: BorderRadius.circular(rMd)),
      backgroundColor: glass ? Color(dark ? 0xFF2C2C2E : 0xFFF2F2F7) : null,
      contentTextStyle:
          glass ? text.bodyLarge?.copyWith(color: scheme.onSurface) : null,
      actionTextColor: glass ? scheme.primary : null,
      insetPadding: glass ? const EdgeInsets.fromLTRB(16, 5, 16, 10) : null,
    ),
    switchTheme: SwitchThemeData(
      thumbIcon: WidgetStateProperty.resolveWith<Icon?>((states) {
        if (states.contains(WidgetState.selected)) {
          return Icon(Icons.check_rounded, size: 16, color: scheme.primary);
        }
        return Icon(
          Icons.close_rounded,
          size: 14,
          color: scheme.surfaceContainerHighest,
        );
      }),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        // cupertino keeps the ios swipe back
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}
