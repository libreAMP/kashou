import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:provider/provider.dart';

import '../providers/theme_provider.dart';
import '../theme/app_theme.dart';
import '../utils/platform.dart';

class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.body,
    this.appBar,
    this.bottomNavigationBar,
    this.backgroundColor,
    this.extendBody = false,
    this.resizeToAvoidBottomInset,
    this.toastGap = 10,
  });

  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? bottomNavigationBar;
  final Color? backgroundColor;
  final bool extendBody;
  final bool? resizeToAvoidBottomInset;
  final double toastGap;

  @override
  Widget build(BuildContext context) {
    final body = isTv
        ? SafeArea(top: false, bottom: false, child: this.body)
        : this.body;
    if (!usesLiquidGlass(context) || _AppScaffoldScope.exists(context)) {
      return Scaffold(
        body: body,
        appBar: appBar,
        bottomNavigationBar: bottomNavigationBar,
        backgroundColor:
            usesLiquidGlass(context) ? Colors.transparent : backgroundColor,
        extendBody: extendBody,
        resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      );
    }

    final materialAppBar = appBar;
    final glassAppBar = materialAppBar is AppBar
        ? GlassAppBar(
            title: materialAppBar.title,
            leading: materialAppBar.leading,
            actions: materialAppBar.actions,
            centerTitle: materialAppBar.centerTitle ?? true,
            toolbarHeight: materialAppBar.toolbarHeight ?? kToolbarHeight,
            bottom: materialAppBar.bottom,
          )
        : appBar;

    final theme = Theme.of(context);
    return _AppScaffoldScope(
      child: Theme(
        data: theme.copyWith(
          snackBarTheme: theme.snackBarTheme
              .copyWith(insetPadding: EdgeInsets.fromLTRB(16, 5, 16, toastGap)),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: GlassScaffold(
            body: Scaffold(
              backgroundColor: Colors.transparent,
              resizeToAvoidBottomInset: false,
              body: body,
            ),
            appBar: glassAppBar,
            bottomBar: bottomNavigationBar,
            background: const ArtWash(),
            backgroundColor:
                backgroundColor ?? Theme.of(context).colorScheme.surface,
            statusBarStyle: GlassStatusBarStyle.auto,
            // edge fade smears bright art into a white haze
            edgeFade: false,
            extendBody: extendBody,
            resizeToAvoidBottomInset: resizeToAvoidBottomInset,
          ),
        ),
      ),
    );
  }
}

class _AppScaffoldScope extends InheritedWidget {
  const _AppScaffoldScope({required super.child});

  static bool exists(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AppScaffoldScope>() != null;

  @override
  bool updateShouldNotify(_AppScaffoldScope oldWidget) => false;
}

class ArtWash extends StatelessWidget {
  const ArtWash({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    final seed = isDesktop
        ? context.select<ThemeProvider?, Color?>((t) => t?.artSeed)
        : null;
    final dark = theme.brightness == Brightness.dark;
    final tint = seed == null || surface == Colors.black
        ? surface
        : Color.alphaBlend(seed.withValues(alpha: dark ? 0.16 : 0.12), surface);
    return AnimatedContainer(
      duration: EMotion.slow,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.65],
          colors: [tint, surface],
        ),
      ),
      child: child ?? const SizedBox.expand(),
    );
  }
}
