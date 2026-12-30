import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_new_shapes/material_new_shapes.dart';
import 'package:provider/provider.dart';

import '../models/track.dart';
import '../providers/audio_provider.dart';
import '../services/subsonic.dart';
import '../theme/app_theme.dart';
import '../utils/toast.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_search_field.dart';
import '../widgets/app_sheet.dart';
import '../widgets/art_card.dart';
import '../widgets/empty_shape.dart';
import '../widgets/loading_indicator.dart';
import '../widgets/m3e_button_group.dart';
import '../widgets/morph_shape.dart';
import '../widgets/page_frame.dart';
import '../widgets/section_header.dart';
import '../widgets/track_list_item.dart';
import 'album_detail_screen.dart';

typedef _Item = Map<String, dynamic>;

class ServerScreen extends StatefulWidget {
  const ServerScreen({super.key});

  @override
  State<ServerScreen> createState() => _ServerScreenState();
}

class _ServerScreenState extends State<ServerScreen> {
  final _server = Subsonic.instance;
  Map<String, Future<List<_Item>>> _shelves = {};
  Future<({List<_Item> albums, List<Track> songs})>? _found;
  Timer? _typing;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _server.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    _typing?.cancel();
    _server.removeListener(_reload);
    super.dispose();
  }

  void _reload() => setState(() {
        _found = null;
        _shelves = !_server.connected
            ? {}
            : {
                'Recently added': _server.albums('newest'),
                'Most played': _server.albums('frequent'),
                'Something random': _server.albums('random'),
                'Playlists': _server.playlists(),
              };
        for (final shelf in _shelves.values) {
          shelf.ignore();
        }
      });

  void _search(String query) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), () {
      setState(() {
        _found = query.isEmpty ? null : (_server.search(query)..ignore());
      });
    });
  }

  Future<void> _open(_Item item, {bool playlist = false}) async {
    if (_opening) return;
    _opening = true;
    try {
      final album = await _server.open(item, playlist: playlist);
      if (!mounted) return;
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => AlbumDetailScreen.album(album: album)));
    } catch (e) {
      showToast('$e');
    } finally {
      _opening = false;
    }
  }

  Future<void> _disconnect() async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Disconnect server?'),
        content: const Text(
            'Your login is removed from this device. Nothing changes on the server.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Disconnect')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final audio = context.read<AudioProvider>();
    if (audio.currentTrack?.isServer ?? false) await audio.stop();
    await _server.disconnect();
  }

  @override
  Widget build(BuildContext context) {
    if (!_server.connected) {
      return const PageFrame(
        title: 'Music server',
        maxWidth: 560,
        slivers: [SliverToBoxAdapter(child: _ConnectForm())],
      );
    }
    return PageFrame(
      title: 'Music server',
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: _reload,
          icon: const AppIcon(Icons.refresh_rounded),
        ),
        IconButton(
          tooltip: 'Disconnect',
          onPressed: _disconnect,
          icon: const AppIcon(Icons.logout_rounded),
        ),
      ],
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child:
                QueryField(hint: 'Search ${_server.host}', onChanged: _search),
          ),
        ),
        if (_found == null)
          SliverList.list(children: [
            for (final MapEntry(:key, :value) in _shelves.entries)
              FutureBuilder(
                future: value,
                builder: (_, snap) => _shelf(key, snap),
              ),
          ])
        else
          FutureBuilder(future: _found, builder: (_, snap) => _results(snap)),
        SliverToBoxAdapter(
            child:
                SizedBox(height: 120 + MediaQuery.paddingOf(context).bottom)),
      ],
    );
  }

  Widget _shelf(String title, AsyncSnapshot<List<_Item>> snap) {
    if (snap.hasError) {
      return title != _shelves.keys.first
          ? const SizedBox.shrink()
          : EmptyShape(
              icon: Icons.wifi_off_rounded,
              title: 'Couldnt load your music',
              body: '${snap.error}',
              action: FilledButton.tonal(
                  onPressed: _reload, child: const Text('Try again')),
            );
    }
    final items = snap.data;
    if (items != null && items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: SectionHeader(title),
        ),
        SizedBox(
          height: ArtCard.heightFor(),
          child: items == null
              ? const Center(child: KashouLoader())
              : _cards(items, playlist: title == 'Playlists'),
        ),
      ],
    );
  }

  Widget _cards(List<_Item> items, {bool playlist = false}) =>
      ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 16),
        itemBuilder: (_, i) => ArtCard(
          thumbnail: _server.coverUrl(items[i]),
          title: '${items[i]['name'] ?? ''}',
          subtitle: playlist
              ? '${items[i]['songCount'] ?? 0} songs'
              : '${items[i]['artist'] ?? ''}',
          onTap: () => _open(items[i], playlist: playlist),
        ),
      );

  Widget _results(
      AsyncSnapshot<({List<_Item> albums, List<Track> songs})> snap) {
    final found = snap.data;
    if (snap.hasError ||
        found != null && found.albums.isEmpty && found.songs.isEmpty) {
      return SliverToBoxAdapter(
        child: EmptyShape(
          icon:
              snap.hasError ? Icons.wifi_off_rounded : Icons.search_off_rounded,
          title: snap.hasError ? 'Search didnt work' : 'Nothing found',
          body: snap.hasError ? '${snap.error}' : 'Try fewer words',
        ),
      );
    }
    if (found == null || snap.connectionState != ConnectionState.done) {
      return const SliverToBoxAdapter(
        child: Padding(
            padding: EdgeInsets.all(48), child: Center(child: KashouLoader())),
      );
    }
    return SliverMainAxisGroup(slivers: [
      if (found.albums.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: SizedBox(
                height: ArtCard.heightFor(), child: _cards(found.albums)),
          ),
        ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.builder(
          itemCount: found.songs.length,
          itemBuilder: (_, i) => TrackListItem(
            track: found.songs[i],
            playlist: found.songs,
            slot: i,
            count: found.songs.length,
          ),
        ),
      ),
    ]);
  }
}

