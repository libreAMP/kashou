import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' show CupertinoButton, CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassSpring, SpringBuilder, VelocitySpringBuilder;

import '../screens/downloads_screen.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../utils/platform.dart';
import 'glass_surface.dart';
import 'mini_player.dart';
import 'app_icon.dart';

// 64 bar plus 8 padding each side then the 64 player
double contentBottomInset(BuildContext context, {required bool playing}) {
  final safe = MediaQuery.of(context).padding.bottom;
  if (usesLiquidGlass(context) && !isDesktop) {
    return safe + 80 + (playing ? 74 : 0) + 8;
  }
  return safe + (playing ? 96 : 24);
}

class NavItem {
  const NavItem(this.icon, this.selectedIcon, this.label);

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

class PlayerNavBar extends StatefulWidget implements PreferredSizeWidget {
  const PlayerNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.hasPlayer,
    required this.onPlayerTap,
    required this.onPlayerDismiss,
    this.onPlayerExpandDragUpdate,
    this.onPlayerExpandDragEnd,
  });

  final List<NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final bool hasPlayer;
  final VoidCallback onPlayerTap;
  final VoidCallback onPlayerDismiss;
  final ValueChanged<double>? onPlayerExpandDragUpdate;
  final ValueChanged<double>? onPlayerExpandDragEnd;

  @override
  Size get preferredSize => Size.fromHeight(hasPlayer ? 186 : 104);

  @override
  State<PlayerNavBar> createState() => _PlayerNavBarState();
}

class _PlayerNavBarState extends State<PlayerNavBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _expand;
  late final CurvedAnimation _expandAnim;
  double _slide = 0;
  double? _compactWidth;
  final _navKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _expand = AnimationController(
      vsync: this,
      duration: EMotion.fast,
      value: widget.hasPlayer ? 1 : 0,
    );
    _expandAnim = CurvedAnimation(parent: _expand, curve: EMotion.standard);
    _expand.addListener(_tick);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void didUpdateWidget(PlayerNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hasPlayer != oldWidget.hasPlayer) {
      if (widget.hasPlayer) {
        _slide = 0;
        _expand.forward();
      } else {
        _slide = 1;
        _expand.reverse();
      }
    }
    if (widget.selectedIndex != oldWidget.selectedIndex) {
      Future.delayed(EMotion.medium, () {
        if (mounted) _measure();
      });
    }
  }

  @override
  void dispose() {
    _expand.dispose();
    _expandAnim.dispose();
    super.dispose();
  }

  void _tick() => setState(() {});

  void _measure() {
    final ctx = _navKey.currentContext;
    if (ctx == null) return;
    final box = ctx.findRenderObject() as RenderBox;
    final w = box.getMaxIntrinsicWidth(box.size.height);
    if (w > 0 && w != _compactWidth) setState(() => _compactWidth = w);
  }

  @override
  Widget build(BuildContext context) {
    if (usesLiquidGlass(context)) return _buildLiquidGlassBar(context);
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final t = (_expandAnim.value * (1 - _slide)).clamp(0.0, 1.0);
    final radius = BorderRadius.vertical(
      top: Radius.circular(rXl + (rLg - rXl) * t),
      bottom: const Radius.circular(rXl),
    );
    final maxW = MediaQuery.of(context).size.width - 32;
    final compact = _compactWidth;
    final double? width = t == 0
        ? null
        : (compact == null ? maxW : compact + (maxW - compact) * t);

    final pill = Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      elevation: 6,
      shadowColor: Colors.black,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (t > 0)
              ClipRect(
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: t,
                  child: MiniPlayer(
                    embedded: true,
                    onTap: widget.onPlayerTap,
                    onDismiss: widget.onPlayerDismiss,
                    onSlideProgress: (v) => setState(() => _slide = v),
                    onExpandDragUpdate: widget.onPlayerExpandDragUpdate,
                    onExpandDragEnd: widget.onPlayerExpandDragEnd,
                  ),
                ),
              ),
            SizedBox(
              key: _navKey,
              child: _BubbleNavBar(
                items: widget.items,
                selectedIndex: widget.selectedIndex,
                onSelected: widget.onDestinationSelected,
              ),
            ),
          ],
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 12 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [SizedBox(width: width, child: pill)],
      ),
    );
  }

  Widget _buildLiquidGlassBar(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final tabs = SizedBox(
      height: 64,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: GlassSurface(
              borderRadius: BorderRadius.circular(32),
              child: const SizedBox.expand(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(4),
            child: _AppleTabs(
              items: widget.items,
              selectedIndex: widget.selectedIndex,
              onSelected: widget.onDestinationSelected,
            ),
          ),
        ],
      ),
    );
    return MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottom + 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSize(
                duration: EMotion.fast,
                curve: EMotion.standard,
                child: widget.hasPlayer
                    ? Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SizedBox(
                          height: 64,
                          child: MiniPlayer(
                            onTap: widget.onPlayerTap,
                            onDismiss: widget.onPlayerDismiss,
                            onExpandDragUpdate: widget.onPlayerExpandDragUpdate,
                            onExpandDragEnd: widget.onPlayerExpandDragEnd,
                          ),
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: tabs,
              ),
            ],
          ),
        ));
  }
}

