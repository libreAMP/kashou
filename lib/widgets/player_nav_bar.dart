import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../screens/downloads_screen.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import 'glass_surface.dart';
import 'mini_player.dart';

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
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return GlassTabBar.bottom(
      tabs: [
        for (final item in widget.items)
          GlassTab(
            label: item.label,
            icon: Icon(switch (item.label) {
              'Stream' => CupertinoIcons.compass,
              'Local' => CupertinoIcons.folder,
              _ => CupertinoIcons.music_albums,
            }),
            activeIcon: Icon(switch (item.label) {
              'Stream' => CupertinoIcons.compass_fill,
              'Local' => CupertinoIcons.folder_fill,
              _ => CupertinoIcons.music_albums_fill,
            }),
          ),
      ],
      selectedIndex: widget.selectedIndex,
      onTabSelected: widget.onDestinationSelected,
      bottomAccessory: widget.hasPlayer
          ? MiniPlayer(
              onTap: widget.onPlayerTap,
              onDismiss: widget.onPlayerDismiss,
              onExpandDragUpdate: widget.onPlayerExpandDragUpdate,
              onExpandDragEnd: widget.onPlayerExpandDragEnd,
            )
          : null,
      bottomAccessoryEnabled: widget.hasPlayer,
      bottomAccessoryHeight: widget.hasPlayer ? 76 : null,
      selectedIconColor: scheme.primary,
      unselectedIconColor: scheme.onSurfaceVariant,
      iconSize: 25,
      labelFontSize: 11,
      settings: LiquidGlassSettings(
        glassColor: dark ? const Color(0xAA1C1C1E) : const Color(0xAAF2F2F7),
        thickness: 30,
        blur: 2,
        chromaticAberration: 0.01,
        lightAngle: GlassDefaults.lightAngle,
        lightIntensity: 0.2,
        ambientStrength: 0,
        refractiveIndex: 1.2,
        fresnelStrength: 0,
        saturation: 1.2,
        specularSharpness: GlassSpecularSharpness.medium,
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
          Icon(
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
  bool _extended = false;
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
      width: _showExtended ? 220.0 : 76.0,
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
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 52,
                        child: Center(
                          child: IconButton(
                            icon: Icon(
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
                _buildSectionHeader(context, 'DISCOVER'),
                for (var i = 0; i < widget.items.length; i++) ...[
                  if (i > 0) const SizedBox(height: 4),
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
                _buildSectionHeader(context, 'SYSTEM'),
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
                const SizedBox(height: 4),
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
    return Padding(
      padding: const EdgeInsets.all(12),
      child: SizedBox(
        height: double.infinity,
        child: GlassSurface(
          borderRadius: BorderRadius.circular(28),
          shadow: true,
          child: rail,
        ),
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      height: 28,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: AnimatedOpacity(
        duration: EMotion.fast,
        opacity: _showExtended ? 1.0 : 0.0,
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.clip,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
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
    final fg =
        widget.selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;
    final bg = widget.selected
        ? scheme.primaryContainer
        : (_focused
            ? scheme.primary.withValues(alpha: 0.16)
            : (_hovered
                ? scheme.onSurface.withValues(alpha: 0.08)
                : Colors.transparent));

    final content = AnimatedContainer(
      duration: EMotion.fast,
      curve: EMotion.standard,
      height: 48,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: _focused ? scheme.primary : Colors.transparent,
          width: 2,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: Center(
              child: Icon(
                widget.selected ? widget.selectedIcon : widget.icon,
                color: fg,
                size: widget.selected ? 24 : 22,
              ),
            ),
          ),
          Expanded(
            child: ClipRect(
              child: AnimatedOpacity(
                duration: EMotion.fast,
                opacity: widget.extended ? 1.0 : 0.0,
                child: Padding(
                  padding: const EdgeInsets.only(left: 4, right: 16),
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.clip,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: widget.selected
                          ? scheme.onSurface
                          : scheme.onSurfaceVariant,
                      fontWeight:
                          widget.selected ? FontWeight.w700 : FontWeight.w500,
                      letterSpacing: widget.selected ? 0.2 : 0.1,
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
            ? GlassSurface(
                borderRadius: BorderRadius.zero,
                child: MiniPlayer(
                  embedded: true,
                  onTap: onPlayerTap,
                  onDismiss: onPlayerDismiss,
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
                child: MiniPlayer(
                  embedded: true,
                  onTap: onPlayerTap,
                  onDismiss: onPlayerDismiss,
                ),
              ),
      ),
    );
  }
}
