import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/platform.dart';
import 'app_scaffold.dart';
import 'back_chip.dart';

class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.title,
    required this.slivers,
    this.actions = const [],
    this.maxWidth = 900,
  });

  final String title;
  final List<Widget> slivers;
  final List<Widget> actions;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    if (isDesktop || isTv) {
      return BarPage(
        title: title,
        actions: actions,
        maxWidth: maxWidth,
        child: CustomScrollView(slivers: slivers),
      );
    }
    return AppScaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar.large(
            title: Text(title),
            backgroundColor: usesLiquidGlass(context)
                ? Colors.transparent
                : Theme.of(context).colorScheme.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: const BackChip(),
            actions: actions,
          ),
          ...slivers,
        ],
      ),
    );
  }
}

class BarPage extends StatelessWidget {
  const BarPage({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.maxWidth = 900,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: SafeArea(
        bottom: false,
        minimum: isTv
            ? const EdgeInsets.symmetric(horizontal: 48, vertical: 27)
            : EdgeInsets.zero,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 20, 6),
              child: Row(
                children: [
                  const BackChip(),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(title,
                        style: Theme.of(context).textTheme.titleLarge),
                  ),
                  ...actions,
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
