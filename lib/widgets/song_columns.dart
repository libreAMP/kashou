import 'package:flutter/material.dart';

import '../models/track.dart';
import '../utils/platform.dart';

typedef SongColumns = ({bool album, bool quality, bool time});

SongColumns? songColumns(BuildContext context, List<Track> tracks) {
  if (!isDesktop || MediaQuery.sizeOf(context).width < 1000) return null;
  return (
    album: tracks.any((t) => t.album.isNotEmpty),
    quality: tracks.any((t) => t.quality != null),
    time: tracks.any((t) => t.duration > Duration.zero),
  );
}

List<Widget> songCells(
        BuildContext context, SongColumns columns, Track track) =>
    _cells(context, columns, [
      track.artist,
      track.album,
      track.quality ?? '',
      track.duration > Duration.zero ? clock(track.duration) : '',
    ]);

List<Widget> _cells(
    BuildContext context, SongColumns columns, List<String> labels) {
  final style = Theme.of(context).textTheme.bodySmall?.copyWith(
    color: Theme.of(context).colorScheme.onSurfaceVariant,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  Widget cell(String label, [TextAlign? align]) => Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: align,
            style: style),
      );
  return [
    Expanded(flex: 3, child: cell(labels[0])),
    if (columns.album) Expanded(flex: 3, child: cell(labels[1])),
    if (columns.quality) SizedBox(width: 150, child: cell(labels[2])),
    if (columns.time)
      SizedBox(width: 72, child: cell(labels[3], TextAlign.end)),
  ];
}

class SongHeader extends StatelessWidget {
  const SongHeader({super.key, required this.columns, this.numbered = false});

  final SongColumns columns;
  final bool numbered;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 32,
      margin: const EdgeInsets.only(bottom: 4),
      padding: EdgeInsets.only(left: numbered ? 88 : 60, right: 40),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.35), width: 0.5),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text('Title',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
          ),
          ..._cells(
              context, columns, const ['Artist', 'Album', 'Quality', 'Time']),
        ],
      ),
    );
  }
}
