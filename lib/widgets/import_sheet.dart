import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:material_new_shapes/material_new_shapes.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/track.dart';
import '../providers/library_provider.dart';
import '../services/playlist_import.dart';
import '../utils/toast.dart';
import 'app_icon.dart';
import 'login_field.dart';
import 'm3e_progress.dart';
import 'morph_shape.dart';
import 'sheet_handle.dart';

class ImportSheet extends StatefulWidget {
  const ImportSheet({super.key});

  @override
  State<ImportSheet> createState() => _ImportSheetState();
}

class _ImportSheetState extends State<ImportSheet> {
  final _link = TextEditingController();
  SharedList? _list;
  int _done = 0;
  bool _reading = false;
  List<Wanted>? _missing;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _fromLink() async {
    final link = _link.text.trim();
    if (link.contains('spotify')) {
      return showToast('Spotify takes a file, follow the steps below');
    }
    if (!isAppleMusic(link)) return showToast('Thats not an Apple Music link');
    await _import(() => readAppleMusic(link));
  }

  Future<void> _fromFile() => _import(() async {
        final picked = await FilePicker.pickFiles();
        final path = picked.isEmpty ? null : picked.single.path;
        if (path == null) return null;
        final file = path.split(RegExp(r'[/\\]')).last;
        final songs = parseCsv(await File(path).readAsString());
        return (
          name: file.replaceAll(RegExp(r'\.\w+$'), '').replaceAll('_', ' '),
          cover: null,
          total: songs.length,
          songs: songs,
        );
      });

  Future<void> _import(Future<SharedList?> Function() read) async {
    final library = context.read<LibraryProvider>();
    setState(() => _reading = true);
    SharedList? list;
    try {
      list = await read();
      if (list != null && list.songs.isEmpty) throw const FormatException();
    } catch (_) {
      list = null;
      showToast('Couldnt read that playlist');
    }
    if (!mounted) return;
    setState(() {
      _reading = false;
      _list = list;
    });
    if (list == null) return;
    final found = await findSongs(
      list.songs,
      wanted: () => mounted,
      onProgress: (done) => setState(() => _done = done),
    );
    if (!mounted) return;
    final tracks = found.nonNulls.toList();
    if (tracks.isEmpty) {
      showToast('Couldnt find any of those songs');
      return setState(() {
        _list = null;
        _done = 0;
      });
    }
    await library.importPlaylist(
        list.name, {for (final Track t in tracks) t.id: t}.values.toList(),
        coverImage: list.cover);
    if (!mounted) return;
    setState(() => _missing = [
          for (final (i, song) in list!.songs.indexed)
            if (found[i] == null) song
        ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = _list;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            sheetHandle(context),
            const SizedBox(height: 12),
            Text(list?.name ?? 'Import a playlist',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineMedium),
            const SizedBox(height: 16),
            if (list == null) ..._start(theme) else ..._progress(theme, list),
          ],
        ),
      ),
    );
  }

  List<Widget> _start(ThemeData theme) => [
        LoginField(
          _link,
          'Apple Music playlist link',
          type: TextInputType.url,
          enabled: !_reading,
          onDone: _fromLink,
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _reading ? null : _fromLink,
            child: Text(_reading ? 'Reading' : 'Import'),
          ),
        ),
        const SizedBox(height: 24),
        Text('Spotify and others', style: theme.textTheme.titleMedium),
        for (final (i, step) in const [
          'Open Exportify and log in to Spotify there',
          'Tap Export next to your playlist to save a CSV file',
          'Come back and choose that file',
        ].indexed)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: theme.colorScheme.secondaryContainer,
                  child: Text('${i + 1}',
                      style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSecondaryContainer)),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(step, style: theme.textTheme.bodyMedium)),
              ],
            ),
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonal(
                onPressed: () => launchUrl(Uri.parse('https://exportify.app/'),
                        mode: LaunchMode.externalApplication)
                    .ignore(),
                child: const Text('Open Exportify'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.tonal(
                onPressed: _reading ? null : _fromFile,
                child: const Text('Choose file'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text('Any other CSV with song and artist columns works too',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ];

  List<Widget> _progress(ThemeData theme, SharedList list) {
    final scheme = theme.colorScheme;
    final missing = _missing;
    final count = list.songs.length;
    final quiet =
        theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    return [
      Center(
        child: MorphShape(
          from: MaterialShapes.cookie9Sided,
          to: MaterialShapes.circle,
          morphed: missing != null,
          spin: missing == null,
          size: 120,
          color: scheme.primaryContainer,
          child: missing == null
              ? Text('$_done',
                  style: theme.textTheme.headlineMedium
                      ?.copyWith(color: scheme.onPrimaryContainer))
              : AppIcon(Icons.check_rounded,
                  size: 48, color: scheme.onPrimaryContainer),
        ),
      ),
      const SizedBox(height: 20),
      if (missing == null) ...[
        M3EProgressBar(value: _done / count),
        const SizedBox(height: 12),
        Text('Finding $count songs. Keep this open.', style: quiet),
      ] else ...[
        Text('${count - missing.length} of $count songs are in your library',
            style: theme.textTheme.titleMedium),
        if (list.total > count)
          Text('The link only shares the first $count of ${list.total}',
              style: quiet),
        if (missing.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Not found', style: theme.textTheme.titleSmall),
          for (final song in missing.take(50))
            Text('${song.title} by ${song.artist}', style: quiet),
          if (missing.length > 50)
            Text('and ${missing.length - 50} more', style: quiet),
        ],
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ),
      ],
    ];
  }
}
