import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme/app_theme.dart';

final toastNavigatorKey = GlobalKey<NavigatorState>();

// snackbars get buried under sheets so this floats above everything
void showToast(String message, {VoidCallback? onUndo}) {
  final overlay = toastNavigatorKey.currentState?.overlay;
  if (overlay == null || !overlay.mounted) return;
  // overlay entries are invisible to screen readers
  try {
    final view = View.maybeOf(overlay.context);
    final dir = Directionality.maybeOf(overlay.context);
    if (view != null && dir != null) {
      SemanticsService.sendAnnouncement(view, message, dir);
    }
  } catch (_) {}
  late final OverlayEntry entry;
  late final Timer timer;
  Widget body(BuildContext context, Color? ink, Color accent) {
    final text = Text(
      message,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: ink),
    );
    if (onUndo == null) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: text),
        const SizedBox(width: 8),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: accent),
          onPressed: () {
            if (!timer.isActive) return;
            timer.cancel();
            entry.remove();
            onUndo();
          },
          child: const Text('Undo'),
        ),
      ],
    );
  }

  entry = OverlayEntry(
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      if (usesLiquidGlass(context)) {
        return Positioned.fill(
          child: IgnorePointer(
            ignoring: onUndo == null,
            child: Align(
              alignment: Alignment.center,
              child: GlassContainer(
                useOwnLayer: true,
                margin: const EdgeInsets.symmetric(horizontal: 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                shape: const LiquidRoundedSuperellipse(borderRadius: 28),
                child: body(context, null, scheme.primary),
              ),
            ),
          ),
        );
      }
      return Positioned.fill(
        child: IgnorePointer(
          ignoring: onUndo == null,
          child: Align(
            alignment: Alignment.center,
            child: Material(
              color: Colors.transparent,
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 48),
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                decoration: BoxDecoration(
                  color: scheme.inverseSurface,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: body(
                    context, scheme.onInverseSurface, scheme.inversePrimary),
              ),
            ),
          ),
        ),
      );
    },
  );
  overlay.insert(entry);
  timer = Timer(Duration(seconds: onUndo == null ? 3 : 5), entry.remove);
}
