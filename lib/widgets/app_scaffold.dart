import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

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
            background: const _LiquidGlassBackground(),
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

class _LiquidGlassBackground extends StatelessWidget {
  const _LiquidGlassBackground();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(color: Theme.of(context).colorScheme.surface);
  }
}
