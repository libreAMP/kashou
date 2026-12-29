import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/platform.dart';
import 'app_icon.dart';
import 'glass_surface.dart';

class M3EMenuItem {
  const M3EMenuItem({
    required this.label,
    this.icon,
    this.onTap,
    this.selected = false,
    this.hasLeading = false,
    this.trailing,
    this.destructive = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool selected;
  final bool hasLeading;
  final Widget? trailing;
  final bool destructive;
}

class M3EMenu extends StatelessWidget {
  const M3EMenu({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: children);
  }
}

class M3EMenuRow extends StatefulWidget {
  const M3EMenuRow({super.key, required this.item, this.dense = true});

  final M3EMenuItem item;
  final bool dense;

  @override
  State<M3EMenuRow> createState() => _M3EMenuRowState();
}

class _M3EMenuRowState extends State<M3EMenuRow> {
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    if (!widget.item.selected) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, alignment: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final item = widget.item;
    final dense = widget.dense;
    final enabled = item.onTap != null;

    final glass = usesLiquidGlass(context);
    final fg = item.destructive
        ? scheme.onErrorContainer
        : item.selected && !glass
            ? scheme.onSecondaryContainer
            : scheme.onSurface;

    final bg = item.selected && !glass
        ? scheme.secondaryContainer
        : _hovered && enabled
            ? (glass
                ? scheme.onSurface.withValues(alpha: 0.08)
                : scheme.surfaceContainerHighest)
            : Colors.transparent;

    final rowRadius = BorderRadius.circular(glass ? 24 : 12);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: glass ? 0 : 2),
        child: Material(
          color: bg,
          borderRadius: rowRadius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: rowRadius,
            autofocus: isTv && item.selected,
            onTap: item.onTap,
            splashColor: scheme.primary.withValues(alpha: 0.12),
            highlightColor: glass
                ? scheme.onSurface.withValues(alpha: 0.12)
                : scheme.primary.withValues(alpha: 0.06),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 14,
                vertical: dense && !glass ? 9 : 12,
              ),
              child: Row(
                children: [
                  if (item.selected) ...[
                    AppIcon(
                      Icons.check_rounded,
                      size: dense ? 18 : 20,
                      color: item.destructive ? scheme.onErrorContainer : fg,
                    ),
                    const SizedBox(width: 10),
                  ] else if (glass && item.hasLeading) ...[
                    SizedBox(width: (dense ? 18 : 20) + 10),
                  ],
                  if (item.icon != null && (glass || !item.selected)) ...[
                    AppIcon(
                      item.icon,
                      size: dense ? 18 : 20,
                      color: item.destructive
                          ? scheme.onErrorContainer
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                  ] else if (!glass && item.hasLeading && !item.selected) ...[
                    SizedBox(width: (dense ? 18 : 20) + 10),
                  ],
                  Expanded(
                    child: Text(
                      item.label,
                      style: (dense
                              ? theme.textTheme.bodyMedium
                              : theme.textTheme.bodyLarge)
                          ?.copyWith(
                        fontSize:
                            usesLiquidGlass(context) ? glassTitleSize : null,
                        color: enabled ? fg : scheme.onSurfaceVariant,
                        fontWeight: item.selected && !glass
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (item.trailing != null) ...[
                    const SizedBox(width: 10),
                    item.trailing!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class M3EMenuSeparator extends StatelessWidget {
  const M3EMenuSeparator({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(
          horizontal: usesLiquidGlass(context) ? 22 : 16, vertical: 4),
      child: Divider(
        height: 1,
        color: scheme.outlineVariant.withValues(alpha: 0.2),
      ),
    );
  }
}

class _M3EMenuSeparatorEntry extends PopupMenuEntry<void> {
  const _M3EMenuSeparatorEntry();

  @override
  double get height => 9;

  @override
  bool represents(void value) => false;

  @override
  State<_M3EMenuSeparatorEntry> createState() => _M3EMenuSeparatorEntryState();
}

class _M3EMenuSeparatorEntryState extends State<_M3EMenuSeparatorEntry> {
  @override
  Widget build(BuildContext context) {
    return const M3EMenuSeparator();
  }
}

Future<void> showM3EMenu(
  BuildContext context, {
  Rect? targetRect,
  Offset? globalPosition,
  required List<Widget> children,
  double minWidth = 160,
  double maxWidth = 280,
  bool alignEnd = false,
  bool dense = true,
}) {
  final scheme = Theme.of(context).colorScheme;
  final screen = Overlay.of(context).context.size!;
  final rect =
      targetRect ?? Rect.fromLTWH(globalPosition!.dx, globalPosition.dy, 0, 0);

  // flip above the trigger when there is more room up there
  var estimated = 16.0;
  final itemH = usesLiquidGlass(context)
      ? 48.0
      : dense
          ? 40.0
          : 48.0;
  for (final child in children) {
    estimated += child is M3EMenuSeparator ? 9 : itemH;
  }
  final below = screen.height - rect.bottom;
  final top = below >= estimated || below >= rect.top
      ? rect.bottom + 4
      : math.max(8.0, rect.top - estimated - 4);

  // left and right are distances from the viewport edges
  final endGap = math.max(0.0, screen.width - rect.right);
  final canAlignEnd = endGap >= 8;
  final isEnd = alignEnd && canAlignEnd
      ? true
      : alignEnd
          ? false
          : rect.center.dx > screen.width / 2 && canAlignEnd;

  if (usesLiquidGlass(context)) {
    final menuMaxWidth = math.min(maxWidth, math.max(0.0, screen.width - 16));
    final menuMinWidth = math.min(minWidth, menuMaxWidth);
    final horizontalLimit = math.max(8.0, screen.width - menuMaxWidth - 8);
    final menuLeft = rect.left.clamp(8.0, horizontalLimit).toDouble();
    final menuRight = endGap.clamp(8.0, horizontalLimit).toDouble();
    final menuMaxHeight = math.min(estimated, screen.height * 0.55);
    final glassTop = below >= menuMaxHeight + 8 || below >= rect.top
        ? rect.bottom + 6
        : math.max(8.0, rect.top - menuMaxHeight - 6);
    final menuTop = glassTop
        .clamp(
          8.0,
          math.max(
            8.0,
            screen.height - menuMaxHeight - 8,
          ),
        )
        .toDouble();
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss menu',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (context, animation, secondaryAnimation) {
        final menu = GlassSurface(
          padding: const EdgeInsets.symmetric(vertical: 8),
          borderRadius: BorderRadius.circular(32),
          child: Material(
            type: MaterialType.transparency,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: menuMinWidth,
                maxWidth: menuMaxWidth,
                maxHeight: menuMaxHeight,
              ),
              child: SingleChildScrollView(
                child: IntrinsicWidth(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: children,
                  ),
                ),
              ),
            ),
          ),
        );
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        );
        return Stack(
          children: [
            Positioned(
              top: menuTop,
              left: isEnd ? null : menuLeft,
              right: isEnd ? menuRight : null,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.6, end: 1).animate(curved),
                alignment: glassTop < rect.top
                    ? (isEnd ? Alignment.bottomRight : Alignment.bottomLeft)
                    : (isEnd ? Alignment.topRight : Alignment.topLeft),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(32),
                    boxShadow: const [
                      BoxShadow(color: Color(0x33000000), blurRadius: 30),
                    ],
                  ),
                  child: menu,
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(opacity: animation, child: child);
      },
    );
  }

  return showMenu<void>(
    context: context,
    color: scheme.surfaceContainer,
    elevation: 3,
    shadowColor: Colors.black.withValues(alpha: 0.25),
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    ),
    clipBehavior: Clip.antiAlias,
    menuPadding: const EdgeInsets.symmetric(vertical: 8),
    constraints: BoxConstraints(
      minWidth: minWidth,
      maxWidth: maxWidth,
    ),
    position: RelativeRect.fromLTRB(
      isEnd ? endGap + 1 : math.max(0.0, rect.left),
      top,
      isEnd ? endGap : math.max(0.0, rect.left) + 1,
      math.max(0.0, screen.height - rect.bottom),
    ),
    items: children.map<PopupMenuEntry<void>>((child) {
      if (child is M3EMenuSeparator) {
        return const _M3EMenuSeparatorEntry();
      }
      return PopupMenuItem<void>(
        padding: EdgeInsets.zero,
        enabled: false,
        height: dense ? 40 : 48,
        child: child,
      );
    }).toList(),
  );
}
