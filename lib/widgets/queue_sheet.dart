import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/audio_provider.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../utils/platform.dart';
import 'app_icon.dart';
import 'app_sheet.dart';
import 'sheet_handle.dart';
import 'sleep_timer_sheet.dart';
import 'square_art.dart';
import 'stream_song_row.dart';

void showQueue(BuildContext context) {
  if (isDesktop) {
    showWideDialog(
      context,
      (dialogContext) => SizedBox(
        width: double.infinity,
        height: MediaQuery.of(dialogContext).size.height * 0.75,
        child: _queueBody(dialogContext),
      ),
      maxWidth: 520,
    );
    return;
  }
  showAppSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      return DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.5,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scrollController) {
          return _queueBody(context, scrollController: scrollController);
        },
      );
    },
  );
}

Widget _queueBody(BuildContext context, {ScrollController? scrollController}) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;

  return Consumer<AudioProvider>(
    builder: (context, audio, child) {
      final count = audio.queue.length;
      return Column(
        children: [
          if (!isDesktop) sheetHandle(context),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
            child: Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Queue',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$count track${count == 1 ? '' : 's'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                IconButton(
                  icon: const AppIcon(Icons.bedtime_outlined),
                  isSelected: audio.sleepAt != null || audio.sleepAfterTrack,
                  tooltip: 'Sleep timer',
                  onPressed: () => showSleepTimerSheet(context),
                ),
                if (count > 1)
                  IconButton(
                    icon: const AppIcon(Icons.clear_all_rounded),
                    tooltip: 'Clear queue',
                    onPressed: () async {
                      final ok = await showAppDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('Clear queue?'),
                          content: const Text(
                              'Everything except the current song goes.'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c, false),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('Clear'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) audio.clearQueueAfterCurrent();
                    },
                  ),
                if (isDesktop)
                  IconButton(
                    icon: const AppIcon(Icons.close_rounded),
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                  ),
              ],
            ),
          ),
          if (isDesktop)
            const Divider(height: 1, thickness: 0.5)
          else
            const SizedBox(height: 6),
          Expanded(
            child: count == 0
                ? Center(
                    child: Text(
                      'Queue is empty',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ReorderableListView.builder(
                    buildDefaultDragHandles: false,
                    scrollController: scrollController,
                    padding: EdgeInsets.symmetric(vertical: isDesktop ? 6 : 8),
                    itemCount: count,
                    onReorderItem: audio.moveQueueItem,
                    proxyDecorator: (child, _, lift) => ScaleTransition(
                      scale: Tween(begin: 1.0, end: 1.03).animate(lift),
                      child: Material(
                          type: MaterialType.transparency, child: child),
                    ),
                    itemBuilder: (context, index) {
                      final track = audio.queue[index];
                      final isCurrent = index == audio.currentIndex;
                      final glass = usesLiquidGlass(context);
                      final radius = isDesktop || glass
                          ? BorderRadius.circular(isDesktop ? rSm : rMd)
                          : groupedRadius(index, count, lifted: isCurrent);
                      final artSize = isDesktop ? 44.0 : 48.0;

                      return Dismissible(
                        key: ValueKey(track.id),
                        direction: isCurrent
                            ? DismissDirection.none
                            : DismissDirection.endToStart,
                        onDismissed: (_) => audio.removeQueueItem(index),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: isDesktop ? 12 : 16,
                              vertical: isDesktop || glass ? 2 : 1),
                          child: Material(
                            color: glass
                                ? Colors.transparent
                                : isCurrent
                                    ? scheme.primaryContainer
                                    : isDesktop
                                        ? Colors.transparent
                                        : scheme.surfaceContainerHighest,
                            borderRadius: radius,
                            child: InkWell(
                              onTap:
                                  isCurrent ? null : () => audio.playAt(index),
                              borderRadius: radius,
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                    horizontal: isDesktop ? 8 : 10,
                                    vertical: isDesktop ? 6 : 8),
                                child: Row(
                                  children: [
                                    MorphArt(
                                      art: SquareArt(
                                        bytes: track.albumArt,
                                        url: track.artUrl,
                                        size: artSize,
                                        radius: 0,
                                      ),
                                      current: isCurrent,
                                      playing: isCurrent && audio.isPlaying,
                                      size: artSize,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            track.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                              color: isCurrent
                                                  ? (glass
                                                      ? scheme.primary
                                                      : scheme
                                                          .onPrimaryContainer)
                                                  : scheme.onSurface,
                                              fontWeight: isCurrent
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            track.views != null &&
                                                    track.views!.isNotEmpty
                                                ? '${track.artist} · ${track.views}'
                                                : track.artist,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: isCurrent
                                                  ? (glass
                                                          ? scheme.primary
                                                          : scheme
                                                              .onPrimaryContainer)
                                                      .withValues(alpha: 0.8)
                                                  : scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    ReorderableDragStartListener(
                                      index: index,
                                      child: Padding(
                                        padding: EdgeInsets.symmetric(
                                            horizontal: isDesktop ? 8 : 12,
                                            vertical: isDesktop ? 8 : 12),
                                        child: AppIcon(
                                          Icons.reorder_rounded,
                                          size: 20,
                                          color: scheme.onSurfaceVariant
                                              .withValues(alpha: 0.7),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      );
    },
  );
}
