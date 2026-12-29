import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/app_scaffold.dart';

import '../services/ytmusic_service.dart';
import '../utils/platform.dart';
import '../widgets/back_chip.dart';
import '../widgets/art_card.dart';
import '../widgets/loading_indicator.dart';
import 'section_page.dart';

// playlists inside one mood or genre, opened from the explore grid
class MoodCategoryScreen extends StatefulWidget {
  final String title;
  final String params;

  const MoodCategoryScreen({
    super.key,
    required this.title,
    required this.params,
  });

  @override
  State<MoodCategoryScreen> createState() => _MoodCategoryScreenState();
}

class _MoodCategoryScreenState extends State<MoodCategoryScreen> {
  final _ytm = const YtMusicService();
  List<Map<String, dynamic>> _shelves = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final shelves = await _ytm.getMoodCategory(widget.params);
    if (!mounted) return;
    setState(() {
      _shelves = shelves;
      _loading = false;
    });
  }

  void _openPlaylist(Map<String, dynamic> pl) {
    final id = pl['playlistId'] as String?;
    if (id == null) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SectionPage(
        title: pl['title'] as String? ?? widget.title,
        cover: pl['thumbnail'] as String?,
        itemsFuture: _ytm.getPlaylistSongs(id),
        isListView: true,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      appBar: AppBar(
        leading: const BackChip(),
        title: Text(widget.title),
        backgroundColor: Theme.of(context).colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: KashouLoader())
          : _shelves.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Nothing here right now',
                          style: Theme.of(context).textTheme.bodyMedium),
                      TextButton(
                        onPressed: () {
                          setState(() => _loading = true);
                          _load();
                        },
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : isDesktop
                  ? _buildDesktopBody()
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                      itemCount: _shelves.length,
                      itemBuilder: (context, i) => _buildShelf(_shelves[i]),
                    ),
    );
  }

  // on wide windows the shelves are centered in a max-width column and each
  // shelf wraps its cards into as many columns as fit instead of scrolling
  // sideways
  Widget _buildDesktopBody() {
    const maxContentWidth = kPageMaxWidth;
    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontal = constraints.maxWidth > maxContentWidth + 40
            ? (constraints.maxWidth - maxContentWidth) / 2
            : 20.0;
        return ListView.builder(
          padding: EdgeInsets.fromLTRB(horizontal, 12, horizontal, 32),
          itemCount: _shelves.length,
          itemBuilder: (context, i) =>
              _buildShelf(_shelves[i], wrapItems: true),
        );
      },
    );
  }

  Widget _buildShelf(Map<String, dynamic> shelf, {bool wrapItems = false}) {
    final items = (shelf['items'] as List).cast<Map<String, dynamic>>();
    final title = shelf['title'] as String? ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title.isNotEmpty) ...[
          Text(
            title,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
        ],
        if (wrapItems)
          Wrap(
            spacing: 16,
            runSpacing: 24,
            children: [
              for (final item in items)
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: ArtCard(
                    thumbnail: item['thumbnail'] as String?,
                    title: item['title'] as String? ?? '',
                    subtitle: item['subtitle'] as String?,
                    onTap: () => _openPlaylist(item),
                  ),
                ),
            ],
          )
        else
          SizedBox(
            height: ArtCard.heightFor(),
            child: RepaintBoundary(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => ArtCard(
                  thumbnail: items[i]['thumbnail'] as String?,
                  title: items[i]['title'] as String? ?? '',
                  subtitle: items[i]['subtitle'] as String?,
                  onTap: () => _openPlaylist(items[i]),
                ),
              ),
            ),
          ),
        const SizedBox(height: 24),
      ],
    );
  }
}
