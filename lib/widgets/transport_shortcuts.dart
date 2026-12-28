import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class TransportShortcuts extends StatelessWidget {
  const TransportShortcuts({
    super.key,
    required this.onToggle,
    required this.onNext,
    required this.onPrevious,
    required this.child,
  });

  final VoidCallback onToggle;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final Widget child;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final focused = primaryFocus?.context;
    if (focused?.findAncestorWidgetOfExactType<EditableText>() != null) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    final skip = defaultTargetPlatform == TargetPlatform.macOS
        ? keys.isMetaPressed
        : keys.isControlPressed;
    final action = switch (event.logicalKey) {
      LogicalKeyboardKey.space when node.hasPrimaryFocus => onToggle,
      LogicalKeyboardKey.arrowRight when skip => onNext,
      LogicalKeyboardKey.arrowLeft when skip => onPrevious,
      _ => null,
    };
    if (action == null) return KeyEventResult.ignored;
    action();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) =>
      FocusScope(autofocus: true, onKeyEvent: _onKey, child: child);
}
