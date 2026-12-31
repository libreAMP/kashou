import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

import '../utils/platform.dart';

class _StripRecognizer extends PanGestureRecognizer {
  @override
  bool isPointerAllowed(PointerEvent event) =>
      event.position.dy < titleStrip && super.isPointerAllowed(event);

  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) => false;
}

class WindowDrag extends StatelessWidget {
  const WindowDrag({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        gestures: {
          if (titleStrip > 0)
            _StripRecognizer:
                GestureRecognizerFactoryWithHandlers<_StripRecognizer>(
              _StripRecognizer.new,
              (r) => r.onStart = (_) async {
                await windowManager.ensureInitialized();
                await windowManager.startDragging();
              },
            ),
        },
        child: child,
      );
}
