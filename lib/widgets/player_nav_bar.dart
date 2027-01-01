import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' show CupertinoButton, CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassSpring, SpringBuilder, VelocitySpringBuilder;

import '../providers/library_provider.dart';
import '../screens/downloads_screen.dart';
import '../screens/track_list_page.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../utils/platform.dart';
import 'glass_surface.dart';
import 'dock_player.dart';
import 'mini_player.dart';
import 'dpad_focus.dart';
import 'square_art.dart';
import 'app_icon.dart';

// 64 bar plus 8 padding each side then the 64 player
double contentBottomInset(BuildContext context, {required bool playing}) {
  if (isTv) return 24;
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
        child: BackdropGroup(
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
        )));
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

final double railWidth = titleStrip > 0 ? 88 : 64;

class PlayerNavRail extends StatefulWidget {
  const PlayerNavRail({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.onSearch,
    this.focusNode,
  });

  final List<NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback? onSearch;
  final FocusNode? focusNode;

  @override
  State<PlayerNavRail> createState() => _PlayerNavRailState();
}

class _PlayerNavRailState extends State<PlayerNavRail> {
  late bool _extended = isDesktop &&
      usesLiquidGlass(context) &&
      MediaQuery.sizeOf(context).width >= 1000;
  bool _focusInside = false;

  bool get _showExtended => _extended || _focusInside;

  List<Widget> get _pages => [
        for (final (i, item) in widget.items.indexed)
          _RailTile(
            icon: item.icon,
            selectedIcon: item.selectedIcon,
            label: item.label,
            selected: i == widget.selectedIndex,
            extended: _showExtended,
            onTap: () => widget.onDestinationSelected(i),
          ),
      ];

