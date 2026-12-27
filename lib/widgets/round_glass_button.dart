import 'package:flutter/material.dart';

import 'glass_surface.dart';
import 'pressable.dart';

class RoundGlassButton extends StatelessWidget {
  const RoundGlassButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.size = 44,
    this.iconSize,
    this.blur = 24,
  });

  final Widget icon;
  final String semanticLabel;
  final VoidCallback onPressed;
  final double size;
  final double? iconSize;
  final double blur;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      child: Semantics(
        button: true,
        label: semanticLabel,
        child: SizedBox.square(
          dimension: size,
          child: GlassSurface(
            borderRadius: BorderRadius.circular(size / 2),
            blur: blur,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onPressed,
                child: Center(
                  child: IconTheme.merge(
                    data: IconThemeData(
                      size: iconSize ?? size * 0.5,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    child: icon,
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
