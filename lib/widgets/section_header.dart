import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:material_new_shapes/material_new_shapes.dart';

import '../theme/app_theme.dart';
import '../utils/platform.dart';

import '../theme/radii.dart';
import 'app_icon.dart';
import 'app_search_field.dart';
import 'morph_shape.dart';

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800, letterSpacing: -0.6),
              ),
              if (subtitle != null)
                Text(subtitle!,
                    style: text.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ],
    );
  }
}

class TitleBar extends StatefulWidget {
  const TitleBar({
    super.key,
    required this.title,
    required this.field,
    this.actions = const [],
  });

  final String title;
  final Widget field;
  final List<Widget> actions;

  @override
  State<TitleBar> createState() => _TitleBarState();
}

class _TitleBarState extends State<TitleBar> {
  final _field = FocusNode(canRequestFocus: false, skipTraversal: true);
  bool _typing = false;

  @override
  void initState() {
    super.initState();
    searchAsked.addListener(_focusField);
  }

  @override
  void dispose() {
    searchAsked.removeListener(_focusField);
    _field.dispose();
    super.dispose();
  }

  void _focusField() {
    if (!Visibility.of(context)) return;
    final node = _field.traversalDescendants.first..requestFocus();
    FocusTraversalGroup.of(context).invalidateScopeData(node.nearestScope!);
    Actions.maybeInvoke(node.context!, const ActivateIntent());
  }

  @override
  Widget build(BuildContext context) {
    final room = MediaQuery.sizeOf(context).width * 0.4;
    final inline = isDesktop && titleStrip > 0;
    return Container(
      height: inline ? titleStrip : null,
      margin: EdgeInsets.only(bottom: inline ? 8 : 0),
      padding: inline
          ? const EdgeInsets.symmetric(horizontal: 20)
          : const EdgeInsets.fromLTRB(20, 14, 20, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          const SizedBox(width: 16),
          Focus(
            focusNode: _field,
            onFocusChange: (typing) => setState(() => _typing = typing),
            child: AnimatedContainer(
              duration: EMotion.medium,
              curve: EMotion.standard,
              width: math.min(room, _typing ? 420 : 260),
              child: widget.field,
            ),
          ),
          for (final action in widget.actions) ...[
            const SizedBox(width: 8),
            action,
          ],
        ],
      ),
    );
  }
}

InputDecoration searchDecoration(BuildContext context, String hint,
    {Widget? suffix}) {
  final scheme = Theme.of(context).colorScheme;
  return InputDecoration(
    hintText: hint,
    prefixIcon: const Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 12, 0),
      child: AppIcon(Icons.search_rounded, size: 22),
    ),
    prefixIconConstraints:
        const BoxConstraints(minWidth: 52, maxWidth: 52, minHeight: 0),
    hintStyle: Theme.of(context)
        .textTheme
        .bodyLarge
        ?.copyWith(color: scheme.onSurfaceVariant),
    suffixIcon: suffix,
    filled: true,
    fillColor: scheme.surfaceContainerHigh,
    contentPadding: EdgeInsets.zero,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(rFull),
      borderSide: BorderSide.none,
    ),
  );
}

Widget searchRow(BuildContext context, Widget field, {bool settings = true}) {
  return Row(
    children: [
      Expanded(child: field),
      if (settings && !isWideLayout) ...[
        const SizedBox(width: 4),
        IconButton(
          icon: const AppIcon(Icons.settings_outlined),
          tooltip: 'Settings',
          onPressed: () => Navigator.pushNamed(context, '/settings'),
        ),
      ],
    ],
  );
}

Widget pillAction(BuildContext context, String label, VoidCallback onTap,
    {IconData? icon}) {
  final scheme = Theme.of(context).colorScheme;
  if (usesLiquidGlass(context)) {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      minimumSize: const Size(44, 44),
      onPressed: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            AppIcon(icon, size: 16, color: scheme.primary),
            const SizedBox(width: 4),
          ],
          Text(label == 'More' ? 'See All' : label,
              style: TextStyle(
                  color: scheme.primary,
                  fontSize: glassTitleSize,
                  fontWeight: FontWeight.w500)),
          if (icon == null)
            AppIcon(CupertinoIcons.chevron_right,
                size: 15, color: scheme.primary),
        ],
      ),
    );
  }
  final style = TextButton.styleFrom(
    visualDensity: VisualDensity.compact,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
    backgroundColor: scheme.secondaryContainer,
    foregroundColor: scheme.onSecondaryContainer,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rFull)),
  );
  return icon == null
      ? TextButton(onPressed: onTap, style: style, child: Text(label))
      : TextButton.icon(
          onPressed: onTap,
          style: style,
          icon: AppIcon(icon, size: 20),
          label: Text(label));
}

Widget glassActionButton(
    BuildContext context, IconData icon, String label, VoidCallback? onTap) {
  final scheme = Theme.of(context).colorScheme;
  return CupertinoButton(
    padding: EdgeInsets.symmetric(vertical: isDesktop ? 10 : 14),
    color: scheme.onSurface.withValues(alpha: 0.08),
    borderRadius: BorderRadius.circular(12),
    onPressed: onTap,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: glassTitleSize, color: scheme.primary),
        const SizedBox(width: 8),
        Text(label,
            style: TextStyle(
                fontSize: glassTitleSize,
                fontWeight: FontWeight.w600,
                color: scheme.primary)),
      ],
    ),
  );
}

Widget glassPlayShuffle(
        BuildContext context, VoidCallback? onPlay, VoidCallback? onShuffle) =>
    Row(
      children: [
        Expanded(
            child: glassActionButton(
                context, CupertinoIcons.play_fill, 'Play', onPlay)),
        const SizedBox(width: 12),
        Expanded(
            child: glassActionButton(
                context, CupertinoIcons.shuffle, 'Shuffle', onShuffle)),
      ],
    );

Widget playShuffleRow(
    BuildContext context, VoidCallback onPlay, VoidCallback onShuffle) {
  if (usesLiquidGlass(context)) {
    return glassPlayShuffle(context, onPlay, onShuffle);
  }
  final scheme = Theme.of(context).colorScheme;
  return Row(
    children: [
      Expanded(
        child: SizedBox(
          height: 56,
          child: FilledButton.icon(
            onPressed: onPlay,
            icon: const AppIcon(Icons.play_arrow_rounded, size: 28),
            label: const Text('Play'),
            style: FilledButton.styleFrom(
              textStyle: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
              shape: const StadiumBorder(),
            ),
          ),
        ),
      ),
      const SizedBox(width: 12),
      Tooltip(
        message: 'Shuffle',
        child: MorphShape(
          from: MaterialShapes.cookie4Sided,
          size: 56,
          color: scheme.tertiaryContainer,
          onTap: onShuffle,
          child: AppIcon(Icons.shuffle_rounded,
              size: 24, color: scheme.onTertiaryContainer),
        ),
      ),
    ],
  );
}
