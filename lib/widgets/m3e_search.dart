import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../utils/platform.dart';

class M3ESearchBar extends StatelessWidget {
  const M3ESearchBar({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onClear,
    required this.onBack,
    required this.focusNode,
    this.docked = false,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onBack;
  final FocusNode focusNode;
  final bool docked;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (usesLiquidGlass(context)) {
      return AnimatedPadding(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.fromLTRB(
          docked ? 24 : 20,
          isWideLayout ? 16 : 8,
          docked ? 24 : 20,
          8,
        ),
        child: SizedBox(
          height: 54,
          child: Row(
            children: [
              GlassIconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                semanticLabel: 'Back',
                onPressed: onBack,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GlassSearchBar(
                  controller: controller,
                  focusNode: focusNode,
                  autofocus: !docked,
                  placeholder: 'Search songs, artists',
                  onChanged: onChanged,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return AnimatedPadding(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.fromLTRB(
        docked ? 24 : 20,
        isWideLayout ? 16 : 8,
        docked ? 24 : 20,
        8,
      ),
      child: SizedBox(
        height: 54,
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          autofocus: !docked,
          onChanged: onChanged,
          textInputAction: TextInputAction.search,
          style: Theme.of(context).textTheme.bodyLarge,
          decoration: InputDecoration(
            hintText: 'Search songs, artists',
            hintStyle: Theme.of(context)
                .textTheme
                .bodyLarge
                ?.copyWith(color: scheme.onSurfaceVariant),
            prefixIcon: IconButton(
              icon: const Icon(Icons.arrow_back_rounded, size: 22),
              tooltip: 'Back',
              onPressed: onBack,
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 52,
              maxWidth: 52,
              minHeight: 52,
              maxHeight: 52,
            ),
            suffixIcon: controller.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    tooltip: 'Clear',
                    onPressed: onClear,
                  ),
            filled: true,
            fillColor: scheme.surfaceContainerHigh,
            contentPadding: EdgeInsets.zero,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(rFull),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ),
    );
  }
}

class M3ESearchResults extends StatelessWidget {
  const M3ESearchResults(
      {super.key, required this.child, required this.docked});

  final Widget child;
  final bool docked;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (docked) {
      if (usesLiquidGlass(context)) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: GlassContainer.card(
            surfaceStyle: GlassSurfaceStyle.solid,
            padding: EdgeInsets.zero,
            child: child,
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Material(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      );
    }
    return child;
  }
}

class M3ESearchStagger extends StatelessWidget {
  const M3ESearchStagger({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final delay = math.min(index, 8) * 30;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 260 + delay),
      curve: Interval(
        (delay / (260 + delay)).clamp(0.0, 0.9),
        1,
        curve: Curves.easeOutCubic,
      ),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child:
            Transform.translate(offset: Offset(0, 8 * (1 - t)), child: child),
      ),
      child: child,
    );
  }
}
