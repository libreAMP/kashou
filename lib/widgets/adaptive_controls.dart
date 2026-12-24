import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme/app_theme.dart';

class AppSwitch extends StatelessWidget {
  const AppSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    if (!usesLiquidGlass(context)) {
      return Switch(value: value, onChanged: onChanged);
    }
    final scheme = Theme.of(context).colorScheme;
    return GlassSwitch(
      value: value,
      onChanged: onChanged,
      activeColor: scheme.primary,
      inactiveColor: scheme.surfaceContainerHighest,
      semanticLabel: semanticLabel,
    );
  }
}

class AppSlider extends StatelessWidget {
  const AppSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.label,
    this.activeColor,
    this.inactiveColor,
  });

  final double value;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;
  final double min;
  final double max;
  final int? divisions;
  final String? label;
  final Color? activeColor;
  final Color? inactiveColor;

  @override
  Widget build(BuildContext context) {
    if (!usesLiquidGlass(context)) {
      return Slider(
        value: value,
        onChanged: onChanged,
        onChangeEnd: onChangeEnd,
        min: min,
        max: max,
        divisions: divisions,
        label: label,
        activeColor: activeColor,
        inactiveColor: inactiveColor,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return GlassSlider(
      value: value,
      onChanged: onChanged,
      onChangeEnd: onChangeEnd,
      min: min,
      max: max,
      divisions: divisions,
      label: label,
      activeColor: activeColor ?? scheme.primary,
      inactiveColor: inactiveColor ?? scheme.surfaceContainerHighest,
      trackHeight: 6,
    );
  }
}
