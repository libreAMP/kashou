import 'package:flutter/material.dart';
import 'package:material_new_shapes/material_new_shapes.dart';

import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../theme/shapes.dart';

class CollectionHeader extends StatelessWidget {
  const CollectionHeader({
    super.key,
    required this.art,
    required this.title,
    this.subtitle,
  });

  final Widget art;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final glass = usesLiquidGlass(context);
    final cover = SizedBox.square(dimension: 132, child: art);
    return Row(
      children: [
        glass
            ? ClipRRect(borderRadius: BorderRadius.circular(12), child: cover)
            : ClipPath(
                clipper: ShapeBorderClipper(
                    shape: PolygonBorder(MaterialShapes.cookie12Sided)),
                child: cover,
              ),
        const SizedBox(width: 18),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  height: 1.08,
                ),
              ),
              if (subtitle case final subtitle?) ...[
                const SizedBox(height: 10),
                if (glass)
                  Text(
                    subtitle,
                    style: TextStyle(
                        fontSize: glassSubtitleSize,
                        color: scheme.onSurfaceVariant),
                  )
                else
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(rFull),
                    ),
                    child: Text(
                      subtitle,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.onSecondaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
