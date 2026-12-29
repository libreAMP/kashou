import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../utils/platform.dart';

class M3EListRow extends StatefulWidget {
  const M3EListRow({
    super.key,
    required this.label,
    this.supportingText,
    this.leading,
    this.trailingText,
    this.onTap,
    this.selected = false,
    this.slot = -1,
    this.count = 0,
  });

  final String label;
  final String? supportingText;
  final Widget? leading;
  final String? trailingText;
  final VoidCallback? onTap;
  final bool selected;
  final int slot;
  final int count;

  @override
  State<M3EListRow> createState() => _M3EListRowState();
}

class _M3EListRowState extends State<M3EListRow> {
  bool _hovered = false;
  bool _focused = false;

  void _onFocus(bool focused) => setState(() => _focused = focused && !isTv);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (usesLiquidGlass(context)) {
      return Material(
        color: widget.selected
            ? scheme.primary.withValues(alpha: 0.14)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(rMd),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: _onFocus,
          child: GlassListTile(
            leading: widget.leading,
            title: Text(widget.label),
            subtitle: widget.supportingText == null
                ? null
                : Text(widget.supportingText!),
            titleStyle: theme.textTheme.bodyLarge?.copyWith(
              color: widget.selected ? scheme.primary : scheme.onSurface,
              fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w400,
            ),
            subtitleStyle: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
            trailing: widget.trailingText == null
                ? null
                : Text(
                    widget.trailingText!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
          ),
        ),
      );
    }

    // grouped rows keep the card fill so a pick still reads against it
    final bg = widget.selected
        ? scheme.secondaryContainer
        : _hovered && widget.onTap != null
            ? scheme.surfaceContainerHighest
            : widget.slot < 0
                ? Colors.transparent
                : scheme.surfaceContainerLow;

    final fg = widget.selected ? scheme.onSecondaryContainer : scheme.onSurface;

    const outer = Radius.circular(rMd);
    const inner = Radius.circular(rSm);
    final radius = widget.slot < 0
        ? BorderRadius.zero
        : widget.slot == 0
            ? const BorderRadius.vertical(top: outer, bottom: inner)
            : widget.slot == widget.count - 1
                ? const BorderRadius.vertical(top: inner, bottom: outer)
                : BorderRadius.all(inner);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: bg,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: _onFocus,
          borderRadius: radius,
          child: AnimatedContainer(
            duration: EMotion.fast,
            curve: EMotion.standard,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: _focused ? scheme.primary : Colors.transparent,
                width: 2,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  if (widget.leading != null) ...[
                    widget.leading!,
                    const SizedBox(width: 16),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.label,
                          style: theme.textTheme.bodyLarge?.copyWith(color: fg),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (widget.supportingText != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            widget.supportingText!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: widget.selected
                                  ? scheme.onSecondaryContainer
                                      .withValues(alpha: 0.8)
                                  : scheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (widget.trailingText != null) ...[
                    const SizedBox(width: 12),
                    Text(
                      widget.trailingText!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: widget.selected ? fg : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
