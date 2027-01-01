import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:material_new_shapes/material_new_shapes.dart';

import '../theme/radii.dart';
import '../utils/platform.dart';
import 'morph_shape.dart';
import '../theme/app_theme.dart';
import 'now_playing_bars.dart';
import 'quality_tag.dart';
import 'scrolling_text.dart';
import 'app_icon.dart';
import 'tv_spot.dart';
import 'dpad_focus.dart';

class StreamSongRow extends StatelessWidget {
  const StreamSongRow({
    super.key,
    required this.artwork,
    required this.title,
    required this.subtitle,
    required this.isCurrent,
    required this.playing,
    required this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.slot = -1,
    this.count = 1,
  });

  final Widget artwork;
  final String title;
  final String subtitle;
  final bool isCurrent;
  final bool playing;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final ValueChanged<Offset>? onSecondaryTap;
  final int slot;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final spot = (art: artwork, title: title, subtitle: subtitle);
    if (usesLiquidGlass(context)) {
      return SpotFocus(
        spot: spot,
        child: GlassSongRow(
          leading: MorphArt(
              art: artwork, current: isCurrent, playing: playing, size: 48),
          title: title,
          subtitle: subtitle,
          current: isCurrent,
          onTap: onTap,
          onMore: onLongPress,
          onMoreAt: onSecondaryTap,
        ),
      );
    }
    final radius = isDesktop
        ? BorderRadius.circular(10)
        : groupedRadius(slot, count, lifted: isCurrent);

    return SpotFocus(
      spot: spot,
      child: DpadMenu(
        onMenu: onLongPress,
        child: Material(
          color: isCurrent
              ? scheme.secondaryContainer
              : (isDesktop ? Colors.transparent : scheme.surfaceContainerLow),
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: radius,
            hoverColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
            onTap: onTap,
            onLongPress: onLongPress,
            onSecondaryTapUp: onSecondaryTap == null
                ? null
                : (d) => onSecondaryTap!(d.globalPosition),
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: 8, vertical: isDesktop ? 4 : 6),
              child: Row(
                children: [
                  MorphArt(art: artwork, current: isCurrent, playing: playing),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ScrollingText(
                          text: title,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontSize: isDesktop ? 14.5 : 15,
                            height: 1.25,
                            color:
                                isCurrent ? scheme.onSecondaryContainer : null,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontSize: isTv ? 14 : (isDesktop ? 12.5 : 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  ExcludeFocus(
                    excluding: isTv,
                    child: Tooltip(
                      message: playing ? 'Pause' : 'Play',
                      child: MorphShape(
                        from: MaterialShapes.circle,
                        to: MaterialShapes.cookie9Sided,
                        morphed: playing,
                        spin: playing,
                        size: isDesktop ? 34 : 40,
                        color: isCurrent
                            ? scheme.primary
                            : scheme.secondaryContainer,
                        onTap: onTap,
                        child: AnimatedSwitcher(
                          duration: EMotion.medium,
                          transitionBuilder: (child, anim) => ScaleTransition(
                            scale:
                                Tween<double>(begin: 0.6, end: 1).animate(anim),
                            child: FadeTransition(opacity: anim, child: child),
                          ),
                          child: AppIcon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            key: ValueKey(playing),
                            color: isCurrent
                                ? scheme.onPrimary
                                : scheme.onSecondaryContainer,
                            size: isDesktop ? 18 : 21,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MorphArt extends StatelessWidget {
  const MorphArt({
    super.key,
    required this.art,
    required this.current,
    required this.playing,
    this.size = 52,
  });

  final Widget art;
  final bool current;
  final bool playing;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = SizedBox.square(
      dimension: size,
      child: Stack(
        children: [
          Positioned.fill(child: art),
          Positioned.fill(
            child: AnimatedOpacity(
              opacity: playing ? 1 : 0,
              duration: EMotion.medium,
              child: ColoredBox(
                color: scheme.primary.withValues(alpha: 0.55),
                child: Center(
                  child: NowPlayingBars(
                      playing: playing, color: Colors.white, size: 18),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (usesLiquidGlass(context)) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: content,
      );
    }
    return MorphShape(
      from: MaterialShapes.square,
      to: MaterialShapes.cookie9Sided,
      morphed: current,
      size: size,
      child: content,
    );
  }
}

class GlassSongRow extends StatefulWidget {
  const GlassSongRow({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.current = false,
    this.tag,
    this.index,
    this.cells = const [],
    this.onMore,
    this.onMoreAt,
  });

  final ValueChanged<Offset>? onMoreAt;
  final Widget leading;
  final String title;
  final String subtitle;
  final String? tag;
  final int? index;
  final List<Widget> cells;
  final bool current;
  final VoidCallback onTap;
  final VoidCallback? onMore;

  @override
  State<GlassSongRow> createState() => _GlassSongRowState();
}

class _GlassSongRowState extends State<GlassSongRow> {
  bool _down = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: (h) => setState(() => _hovered = h),
      actions: {
        ActivateIntent:
            CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap()),
        if (widget.onMore != null)
          MenuIntent:
              CallbackAction<MenuIntent>(onInvoke: (_) => widget.onMore!()),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        onLongPress: widget.onMore,
        onSecondaryTapUp: widget.onMore == null
            ? null
            : (d) => widget.onMoreAt != null
                ? widget.onMoreAt!(d.globalPosition)
                : widget.onMore!(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          decoration: BoxDecoration(
            color: scheme.onSurface
                .withValues(alpha: _down ? 0.1 : (_hovered ? 0.06 : 0)),
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.only(left: 4),
          child: Row(
            children: [
              if (widget.index != null)
                SizedBox(
                  width: 28,
                  child: Text('${widget.index}',
                      textAlign: TextAlign.center,
                      style: text.labelMedium
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                ),
              widget.leading,
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  height: widget.cells.isEmpty ? 64 : 54,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: scheme.outlineVariant.withValues(alpha: 0.35),
                        width: 0.5,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Flexible(
                                  child: Text(widget.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.bodyLarge?.copyWith(
                                          fontSize: glassTitleSize,
                                          color: widget.current
                                              ? scheme.primary
                                              : scheme.onSurface))),
                              if (widget.tag case final tag?) QualityTag(tag)
                            ]),
                            if (widget.cells.isEmpty) ...[
                              const SizedBox(height: 2),
                              Text(widget.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.bodyMedium?.copyWith(
                                      fontSize: glassSubtitleSize,
                                      color: scheme.onSurfaceVariant)),
                            ],
                          ],
                        ),
                      ),
                      ...widget.cells,
                      if (widget.onMore != null && !isTv)
                        Builder(
                          builder: (b) => CupertinoButton(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(40, 44),
                            onPressed: () {
                              final box = b.findRenderObject() as RenderBox?;
                              if (widget.onMoreAt != null && box != null) {
                                widget.onMoreAt!(box.localToGlobal(
                                    box.size.bottomRight(Offset.zero)));
                              } else {
                                widget.onMore!();
                              }
                            },
                            child: AppIcon(CupertinoIcons.ellipsis,
                                size: 20, color: scheme.onSurfaceVariant),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
