import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useRootNavigator = false,
  bool useSafeArea = false,
  bool enableDrag = true,
  bool isDismissible = true,
  Color? backgroundColor,
  Color? barrierColor,
  BoxConstraints? constraints,
}) {
  final glass = usesLiquidGlass(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useRootNavigator: useRootNavigator,
    useSafeArea: useSafeArea,
    enableDrag: enableDrag,
    isDismissible: isDismissible,
    constraints: constraints,
    barrierColor: barrierColor,
    backgroundColor: glass ? Colors.transparent : backgroundColor,
    elevation: glass ? 0 : null,
    sheetAnimationStyle: glass
        ? const AnimationStyle(
            duration: Duration(milliseconds: 480),
            reverseDuration: Duration(milliseconds: 260),
            curve: Cubic(0.18, 0.9, 0.22, 1.04),
            reverseCurve: Curves.easeInCubic,
          )
        : null,
    builder: glass ? (c) => GlassSheet(child: builder(c)) : builder,
  );
}

Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
}) {
  if (!usesLiquidGlass(context)) {
    return showDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierColor: barrierColor,
      builder: builder,
    );
  }
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 420),
    pageBuilder: (c, _, __) =>
        Theme(data: _alertTheme(Theme.of(c)), child: builder(c)),
    transitionBuilder: (c, anim, _, child) {
      final spring = CurvedAnimation(
        parent: anim,
        curve: const Cubic(0.2, 1.3, 0.3, 1),
        reverseCurve: Curves.easeInCubic,
      );
      // let taps reach the dismiss barrier
      return AnimatedBuilder(
        animation: anim,
        builder: (c, child) => Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: BackdropFilter(
                  filter: ImageFilter.blur(
                      sigmaX: anim.value * 20, sigmaY: anim.value * 20),
                  child: ColoredBox(
                      color: Colors.black.withValues(alpha: anim.value * 0.18)),
                ),
              ),
            ),
            child!,
          ],
        ),
        child: FadeTransition(
          opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.86, end: 1).animate(spring),
            child: child,
          ),
        ),
      );
    },
  );
}

// desktop presents what mobile shows as bottom sheets in a dialog instead
Future<T?> showWideDialog<T>(BuildContext context, WidgetBuilder builder,
    {double maxWidth = 480}) {
  return showAppDialog<T>(
    context: context,
    builder: (dialogContext) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          maxHeight: MediaQuery.of(dialogContext).size.height * 0.85,
        ),
        child: Builder(builder: builder),
      ),
    ),
  );
}

ThemeData _alertTheme(ThemeData t) {
  final scheme = t.colorScheme;
  const text = TextStyle(fontSize: 17, fontWeight: FontWeight.w600);
  const size = Size(96, 46);
  return t.copyWith(
    dialogTheme: t.dialogTheme.copyWith(
      titleTextStyle: TextStyle(
          fontSize: 20, fontWeight: FontWeight.w700, color: scheme.onSurface),
      actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        backgroundColor: scheme.onSurface.withValues(alpha: 0.1),
        foregroundColor: scheme.onSurface,
        shape: const StadiumBorder(),
        minimumSize: size,
        textStyle: text,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: const StadiumBorder(),
        minimumSize: size,
        textStyle: text,
      ),
    ),
  );
}

class GlassSheet extends StatelessWidget {
  const GlassSheet({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    const radius = BorderRadius.vertical(top: Radius.circular(34));
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 40, sigmaY: 40),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainer.withValues(alpha: dark ? 0.62 : 0.7),
            borderRadius: radius,
            border: Border(
              top: BorderSide(
                color: Colors.white.withValues(alpha: dark ? 0.18 : 0.6),
                width: 0.7,
              ),
            ),
          ),
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
    );
  }
}
