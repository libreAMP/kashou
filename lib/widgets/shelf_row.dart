import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/platform.dart';
import 'app_icon.dart';
import 'dpad_focus.dart';

class ShelfRow extends StatefulWidget {
  const ShelfRow({
    super.key,
    required this.count,
    required this.height,
    required this.item,
  });

  final int count;
  final double height;
  final IndexedWidgetBuilder item;

  @override
  State<ShelfRow> createState() => _ShelfRowState();
}

class _ShelfRowState extends State<ShelfRow> {
  final _scroll = ScrollController();
  bool _hovered = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _page(int by) {
    final at = _scroll.position;
    _scroll.animateTo(
      (at.pixels + by * at.viewportDimension * 0.8)
          .clamp(0.0, at.maxScrollExtent),
      duration: EMotion.slow,
      curve: EMotion.standard,
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = SizedBox(
      height: widget.height,
      child: RepaintBoundary(
        child: ListView.separated(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          clipBehavior: isTv ? Clip.none : Clip.hardEdge,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemCount: widget.count,
          separatorBuilder: (_, __) =>
              SizedBox(width: isTv ? 20 : (isDesktop ? 16 : 12)),
          itemBuilder: widget.item,
        ),
      ),
    );
    if (isTv) return DpadRow(child: list);
    if (!isDesktop) return list;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Stack(
        alignment: Alignment.center,
        children: [
          list,
          Positioned(left: 8, child: _arrow(-1)),
          Positioned(right: 8, child: _arrow(1)),
        ],
      ),
    );
  }

  Widget _arrow(int by) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: _scroll,
      builder: (context, child) {
        final at = _scroll.hasClients ? _scroll.position : null;
        final more = at != null &&
            at.hasContentDimensions &&
            (by < 0 ? at.extentBefore > 1 : at.extentAfter > 1);
        final show = _hovered && more;
        return IgnorePointer(
          ignoring: !show,
          child: AnimatedOpacity(
            opacity: show ? 1 : 0,
            duration: EMotion.fast,
            child: child,
          ),
        );
      },
      child: ExcludeFocus(
        child: IconButton(
          tooltip: by < 0 ? 'Back' : 'More',
          style: IconButton.styleFrom(
            backgroundColor: scheme.surfaceContainerHighest,
            foregroundColor: scheme.onSurface,
          ),
          icon: AppIcon(by < 0 ? Icons.chevron_left : Icons.chevron_right,
              size: 22),
          onPressed: () => _page(by),
        ),
      ),
    );
  }
}