class _AppleTabs extends StatefulWidget {
  const _AppleTabs({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  State<_AppleTabs> createState() => _AppleTabsState();
}

class _AppleTabsState extends State<_AppleTabs> {
  bool _held = false;
  Timer? _settle;
  double? _drag;

  double get _at => _drag ?? widget.selectedIndex.toDouble();

  void _press() {
    _settle?.cancel();
    setState(() => _held = true);
  }

  void _lift() {
    _settle = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _held = false);
    });
  }

  @override
  void dispose() {
    _settle?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.items.length;
    final active = _at.round();
    final calm = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(builder: (context, box) {
      final tab = box.maxWidth / n;

      void follow(Offset finger) {
        final next = (finger.dx / tab - 0.5).clamp(0.0, n - 1.0);
        if (next.round() != _at.round()) HapticFeedback.selectionClick();
        setState(() => _drag = next);
      }

      Widget row(Widget Function(int i) child) => Row(
          children: [for (var i = 0; i < n; i++) Expanded(child: child(i))]);
      final outlined = row((i) => _TabFace(widget.items[i], filled: false));
      final taps = row(
        (i) => Semantics(
          button: true,
          selected: i == active,
          label: widget.items[i].label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => widget.onSelected(i),
            child: const SizedBox.expand(),
          ),
        ),
      );

      return Listener(
        onPointerDown: (_) => _press(),
        onPointerUp: (_) => _lift(),
        onPointerCancel: (_) => _lift(),
        child: GestureDetector(
          onHorizontalDragStart: (d) => follow(d.localPosition),
          onHorizontalDragUpdate: (d) => follow(d.localPosition),
          onHorizontalDragCancel: () => setState(() => _drag = null),
          onHorizontalDragEnd: (_) {
            final target = _at.round();
            setState(() => _drag = null);
            if (target != widget.selectedIndex) widget.onSelected(target);
          },
          child: VelocitySpringBuilder(
            value: _at,
            active: _drag != null,
            springWhenActive: GlassSpring.interactive(),
            springWhenReleased:
                GlassSpring.snappy(duration: const Duration(milliseconds: 350)),
            builder: (context, at, velocity, _) => SpringBuilder(
              value: !calm && (_held || (at - _at).abs() > 0.05) ? 1.0 : 0.0,
              spring: GlassSpring.snappy(
                  duration: const Duration(milliseconds: 300)),
              builder: (context, swell, _) {
                final grow = 8 * swell.clamp(0.0, 1.2);
                final wobble = calm ? 0.0 : (velocity.abs() / 10).clamp(0, 1);
                final bubble = RRect.fromRectAndRadius(
                  Rect.fromCenter(
                    center: Offset((at + 0.5) * tab, box.maxHeight / 2),
                    width: (tab + grow * 2) * (1 - wobble * 0.4),
                    height: (box.maxHeight + grow * 2) * (1 + wobble * 0.24),
                  ),
                  Radius.circular(28 + grow),
                );
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _Bubble(shape: bubble, clear: swell.clamp(0.0, 1.0)),
                    ClipPath(
                      clipper: _BubbleClip(bubble, inside: false),
                      child: outlined,
                    ),
                    ClipPath(
                      clipper: _BubbleClip(bubble, inside: true),
                      child: row((i) => Transform.scale(
                            scale: 1 + 0.15 * swell.clamp(0.0, 1.0),
                            child: _TabFace(widget.items[i], filled: true),
                          )),
                    ),
                    taps,
                  ],
                );
              },
            ),
          ),
        ),
      );
    });
  }
}

