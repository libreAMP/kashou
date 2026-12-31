import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/platform.dart';
import 'app_icon.dart';
import 'round_glass_button.dart';

class BackChip extends StatelessWidget {
  const BackChip({super.key});

  @override
  Widget build(BuildContext context) {
    if (isTv) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    if (usesLiquidGlass(context)) {
      return Padding(
        padding: const EdgeInsets.only(left: 12),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: SizedBox.square(
            dimension: 44,
            child: RoundGlassButton(
              icon: const AppIcon(CupertinoIcons.chevron_left),
              semanticLabel: 'Back',
              size: 44,
              iconSize: 20,
              onPressed: () => Navigator.pop(context),
            ),
          ),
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
            child: AppIcon(Icons.arrow_back_rounded, size: 22),
          ),
        ),
      ),
    );
  }
}
