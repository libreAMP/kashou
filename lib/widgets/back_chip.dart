import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme/app_theme.dart';

class BackChip extends StatelessWidget {
  const BackChip({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (usesLiquidGlass(context)) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
        child: GlassIconButton(
          icon: const Icon(CupertinoIcons.chevron_left),
          semanticLabel: 'Back',
          size: 40,
          iconSize: 22,
          onPressed: () => Navigator.pop(context),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 0, 8),
      child: Material(
        color: scheme.surfaceContainerHigh,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => Navigator.pop(context),
          child: const SizedBox(
            width: 40,
            height: 40,
            child: Icon(Icons.arrow_back_rounded, size: 22),
          ),
        ),
      ),
    );
  }
}