class _BubbleClip extends CustomClipper<Path> {
  const _BubbleClip(this.bubble, {required this.inside});

  final RRect bubble;
  final bool inside;

  @override
  Path getClip(Size size) {
    final path = Path()..addRRect(bubble);
    if (inside) return path;
    return path
      ..fillType = PathFillType.evenOdd
      ..addRect((Offset.zero & size).expandToInclude(bubble.outerRect));
  }

  @override
  bool shouldReclip(_BubbleClip old) => old.bubble != bubble;
}

Color _bubbleFill(bool dark) =>
    Colors.black.withValues(alpha: dark ? 0.55 : 0.06);

class _Bubble extends StatelessWidget {
  const _Bubble({required this.shape, required this.clear});

  final RRect shape;
  final double clear;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.all(shape.tlRadius);
    return Positioned.fromRect(
      rect: shape.outerRect,
      child: DecoratedBox(
        key: const ValueKey('bubble'),
        decoration: BoxDecoration(
          color: Color.lerp(_bubbleFill(dark),
              Colors.white.withValues(alpha: dark ? 0.12 : 0.55), clear),
          borderRadius: radius,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Opacity(
            opacity: clear,
            child: CustomPaint(
              painter: GlassRimPainter(radius, dark),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabFace extends StatelessWidget {
  const _TabFace(this.item, {required this.filled});

  final NavItem item;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = filled ? scheme.primary : scheme.onSurface;
    final icon = _cupertinoFor(item.label, filled: filled);
    return ExcludeSemantics(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AppIcon(icon, size: 25, color: color),
          const SizedBox(height: 2),
          Text(
            item.label,
            style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w600, color: color),
          ),
        ],
      ),
    );
  }
}

class _BubbleNavBar extends StatelessWidget {
  const _BubbleNavBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            _BubbleNavItem(
              item: items[i],
              selected: i == selectedIndex,
              onTap: () => onSelected(i),
            ),
          ],
        ],
      ),
    );
  }
}

class _BubbleNavItem extends StatelessWidget {
  const _BubbleNavItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: _NavBubble(item: item, selected: selected, hovered: false),
    );
  }
}

class _NavBubble extends StatelessWidget {
  const _NavBubble({
    required this.item,
    required this.selected,
    required this.hovered,
  });

