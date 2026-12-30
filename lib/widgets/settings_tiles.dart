import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../utils/platform.dart';
import 'adaptive_controls.dart';
import 'app_icon.dart';

class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    required this.title,
    required this.children,
    this.action,
  });

  final String title;
  final Widget? action;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (usesLiquidGlass(context)) {
      return Padding(
        padding: const EdgeInsets.only(top: 24),
        child: GlassGroupedSection(
          header: Row(
            children: [
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              if (action case final a?) a,
            ],
          ),
          margin: const EdgeInsets.symmetric(horizontal: 16),
          surfaceStyle: GlassSurfaceStyle.solid,
          children: [
            for (final child in children)
              ListTileTheme.merge(
                iconColor: scheme.primary,
                horizontalTitleGap: 14,
                minVerticalPadding: isDesktop ? 6 : 10,
                titleTextStyle: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontSize: glassTitleSize, color: scheme.onSurface),
                subtitleTextStyle: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(
                        fontSize: glassSubtitleSize,
                        color: scheme.onSurfaceVariant),
                child: Material(type: MaterialType.transparency, child: child),
              ),
          ],
        ),
      );
    }
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(const SizedBox(height: 2));
      rows.add(
        Material(
          color: scheme.surfaceContainerLow,
          borderRadius: groupedRadius(i, children.length),
          clipBehavior: Clip.antiAlias,
          child: children[i],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
              28, action == null ? 24 : 12, 16, action == null ? 10 : 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              if (action case final a?) a,
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: AnimatedSize(
            duration: EMotion.fast,
            curve: EMotion.standard,
            alignment: Alignment.topCenter,
            child: Column(children: rows),
          ),
        ),
      ],
    );
  }
}

class SettingsSwitchTile extends StatelessWidget {
  const SettingsSwitchTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    this.contentPadding,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final EdgeInsetsGeometry? contentPadding;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final sub = subtitle;
    return ListTile(
      contentPadding: contentPadding,
      leading: AppIcon(icon),
      title: Text(title),
      subtitle: sub != null ? Text(sub) : null,
      onTap: () => onChanged(!value),
      trailing: ExcludeFocus(
        child: AppSwitch(
          value: value,
          onChanged: onChanged,
          semanticLabel: title,
        ),
      ),
    );
  }
}
