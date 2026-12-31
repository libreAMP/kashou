import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../utils/platform.dart';

// lets up and down leave a field or a radio row instead of being swallowed
class DpadFocus extends StatelessWidget {
  const DpadFocus({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isTv) return child;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowUp): _up,
        const SingleActivator(LogicalKeyboardKey.arrowDown): _down,
      },
      child: child,
    );
  }

  void _up() => _step(TraversalDirection.up);

  void _down() => _step(TraversalDirection.down);

  void _step(TraversalDirection direction) {
    FocusManager.instance.primaryFocus?.focusInDirection(direction);
  }
}

class MenuIntent extends Intent {
  const MenuIntent();
}

class DpadMenu extends StatelessWidget {
  const DpadMenu({super.key, required this.onMenu, required this.child});

  final VoidCallback? onMenu;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isTv || onMenu == null) return child;
    return Actions(
      actions: {
        MenuIntent: CallbackAction<MenuIntent>(onInvoke: (_) => onMenu!()),
      },
      child: child,
    );
  }
}

class DpadSlider extends StatelessWidget {
  const DpadSlider({super.key, required this.onStep, required this.child});

  final ValueChanged<int> onStep;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isTv) return child;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => onStep(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => onStep(1),
      },
      child: Focus(child: child),
    );
  }
}

class OwnFocusLook extends StatelessWidget {
  const OwnFocusLook({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

class DpadRow extends StatefulWidget {
  const DpadRow({super.key, required this.child});

  final Widget child;

  @override
  State<DpadRow> createState() => _DpadRowState();
}

class _DpadRowState extends State<DpadRow> {
  final _node = FocusNode(canRequestFocus: false, skipTraversal: true);
  FocusNode? _last;
  bool _inside = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_track);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_track);
    _node.dispose();
    super.dispose();
  }

  void _track() {
    final now = FocusManager.instance.primaryFocus;
    final inside = now != null && now.ancestors.contains(_node);
    if (inside && !_inside) {
      Scrollable.ensureVisible(context,
          alignment: 0.4, duration: EMotion.fast, curve: EMotion.standard);
      if (_last != now && (_last?.context?.mounted ?? false)) {
        _last!.requestFocus();
      }
    } else if (inside) {
      _last = now;
    }
    _last ??= inside ? now : null;
    _inside = inside;
  }

  @override
  Widget build(BuildContext context) =>
      Focus(focusNode: _node, child: widget.child);
}