  final NavItem item;
  final bool selected;
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tint =
        selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;
    return AnimatedContainer(
      duration: EMotion.medium,
      curve: EMotion.emphasized,
      padding: EdgeInsets.symmetric(
        horizontal: selected ? 20 : 16,
        vertical: 15,
      ),
      decoration: BoxDecoration(
        color: selected
            ? scheme.secondaryContainer
            : (hovered
                ? scheme.onSurface.withValues(alpha: 0.08)
                : Colors.transparent),
        borderRadius: BorderRadius.circular(rXl),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(
            selected ? item.selectedIcon : item.icon,
            color: tint,
            size: selected ? 28 : 26,
          ),
          AnimatedSize(
            duration: EMotion.medium,
            curve: EMotion.emphasized,
            child: selected
                ? Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: Text(
                      item.label,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: tint,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class PlayerNavRail extends StatefulWidget {
  const PlayerNavRail({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  final List<NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  @override
  State<PlayerNavRail> createState() => _PlayerNavRailState();
}

class _PlayerNavRailState extends State<PlayerNavRail> {
  late bool _extended = isDesktop &&
      usesLiquidGlass(context) &&
      MediaQuery.sizeOf(context).width >= 1000;
  bool _focusInside = false;

  bool get _showExtended => _extended || _focusInside;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaceColor = Color.alphaBlend(
      scheme.primary.withValues(alpha: 0.04),
      scheme.surfaceContainerLow,
    );

    final rail = AnimatedContainer(
      duration: EMotion.medium,
      curve: EMotion.standard,
      width: _showExtended ? 210.0 : 64.0,
      decoration: BoxDecoration(
        color: usesLiquidGlass(context) ? Colors.transparent : surfaceColor,
      ),
      child: Focus(
        canRequestFocus: false,
        includeSemantics: false,
        onFocusChange: (focused) {
          if (focused == _focusInside) return;
          setState(() => _focusInside = focused);
        },
        child: SafeArea(
          right: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 44,
                        child: Center(
                          child: usesLiquidGlass(context)
                              ? Tooltip(
                                  message: _showExtended
                                      ? 'Collapse sidebar'
                                      : 'Expand sidebar',
                                  child: CupertinoButton(
                                    padding: const EdgeInsets.all(6),
                                    minimumSize: Size.zero,
                                    onPressed: () =>
                                        setState(() => _extended = !_extended),
                                    child: AppIcon(CupertinoIcons.sidebar_left,
                                        size: 18,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant),
                                  ),
                                )
                              : IconButton(
                                  icon: AppIcon(
                                    _showExtended
                                        ? Icons.menu_open_rounded
                                        : Icons.menu_rounded,
                                  ),
                                  tooltip: _showExtended
                                      ? 'Collapse sidebar'
                                      : 'Expand sidebar',
                                  onPressed: () =>
                                      setState(() => _extended = !_extended),
                                ),
                        ),
                      ),
                      Expanded(
                        child: ClipRect(
                          child: AnimatedOpacity(
                            duration: EMotion.fast,
                            opacity: _showExtended ? 1.0 : 0.0,
                            child: Padding(
                              padding:
                                  const EdgeInsets.only(left: 4, right: 12),
                              child: Text(
                                'Kashou',
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.clip,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                _buildSectionHeader(context, 'Discover'),
                for (var i = 0; i < widget.items.length; i++) ...[
                  if (i > 0) const SizedBox(height: 2),
                  _RailTile(
                    icon: widget.items[i].icon,
                    selectedIcon: widget.items[i].selectedIcon,
                    label: widget.items[i].label,
                    selected: i == widget.selectedIndex,
                    extended: _showExtended,
                    onTap: () => widget.onDestinationSelected(i),
                  ),
                ],
                const Spacer(),
                _buildSectionHeader(context, 'System'),
                _RailTile(
                  icon: Icons.download_outlined,
                  selectedIcon: Icons.download_rounded,
                  label: 'Downloads',
                  selected: false,
                  extended: _showExtended,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const DownloadsScreen(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 2),
                _RailTile(
                  icon: Icons.settings_outlined,
                  selectedIcon: Icons.settings_rounded,
                  label: 'Settings',
                  selected: false,
                  extended: _showExtended,
                  onTap: () => Navigator.pushNamed(context, '/settings'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!usesLiquidGlass(context)) return rail;
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(28);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.compose(
            outer: ui.ImageFilter.blur(sigmaX: 56, sigmaY: 56),
            inner: ui.ImageFilter.matrix((Matrix4.diagonal3Values(-1, 1, 1)
                  ..setTranslationRaw(_showExtended ? 468 : 176, 0, 0))
                .storage),
          ),
          child: ColoredBox(
            color: dark ? const Color(0xB81C1C1E) : const Color(0xC7F2F2F7),
            child: CustomPaint(
              painter: GlassRimPainter(radius, dark),
              child: SizedBox(height: double.infinity, child: rail),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AnimatedContainer(
      duration: EMotion.fast,
      curve: EMotion.standard,
      height: _showExtended ? 26 : 8,
      clipBehavior: Clip.hardEdge,
      decoration: const BoxDecoration(),
      alignment: Alignment.bottomLeft,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: AnimatedOpacity(
        duration: EMotion.fast,
        opacity: _showExtended ? 1.0 : 0.0,
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.clip,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
        ),
      ),
    );
  }
}

class _RailTile extends StatefulWidget {
  const _RailTile({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.extended,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final bool extended;
  final VoidCallback onTap;

  @override
  State<_RailTile> createState() => _RailTileState();
}

class _RailTileState extends State<_RailTile> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final glass = usesLiquidGlass(context);
    final fg = glass
        ? (widget.selected ? scheme.primary : scheme.onSurface)
        : widget.selected
            ? scheme.onPrimaryContainer
            : scheme.onSurfaceVariant;
    final bg = widget.selected
        ? (glass
            ? _bubbleFill(theme.brightness == Brightness.dark)
            : scheme.primaryContainer)
        : (_focused
            ? scheme.primary.withValues(alpha: 0.16)
            : (_hovered
                ? scheme.onSurface.withValues(alpha: glass ? 0.05 : 0.08)
                : Colors.transparent));

    final content = AnimatedContainer(
      duration: EMotion.fast,
      curve: EMotion.standard,
      height: isDesktop ? (glass ? 36 : 42) : 48,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(glass ? 18 : 21),
        border: Border.all(
          color: _focused ? scheme.primary : Colors.transparent,
          width: 2,
        ),
      ),
      child: Row(
        children: [
          // 44 tile minus the focus ring
          SizedBox(
            width: 40,
            child: Center(
              child: AppIcon(
                glass
                    ? _cupertinoFor(widget.label, filled: widget.selected)
                    : widget.selected
                        ? widget.selectedIcon
                        : widget.icon,
                color: fg,
                size: glass ? 18 : (widget.selected ? 22 : 20),
              ),
            ),
          ),
          Expanded(
            child: ClipRect(
              child: AnimatedOpacity(
                duration: EMotion.fast,
                opacity: widget.extended ? 1.0 : 0.0,
                child: Padding(
                  padding: const EdgeInsets.only(left: 2, right: 12),
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.clip,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontSize: glass ? 13.5 : 14,
                      color: glass
                          ? fg
                          : widget.selected
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                      fontWeight:
                          widget.selected ? FontWeight.w600 : FontWeight.w500,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    Widget row = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: content,
    );

    // the tooltip rides inside so the focus node survives the rail widening
    if (!widget.extended) {
      row = Tooltip(
        message: widget.label,
        waitDuration: const Duration(milliseconds: 300),
        child: row,
      );
    }

    final clickable = FocusableActionDetector(
      onShowFocusHighlight: (f) => setState(() => _focused = f && !isTv),
      mouseCursor: SystemMouseCursors.click,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onTap(),
        ),
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: row,
      ),
    );
    return clickable;
  }
}

class PlayerDockBar extends StatelessWidget {
  const PlayerDockBar({
    super.key,
    required this.hasPlayer,
    required this.onPlayerTap,
    required this.onPlayerDismiss,
  });

  final bool hasPlayer;
  final VoidCallback onPlayerTap;
  final VoidCallback onPlayerDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ClipRect(
      child: AnimatedAlign(
        alignment: Alignment.bottomCenter,
        heightFactor: hasPlayer ? 1.0 : 0.0,
        duration: EMotion.fast,
        curve: EMotion.standard,
        child: usesLiquidGlass(context)
            ? Padding(
                padding: EdgeInsets.fromLTRB(
                    16, 4, 16, 14 + MediaQuery.viewPaddingOf(context).bottom),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: GlassSurface(
                      borderRadius: BorderRadius.circular(22),
                      shadow: true,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: MiniPlayer(
                          embedded: true,
                          onTap: onPlayerTap,
                          onDismiss: onPlayerDismiss,
                        ),
                      ),
                    ),
                  ),
                ),
              )
            : Container(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  border: Border(
                    top: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.3),
                    ),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: MiniPlayer(
                    embedded: true,
                    onTap: onPlayerTap,
                    onDismiss: onPlayerDismiss,
                  ),
                ),
              ),
      ),
    );
  }
}

IconData _cupertinoFor(String label, {bool filled = false}) => switch (label) {
      'Stream' => filled ? CupertinoIcons.compass_fill : CupertinoIcons.compass,
      'Local' => filled ? CupertinoIcons.folder_fill : CupertinoIcons.folder,
      'Library' =>
        filled ? CupertinoIcons.music_albums_fill : CupertinoIcons.music_albums,
      'Downloads' => CupertinoIcons.arrow_down_circle,
      'Settings' => CupertinoIcons.gear,
      _ => CupertinoIcons.circle,
    };
