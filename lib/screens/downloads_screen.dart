import 'package:flutter/material.dart';
import 'package:material_new_shapes/material_new_shapes.dart';
import 'package:provider/provider.dart';

import '../providers/audio_provider.dart';
import '../services/download_manager.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../utils/platform.dart';
import '../widgets/empty_shape.dart';
import '../widgets/m3e_progress.dart';
import '../widgets/morph_shape.dart';
import '../widgets/page_frame.dart';
import '../widgets/square_art.dart';
import '../widgets/track_options_sheet.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_sheet.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  @override
  void initState() {
    super.initState();
    DownloadManager.instance.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final manager = DownloadManager.instance;
    final scheme = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: manager,
      builder: (context, _) {
        final jobs = manager.jobs;
        int count(bool Function(DownloadJob) test) => jobs.where(test).length;
        final saving = count((j) => j.status != 'done' && j.status != 'failed');
        final saved = count((j) => j.status == 'done');
        final failed = count((j) => j.status == 'failed');

        return PageFrame(
          title: 'Downloads',
          slivers: [
            if (jobs.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyShape(
                  icon: Icons.download_rounded,
                  title: 'nothing here yet',
                  body: 'songs you download show up here',
                ),
              )
            else ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (saving > 0)
                        _pill(context, '$saving saving',
                            scheme.primaryContainer, scheme.onPrimaryContainer),
                      if (saved > 0)
                        _pill(
                            context,
                            '$saved saved',
                            scheme.secondaryContainer,
                            scheme.onSecondaryContainer),
                      if (failed > 0)
                        _pill(context, '$failed failed', scheme.errorContainer,
                            scheme.onErrorContainer),
                    ],
                  ),
                ),
              ),
              SliverList.builder(
                itemCount: jobs.length,
                itemBuilder: (context, i) => Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: _JobCard(job: jobs[i]),
                ),
              ),
            ],
            SliverToBoxAdapter(
                child: SizedBox(
                    height: 24 + MediaQuery.paddingOf(context).bottom)),
          ],
        );
      },
    );
  }

  Widget _pill(BuildContext context, String label, Color bg, Color fg) {
    if (usesLiquidGlass(context)) {
      return Text(label,
          style: TextStyle(
              fontSize: glassSubtitleSize,
              color: Theme.of(context).colorScheme.onSurfaceVariant));
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(rFull),
      ),
      child: Text(label,
          style: Theme.of(context)
              .textTheme
              .labelLarge
              ?.copyWith(color: fg, fontWeight: FontWeight.w700)),
    );
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({required this.job});

  final DownloadJob job;

  String? get _thumb {
    if (job.thumbUrl != null) return job.thumbUrl;
    final v = Uri.tryParse(job.track.sourceUrl ?? job.track.path)
        ?.queryParameters['v'];
    return v == null ? null : 'https://i.ytimg.com/vi/$v/mqdefault.jpg';
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete download?'),
        content: Text('${job.track.title} is removed from this device.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) DownloadManager.instance.remove(job);
  }

  @override
  Widget build(BuildContext context) {
    final manager = DownloadManager.instance;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final done = job.status == 'done';
    final failed = job.status == 'failed';
    final queued = job.status == 'queued';
    final busy = !done && !failed;
    final pct = (job.progress * 100).round();

    final status = done
        ? (job.artFailed ? 'saved without art' : 'saved')
        : failed
            ? '${job.error ?? 'failed'}, ${isDesktop ? 'click' : 'tap'} to retry'
            : queued
                ? 'waiting in line'
                : 'saving';

    final glass = usesLiquidGlass(context);
    return Material(
      color: glass
          ? Colors.transparent
          : failed
              ? scheme.errorContainer.withValues(alpha: 0.5)
              : done
                  ? scheme.surfaceContainerLow
                  : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(glass ? 12 : rXl),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: failed
            ? () => manager.retry(job)
            : done
                ? () => Provider.of<AudioProvider>(context, listen: false)
                    .playTrack(job.track)
                : null,
        onLongPress:
            done ? () => showTrackOptionsSheet(context, job.track) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
          child: Row(
            children: [
              SizedBox.square(
                dimension: glass ? 52 : 64,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    MorphShape(
                      from: MaterialShapes.square,
                      to: MaterialShapes.cookie9Sided,
                      morphed: busy,
                      spin: job.status == 'downloading',
                      size: glass ? 52 : 64,
                      child: SquareArt(
                          url: _thumb,
                          bytes: job.track.albumArt,
                          size: glass ? 52 : 64,
                          radius: 0),
                    ),
                    if ((done || failed) && !glass)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: MorphShape(
                          from: MaterialShapes.cookie4Sided,
                          size: 24,
                          color: failed ? scheme.error : scheme.primary,
                          child: AppIcon(
                              failed
                                  ? Icons.priority_high_rounded
                                  : Icons.check_rounded,
                              size: 15,
                              color:
                                  failed ? scheme.onError : scheme.onPrimary),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(job.track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: glass
                            ? TextStyle(
                                fontSize: glassTitleSize,
                                fontWeight: FontWeight.w500,
                                color: scheme.onSurface)
                            : text.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700)),
                    Text(job.track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: glass
                            ? TextStyle(
                                fontSize: glassSubtitleSize,
                                color: scheme.onSurfaceVariant)
                            : text.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant)),
                    SizedBox(height: glass ? 4 : 8),
                    Row(
                      children: [
                        Expanded(
                          child: busy
                              ? (queued
                                  ? M3EIndeterminateBar(height: glass ? 4 : 8)
                                  : M3EProgressBar(
                                      value: job.progress,
                                      height: glass ? 4 : 8))
                              : Text(status,
                                  style: text.labelMedium?.copyWith(
                                      color: failed
                                          ? scheme.error
                                          : scheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600)),
                        ),
                        if (busy) ...[
                          const SizedBox(width: 10),
                          AnimatedSwitcher(
                            duration: EMotion.fast,
                            child: Text(queued ? 'next' : '$pct%',
                                key: ValueKey(queued ? -1 : pct),
                                style: text.labelLarge?.copyWith(
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              if (isDesktop && failed)
                // tap-to-retry is not discoverable with mouse so failed jobs get a button
                IconButton(
                  icon: const AppIcon(Icons.refresh_rounded, size: 20),
                  tooltip: 'Retry',
                  onPressed: () => manager.retry(job),
                ),
              if (job.status != 'downloading')
                IconButton(
                  icon: AppIcon(
                      done ? Icons.delete_outline : Icons.close_rounded,
                      size: 20),
                  tooltip: done ? 'Delete' : 'Remove',
                  onPressed: () =>
                      done ? _confirmDelete(context) : manager.remove(job),
                )
              else
                const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }
}
