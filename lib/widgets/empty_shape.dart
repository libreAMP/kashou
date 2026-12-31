import 'package:flutter/material.dart';
import 'package:material_new_shapes/material_new_shapes.dart';

import 'morph_shape.dart';
import 'app_icon.dart';
import '../theme/app_theme.dart';

class EmptyShape extends StatelessWidget {
  const EmptyShape({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (usesLiquidGlass(context))
              AppIcon(icon, size: 56, color: scheme.onSurfaceVariant)
            else
              MorphShape(
                from: MaterialShapes.softBurst,
                size: 120,
                spin: true,
                color: scheme.secondaryContainer,
                child:
                    AppIcon(icon, size: 44, color: scheme.onSecondaryContainer),
              ),
            const SizedBox(height: 22),
            Text(title,
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(body,
                textAlign: TextAlign.center,
                style:
                    text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}
