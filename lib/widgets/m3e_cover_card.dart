import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:material_new_shapes/material_new_shapes.dart';

import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../utils/platform.dart';
import 'morph_shape.dart';
import 'now_playing_bars.dart';
import 'app_icon.dart';
import 'dpad_focus.dart';
import 'tv_spot.dart';
import 'round_glass_button.dart';

class M3ECoverCard extends StatefulWidget {
  const M3ECoverCard({
    super.key,
    required this.art,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.onPlay,
    this.playing = false,
    this.width,
    this.radius = rLg,
    this.onLongPress,
    this.onSecondaryTap,
  });

  final Widget art;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final VoidCallback? onPlay;
  final bool playing;
  final double? width;
  final double radius;
  final VoidCallback? onLongPress;
  final ValueChanged<Offset>? onSecondaryTap;

  @override
  State<M3ECoverCard> createState() => _M3ECoverCardState();
}

class _M3ECoverCardState extends State<M3ECoverCard> {
  bool _hovered = false;
  bool _focused = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lifted = _hovered || _focused;
    // touch has no hover so the action stays out
    final showAction = widget.onPlay != null &&
        !isTv &&
        (!isDesktop || lifted || widget.playing);
    final radius = usesLiquidGlass(context)
        ? BorderRadius.circular(16)
        : BorderRadius.circular(
            _down ? 16 : (lifted ? 40 : widget.radius),
          );

    return OwnFocusLook(
      child: SpotFocus(
        spot: (art: widget.art, title: widget.title, subtitle: widget.subtitle),
        child: FocusableActionDetector(
          onShowFocusHighlight: (f) => setState(() => _focused = f),
          mouseCursor: SystemMouseCursors.click,
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) => widget.onTap(),
            ),
            if (widget.onLongPress != null)
              MenuIntent: CallbackAction<MenuIntent>(
                onInvoke: (_) => widget.onLongPress!(),
              ),
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              onLongPress: widget.onLongPress,
              onSecondaryTapUp: widget.onSecondaryTap == null
                  ? null
                  : (d) => widget.onSecondaryTap!(d.globalPosition),
              child: Listener(
                onPointerDown: (_) => setState(() => _down = true),
                onPointerUp: (_) => setState(() => _down = false),
                onPointerCancel: (_) => setState(() => _down = false),
                child: AnimatedScale(
                  scale: _down
                      ? 0.975
                      : (_focused && isTv ? 1.1 : (lifted ? 1.012 : 1)),
                  duration: const Duration(milliseconds: 180),
                  curve: _down ? Curves.easeOut : Curves.easeOutBack,
                  child: SizedBox(
                    width: widget.width,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final compact = constraints.maxWidth < 140;
                        final actionSize = compact ? 32.0 : 38.0;
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AspectRatio(
                                aspectRatio: 1,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Positioned.fill(
                                      child: AnimatedSlide(
                                        offset: lifted
                                            ? const Offset(0, -0.012)
                                            : Offset.zero,
                                        duration:
                                            const Duration(milliseconds: 180),
                                        curve: Curves.easeOutCubic,
                                        child: AnimatedContainer(
                                          duration:
                                              const Duration(milliseconds: 180),
                                          curve: Curves.easeOutCubic,
                                          clipBehavior: Clip.antiAlias,
                                          decoration: BoxDecoration(
                                            borderRadius: radius,
                                            boxShadow: [
                                              if (_focused && isTv)
                                                BoxShadow(
                                                  color: scheme.primary
                                                      .withValues(alpha: 0.45),
                                                  blurRadius: 28,
                                                ),
                                            ],
                                          ),
                                          foregroundDecoration: BoxDecoration(
                                            borderRadius: radius,
                                            border: Border.all(
                                              color: widget.playing || _focused
                                                  ? scheme.primary
                                                  : scheme.outlineVariant
                                                      .withValues(alpha: 0.24),
                                              width: widget.playing
                                                  ? 3
                                                  : (_focused
                                                      ? (isTv ? 3 : 2)
                                                      : 1),
                                            ),
                                          ),
                                          child: widget.art,
                                        ),
                                      ),
                                    ),
                                    if (showAction)
                                      Positioned(
                                        right: compact ? 6 : 8,
                                        bottom: compact ? 6 : 8,
                                        child: _PlayAction(
                                          size: actionSize,
                                          playing: widget.playing,
                                          onTap: widget.onPlay!,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontSize: isTv
                                      ? 16
                                      : (compact
                                          ? 13.5
                                          : (isDesktop ? 15 : 14)),
                                  height: 1.3,
                                  color: widget.playing
                                      ? scheme.primary
                                      : scheme.onSurface,
                                ),
                              ),
                              if (widget.subtitle != null &&
                                  widget.subtitle!.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  widget.subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: isTv
                                        ? 14
                                        : (compact
                                            ? 11.5
                                            : (isDesktop ? 12.5 : 12)),
                                    height: 1.3,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayAction extends StatelessWidget {
  const _PlayAction({
    required this.playing,
    required this.onTap,
    required this.size,
  });

  final bool playing;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (usesLiquidGlass(context)) {
      return RoundGlassButton(
        icon: AppIcon(
          playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
        ),
        semanticLabel: playing ? 'Pause' : 'Play',
        size: size + 6,
        iconSize: size * 0.55,
        blur: 0,
        onPressed: onTap,
      );
    }
    return Tooltip(
      message: playing ? 'Pause' : 'Play',
      child: MorphShape(
        from: MaterialShapes.cookie4Sided,
        to: MaterialShapes.cookie9Sided,
        morphed: playing,
        spin: playing,
        size: size + 6,
        color: scheme.primary,
        onTap: onTap,
        child: playing
            ? NowPlayingBars(color: scheme.onPrimary, size: size * 0.42)
            : AppIcon(
                Icons.play_arrow_rounded,
                size: size * 0.63,
                color: scheme.onPrimary,
              ),
      ),
    );
  }
}
