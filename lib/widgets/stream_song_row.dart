import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:material_new_shapes/material_new_shapes.dart';

import '../theme/radii.dart';
import '../utils/platform.dart';
import 'morph_shape.dart';
import '../theme/app_theme.dart';
import 'now_playing_bars.dart';
import 'scrolling_text.dart';
import 'app_icon.dart';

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
  final VoidCallback? onSecondaryTap;
  final int slot;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (usesLiquidGlass(context)) {
      return GlassSongRow(
        leading: MorphArt(
            art: artwork, current: isCurrent, playing: playing, size: 48),
        title: title,
        subtitle: subtitle,
        current: isCurrent,
        onTap: onTap,
        onMore: onLongPress ?? onSecondaryTap,
      );
    }
    const outer = Radius.circular(rMd);
    const inner = Radius.circular(rSm);
    final radius = isDesktop
        ? BorderRadius.circular(10)
        : (slot < 0
            ? const BorderRadius.all(inner)
            : slot == 0
                ? const BorderRadius.vertical(top: outer, bottom: inner)
                : slot == count - 1
                    ? const BorderRadius.vertical(top: inner, bottom: outer)
                    : const BorderRadius.all(inner));

    return Material(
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
        onSecondaryTap: onSecondaryTap,
        child: Padding(
          padding:
              EdgeInsets.symmetric(horizontal: 8, vertical: isDesktop ? 4 : 6),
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
                        color: isCurrent ? scheme.onSecondaryContainer : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontSize: isDesktop ? 12.5 : 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Tooltip(
                message: playing ? 'Pause' : 'Play',
                child: MorphShape(
                  from: MaterialShapes.circle,
                  to: MaterialShapes.cookie9Sided,
                  morphed: playing,
                  spin: playing,
                  size: isDesktop ? 34 : 40,
                  color: isCurrent ? scheme.primary : scheme.secondaryContainer,
                  onTap: onTap,
                  child: AnimatedSwitcher(
                    duration: EMotion.medium,
                    transitionBuilder: (child, anim) => ScaleTransition(
                      scale: Tween<double>(begin: 0.6, end: 1).animate(anim),
                      child: FadeTransition(opacity: anim, child: child),
                    ),
                    child: AppIcon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      key: ValueKey(playing),
                      color: isCurrent
                          ? scheme.onPrimary
                          : scheme.onSecondaryContainer,
                      size: isDesktop ? 18 : 21,
                    ),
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
                child: const Center(
                  child: NowPlayingBars(color: Colors.white, size: 18),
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
    this.onMore,
    this.onMoreAt,
  });

  final ValueChanged<Offset>? onMoreAt;
  final Widget leading;
  final String title;
  final String subtitle;
  final bool current;
  final VoidCallback onTap;
  final VoidCallback? onMore;

  @override
  State<GlassSongRow> createState() => _GlassSongRowState();
}

class _GlassSongRowState extends State<GlassSongRow> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      onLongPress: widget.onMore,
      onSecondaryTap: widget.onMore,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        color: _down
            ? scheme.onSurface.withValues(alpha: 0.08)
            : Colors.transparent,
        padding: const EdgeInsets.only(left: 4),
        child: Row(
          children: [
            widget.leading,
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                height: 64,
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
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodyLarge?.copyWith(
                                  fontSize: glassTitleSize,
                                  color: widget.current
                                      ? scheme.primary
                                      : scheme.onSurface)),
                          const SizedBox(height: 2),
                          Text(widget.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodyMedium?.copyWith(
                                  fontSize: glassSubtitleSize,
                                  color: scheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    if (widget.onMore != null)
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
    );
  }
}
