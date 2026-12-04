import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:material3_expressive_loading_indicator/material3_expressive_loading_indicator.dart';
import 'package:material_new_shapes/material_new_shapes.dart';

import '../theme/app_theme.dart';

class KashouLoader extends StatelessWidget {
  final double size;
  final Color? color;

  const KashouLoader({super.key, this.size = 44, this.color});

  // the stock cycle has a pill and an oval that stretch too far
  static final _shapes = [
    MaterialShapes.softBurst,
    MaterialShapes.cookie9Sided,
    MaterialShapes.pentagon,
    MaterialShapes.sunny,
    MaterialShapes.cookie4Sided,
  ];

  @override
  Widget build(BuildContext context) {
    if (usesLiquidGlass(context)) {
      return SizedBox.square(
        dimension: size,
        child: CupertinoActivityIndicator(radius: size * 0.32, color: color),
      );
    }
    return Center(
      child: SizedBox.square(
        dimension: size,
        child: ExpressiveLoadingIndicator(
          color: color ?? Theme.of(context).colorScheme.primary,
          polygons: _shapes,
          constraints: BoxConstraints.tight(Size.square(size)),
        ),
      ),
    );
  }
}