class _ConnectForm extends StatefulWidget {
  const _ConnectForm();

  @override
  State<_ConnectForm> createState() => _ConnectFormState();
}

class _ConnectFormState extends State<_ConnectForm> {
  final _address = TextEditingController();
  final _user = TextEditingController();
  final _secret = TextEditingController();
  int _mode = 0;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    _user.dispose();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final secret = _secret.text;
    if (secret.isEmpty || _mode == 0 && _user.text.trim().isEmpty) {
      return setState(() => _error = 'Fill in every field');
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Subsonic.instance.connect(
          _address.text,
          _mode == 0
              ? Subsonic.passwordAuth(_user.text.trim(), secret)
              : {'apiKey': secret.trim()});
      showToast('Connected');
    } on ServerError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Couldnt save the login');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final open = _address.text.trim().startsWith('http://');
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: MorphShape(
              from: MaterialShapes.cookie9Sided,
              to: MaterialShapes.clover4Leaf,
              morphed: _busy,
              spin: _busy,
              size: 112,
              color: scheme.secondaryContainer,
              child: AppIcon(Icons.dns_rounded,
                  size: 40, color: scheme.onSecondaryContainer),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Stream your own music from Navidrome or any Subsonic server, in full quality.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 24),
          _field(_address, 'Server address',
              hint: 'music.example.com', type: TextInputType.url),
          if (open)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Without https others on this network can see your login',
                style: TextStyle(color: scheme.error),
              ),
            ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: M3EButtonGroup(
              labels: const ['Password', 'API key'],
              selected: _mode,
              onSelected: (i) => setState(() {
                _mode = i;
                _secret.clear();
              }),
            ),
          ),
          const SizedBox(height: 16),
          if (_mode == 0) ...[
            _field(_user, 'Name'),
            const SizedBox(height: 12),
          ],
          _field(_secret, _mode == 0 ? 'Password' : 'API key', secret: true),
          const SizedBox(height: 12),
          Text(
            _error ??
                (_mode == 0
                    ? 'Your password itself is never saved, only a login code made from it'
                    : 'You can revoke a key on the server at any time'),
            style: theme.textTheme.bodyMedium?.copyWith(
                color: _error == null ? scheme.onSurfaceVariant : scheme.error),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 56,
            child: FilledButton(
              onPressed: _busy ? null : _connect,
              child:
                  _busy ? const KashouLoader(size: 28) : const Text('Connect'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(TextEditingController controller, String label,
          {String? hint, TextInputType? type, bool secret = false}) =>
      TextField(
        controller: controller,
        enabled: !_busy,
        obscureText: secret,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: type,
        onChanged: (_) => setState(() => _error = null),
        onSubmitted: secret ? (_) => _connect() : null,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          filled: true,
          border: UnderlineInputBorder(
            borderRadius:
                BorderRadius.circular(usesLiquidGlass(context) ? 14 : 20),
            borderSide: BorderSide.none,
          ),
        ),
      );
}