  List<Widget> get _system => [
        _RailTile(
          icon: Icons.download_outlined,
          selectedIcon: Icons.download_rounded,
          label: 'Downloads',
          selected: false,
          extended: _showExtended,
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const DownloadsScreen())),
        ),
        _RailTile(
          icon: Icons.settings_outlined,
          selectedIcon: Icons.settings_rounded,
          label: 'Settings',
          selected: false,
          extended: _showExtended,
          onTap: () => Navigator.pushNamed(context, '/settings'),
        ),
      ];

  Widget _toggle(bool glass, ColorScheme scheme) => SizedBox(
        height: glass ? 36 : 48,
        width: 44,
        child: Center(
          child: glass
              ? Tooltip(
                  message:
                      _showExtended ? 'Collapse sidebar' : 'Expand sidebar',
                  child: CupertinoButton(
                    padding: const EdgeInsets.all(6),
                    minimumSize: Size.zero,
                    onPressed: () => setState(() => _extended = !_extended),
                    child: AppIcon(CupertinoIcons.sidebar_left,
                        size: 18, color: scheme.onSurfaceVariant),
                  ),
                )
              : IconButton(
                  icon: AppIcon(
                    _showExtended
                        ? Icons.menu_open_rounded
                        : Icons.menu_rounded,
                  ),
                  tooltip:
                      _showExtended ? 'Collapse sidebar' : 'Expand sidebar',
                  onPressed: () => setState(() => _extended = !_extended),
                ),
        ),
      );

  Widget _playlists(BuildContext context) {
    final lists = context.watch<LibraryProvider?>()?.playlists ?? const [];
    if (lists.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(context, 'Playlists'),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: 8),
            itemCount: lists.length,
            separatorBuilder: (_, __) => const SizedBox(height: 2),
            itemBuilder: (context, i) => _RailTile(
              icon: Icons.queue_music_rounded,
              selectedIcon: Icons.queue_music_rounded,
              cover: lists[i].coverImage ?? lists[i].tracks.firstOrNull?.artUrl,
              playlist: true,
              label: lists[i].name,
              selected: false,
              extended: _showExtended,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => TrackListPage(
                  title: lists[i].name,
                  tracks: lists[i].tracks,
                  cover: lists[i].coverImage,
                  playlistId: lists[i].id,
                ),
              )),
            ),
          ),
        ),
      ],
    );
  }

  void _onFocus(bool focused) {
    setState(() => _focusInside = focused);
    if (!focused || !isTv) return;
    widget.focusNode?.traversalDescendants
        .elementAt(widget.selectedIndex + 1)
        .requestFocus();
  }

  Widget _focusWatch(Widget child) => Focus(
        focusNode: widget.focusNode,
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onFocusChange: _onFocus,
        child: child,
      );

  Widget _buildTv(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return AnimatedContainer(
      duration: EMotion.medium,
      curve: EMotion.standard,
      width: _focusInside ? 340 : 96,
      padding: EdgeInsets.fromLTRB(38, 27, _focusInside ? 100 : 10, 27),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          stops: const [0, 0.72, 1],
          colors: _focusInside
              ? [surface, surface.withValues(alpha: 0.97), surface.withAlpha(0)]
              : List.filled(3, surface.withAlpha(0)),
        ),
      ),
      child: _focusWatch(
        Column(
          spacing: 6,
          children: [
            _RailTile(
              icon: Icons.search_rounded,
              selectedIcon: Icons.search_rounded,
              label: 'Search',
              selected: false,
              extended: _showExtended,
              onTap: widget.onSearch ?? () {},
            ),
            ..._pages,
            const Spacer(),
            ..._system,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isTv) return _buildTv(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaceColor = Color.alphaBlend(
      scheme.primary.withValues(alpha: 0.04),
      scheme.surfaceContainerLow,
    );

    final glass = usesLiquidGlass(context);
    final strip = isDesktop && titleStrip > 0;
    final width = _showExtended ? 210.0 : railWidth;
    final rail = AnimatedContainer(
      duration: EMotion.medium,
      curve: EMotion.standard,
      width: width,
      decoration: BoxDecoration(
        color: usesLiquidGlass(context) ? Colors.transparent : surfaceColor,
      ),
      child: _focusWatch(
        SafeArea(
          top: !strip,
          right: false,
          child: AnimatedPadding(
            duration: EMotion.medium,
            curve: EMotion.standard,
            padding: EdgeInsets.fromLTRB(
                _showExtended ? 10 : (railWidth - 44) / 2,
                strip ? 0 : 12,
                _showExtended ? 10 : (railWidth - 44) / 2,
                12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (strip)
                  Container(
                    height: titleStrip - (glass ? 16 : 0),
                    margin: const EdgeInsets.only(bottom: 4),
                    alignment: Alignment.centerRight,
                    child: _showExtended ? _toggle(glass, scheme) : null,
                  ),
                if (!strip || !_showExtended) _toggle(glass, scheme),
                const SizedBox(height: 4),
                _buildSectionHeader(context, 'Discover'),
                Column(spacing: 2, children: _pages),
                const SizedBox(height: 8),
                Expanded(child: _playlists(context)),
                _buildSectionHeader(context, 'System'),
                Column(spacing: 2, children: _system),
              ],
            ),
          ),
        ),
      ),
    );
    if (!usesLiquidGlass(context)) return rail;
    final dark = theme.brightness == Brightness.dark;
    final gap = isDesktop ? 8.0 : 12.0;
    final radius = BorderRadius.circular(isDesktop ? 18 : 28);
    return Padding(
      padding: EdgeInsets.all(gap),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.compose(
            outer: ui.ImageFilter.blur(sigmaX: 56, sigmaY: 56),
            inner: ui.ImageFilter.matrix((Matrix4.diagonal3Values(-1, 1, 1)
                  ..setTranslationRaw(2 * (width + 2 * gap), 0, 0))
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
    this.playlist = false,
    this.cover,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final bool extended;
  final VoidCallback onTap;
  final bool playlist;
  final String? cover;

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
    final lit = _focused && isTv;
    final fg = lit
        ? scheme.surface
        : glass
            ? (widget.selected ? scheme.primary : scheme.onSurface)
            : widget.selected
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant;
    final bg = lit
        ? scheme.onSurface
        : widget.selected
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
        borderRadius: BorderRadius.circular(isTv ? 24 : (glass ? 18 : 21)),
        border: Border.all(
          color: _focused && !isTv ? scheme.primary : Colors.transparent,
          width: 2,
        ),
      ),
      child: Row(
        children: [
          // 44 tile minus the focus ring
          SizedBox(
            width: isTv ? 44 : 40,
            child: Center(
              child: widget.cover != null
                  ? SquareArt(url: widget.cover, size: 24, radius: 6)
                  : AppIcon(
                      glass && !widget.playlist
                          ? _cupertinoFor(widget.label, filled: widget.selected)
                          : widget.selected
                              ? widget.selectedIcon
                              : widget.icon,
                      color: fg,
                      size: isTv
                          ? 24
                          : (glass ? 18 : (widget.selected ? 22 : 20)),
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
                      fontSize: isTv ? 16 : (glass ? 13.5 : 14),
                      color: glass || lit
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
    if (!widget.extended && !isTv) {
      row = Tooltip(
        message: widget.label,
        waitDuration: const Duration(milliseconds: 300),
        child: row,
      );
    }

    final clickable = FocusableActionDetector(
      onShowFocusHighlight: (f) => setState(() => _focused = f),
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
    return OwnFocusLook(child: clickable);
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
  final void Function({bool lyrics}) onPlayerTap;
  final VoidCallback onPlayerDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final mini = isDesktop
        ? DockPlayer(onOpen: onPlayerTap, onClose: onPlayerDismiss)
        : MiniPlayer(
            embedded: true,
            onTap: onPlayerTap,
            onDismiss: onPlayerDismiss,
          );
    return ClipRect(
      child: AnimatedAlign(
        alignment: Alignment.bottomCenter,
        heightFactor: hasPlayer ? 1.0 : 0.0,
        duration: EMotion.fast,
        curve: EMotion.standard,
        child: usesLiquidGlass(context)
            ? Padding(
                padding: isTv
                    ? EdgeInsets.zero
                    : EdgeInsets.fromLTRB(16, 4, 16,
                        14 + MediaQuery.viewPaddingOf(context).bottom),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1040),
                    child: GlassSurface(
                      borderRadius: BorderRadius.circular(22),
                      shadow: true,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: mini,
                      ),
                    ),
                  ),
                ),
              )
            : isTv
                ? Material(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(rLg),
                    clipBehavior: Clip.antiAlias,
                    child: mini,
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
                      child: mini,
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
      'Search' => CupertinoIcons.search,
      'Downloads' => CupertinoIcons.arrow_down_circle,
      'Settings' => CupertinoIcons.gear,
      _ => CupertinoIcons.circle,
    };
