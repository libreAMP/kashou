import 'dart:async';

import 'package:flutter/material.dart';

import '../services/lyrics_service.dart';
import '../theme/app_theme.dart';
import 'app_icon.dart';

class LyricPeek extends StatefulWidget {
  const LyricPeek({
    super.key,
    required this.lines,
    required this.position,
    required this.onTap,
    required this.color,
  });

  final List<LyricLine> lines;
  final Duration Function() position;
  final VoidCallback onTap;
  final Color color;

  @override
  State<LyricPeek> createState() => _LyricPeekState();
}

class _LyricPeekState extends State<LyricPeek> {
  late final Timer _timer;
  int _at = -1;

  int get _now =>
      widget.lines.lastIndexWhere((l) => l.time <= widget.position());

  @override
  void initState() {
    super.initState();
    _at = _now;
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final now = _now;
      if (now != _at) setState(() => _at = now);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final line = _at >= 0 && _at < widget.lines.length
        ? widget.lines[_at].text
        : 'Lyrics';
    return Semantics(
      button: true,
      label: 'Open lyrics',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: SizedBox(
          height: 32,
          child: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : EMotion.medium,
            child: Row(
              key: ValueKey(_at),
              children: [
                Flexible(
                  child: Text(
                    line,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: widget.color, fontWeight: FontWeight.w600),
                  ),
                ),
                AppIcon(Icons.chevron_right, size: 16, color: widget.color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
