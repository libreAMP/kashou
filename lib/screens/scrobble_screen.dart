import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/scrobbler.dart';
import '../utils/toast.dart';
import '../widgets/login_field.dart';
import '../widgets/page_frame.dart';
import '../widgets/section_header.dart';

class ScrobbleScreen extends StatefulWidget {
  const ScrobbleScreen({super.key});

  @override
  State<ScrobbleScreen> createState() => _ScrobbleScreenState();
}

class _ScrobbleScreenState extends State<ScrobbleScreen> {
  final _scrobbler = Scrobbler.instance;
  final _token = TextEditingController();
  final _key = TextEditingController();
  final _secret = TextEditingController();
  String? _asked;
  bool _busy = false;

  @override
  void dispose() {
    _token.dispose();
    _key.dispose();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    setState(() => _busy = true);
    try {
      await work();
    } on ScrobbleError catch (e) {
      showToast(e.message);
    } catch (_) {
      showToast('Something went wrong');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).ignore();

  Future<void> _listenBrainz() async {
    await _scrobbler.connectListenBrainz(_token.text.trim());
    _token.clear();
  }

  Future<void> _askLastFm() async {
    final key = _key.text.trim();
    _asked = await _scrobbler.lastFmToken(key, _secret.text.trim());
    _open('https://www.last.fm/api/auth/?api_key=$key&token=$_asked');
  }

  Future<void> _finishLastFm() async {
    await _scrobbler.connectLastFm(
        _key.text.trim(), _secret.text.trim(), _asked!);
    _asked = null;
    _key.clear();
    _secret.clear();
  }

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'Scrobbling',
      maxWidth: 560,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 120),
          sliver: SliverToBoxAdapter(
            child: ListenableBuilder(
              listenable: _scrobbler,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Sends the title, artist, album and time of songs you finish at least half of. Nothing is sent until you connect.',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 28),
                  const SectionHeader('ListenBrainz'),
                  const SizedBox(height: 12),
                  if (_scrobbler.listenBrainz case final name?)
                    _connected(name, 'lb')
                  else ...[
                    LoginField(_token, 'User token',
                        secret: true, enabled: !_busy),
                    _links('Get your token',
                        'https://listenbrainz.org/settings/', _listenBrainz),
                  ],
                  const SizedBox(height: 32),
                  const SectionHeader('Last.fm'),
                  const SizedBox(height: 12),
                  if (_scrobbler.lastFm case final name?)
                    _connected(name, 'fm')
                  else ...[
                    LoginField(_key, 'API key',
                        enabled: !_busy && _asked == null),
                    const SizedBox(height: 12),
                    LoginField(_secret, 'Shared secret',
                        secret: true, enabled: !_busy && _asked == null),
                    _links(
                        'Get an API key',
                        'https://www.last.fm/api/account/create',
                        _asked == null ? _askLastFm : _finishLastFm,
                        label: _asked == null ? 'Connect' : 'I allowed it'),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _links(String help, String url, Future<void> Function() connect,
          {String label = 'Connect'}) =>
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(onPressed: () => _open(url), child: Text(help)),
            FilledButton(
                onPressed: _busy ? null : () => _run(connect),
                child: Text(label)),
          ],
        ),
      );

  Widget _connected(String name, String service) => Row(
        children: [
          Expanded(child: Text('Connected as $name')),
          OutlinedButton(
            onPressed: () => _scrobbler.disconnect(service),
            child: const Text('Disconnect'),
          ),
        ],
      );
}
