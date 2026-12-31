import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_new_shapes/material_new_shapes.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/audio_provider.dart';
import '../services/equalizer.dart';
import '../services/headphones.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../utils/platform.dart';
import '../utils/toast.dart';
import 'adaptive_controls.dart';
import 'app_icon.dart';
import 'app_search_field.dart';
import 'app_sheet.dart';
import 'empty_shape.dart';
import 'eq_graph.dart';
import 'loading_indicator.dart';
import 'm3e_button_group.dart';
import 'm3e_list.dart';
import 'morph_shape.dart';
import 'settings_tiles.dart';
import 'sheet_handle.dart';

void showEqualizer(BuildContext context) {
  if (isDesktop) {
    showWideDialog(
      context,
      (dialogContext) => SizedBox(
        width: double.infinity,
        height: MediaQuery.of(dialogContext).size.height * 0.8,
        child: const EqualizerWidget(),
      ),
      maxWidth: 560,
    );
    return;
  }
  showAppSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      return DraggableScrollableSheet(
        initialChildSize: 0.9,
        minChildSize: 0.5,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scrollController) {
          return EqualizerWidget(controller: scrollController);
        },
      );
    },
  );
}

class EqualizerWidget extends StatefulWidget {
  const EqualizerWidget({super.key, this.controller});

  final ScrollController? controller;

  @override
  State<EqualizerWidget> createState() => _EqualizerWidgetState();
}

class _EqualizerWidgetState extends State<EqualizerWidget> {
  final eq = Equalizer.instance;
  int _band = 5;
  final _chips = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _pick(_band));
  }

  @override
  void dispose() {
    _chips.dispose();
    super.dispose();
  }

  void _pick(int i) {
    if (!mounted) return;
    setState(() => _band = i);
    if (!_chips.hasClients) return;
    _chips.animateTo(
        i / (eq.bands.length - 1) * _chips.position.maxScrollExtent,
        duration: EMotion.medium,
        curve: EMotion.standard);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: usesLiquidGlass(context) ? Colors.transparent : scheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(rLg)),
      clipBehavior: Clip.antiAlias,
      child: ListenableBuilder(
        listenable: eq,
        builder: (context, _) => ListView(
          controller: widget.controller,
          padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + 24),
          children: [
            sheetHandle(context),
            _header(context),
            _graph(context),
            _status(context),
            _presets(context),
            _bandControls(context),
            _headphones(context),
            _tone(context),
            _output(context),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Equalizer',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                Text(
                    [
                      eq.on ? eq.preset ?? 'Custom' : 'Off',
                      if (eq.perOutput && eq.output != null) eq.output,
                    ].join(' · '),
                    style: TextStyle(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          AppSwitch(value: eq.on, onChanged: (v) => eq.change(() => eq.on = v)),
        ],
      ),
    );
  }

  Widget _graph(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = usesLiquidGlass(context);
    return AnimatedContainer(
      duration: EMotion.medium,
      height: 280,
      margin: EdgeInsets.symmetric(horizontal: glass ? 8 : 16),
      decoration: glass
          ? null
          : BoxDecoration(
              color:
                  eq.on ? scheme.primaryContainer : scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(rLg),
            ),
      child: AnimatedOpacity(
        duration: EMotion.fast,
        opacity: eq.comparing ? 0.35 : 1,
        child: EqGraph(
          bands: eq.bands,
          response: eqResponse(eq.filters),
          selected: _band,
          onSelected: _pick,
          onChanged: eq.on
              ? (i, gain) => eq.setBand(i, eq.bands[i].copyWith(gain: gain))
              : null,
        ),
      ),
    );
  }

  Widget _status(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelLarge;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              eq.mayClip
                  ? 'Too loud, may distort'
                  : 'Input ${gainLabel(eq.preamp)} dB',
              style: style?.copyWith(
                  color: eq.mayClip ? scheme.error : scheme.onSurfaceVariant),
            ),
          ),
          if (eq.mayClip)
            _textButton('Fix', () => eq.change(() => eq.manualPreamp = null))
          else
            Listener(
              onPointerDown: eq.on ? (_) => eq.compare(true) : null,
              onPointerUp: (_) => eq.compare(false),
              onPointerCancel: (_) => eq.compare(false),
              child: AnimatedContainer(
                duration: EMotion.fast,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: eq.comparing
                      ? scheme.primary
                      : scheme.onSurface.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(eq.comparing ? 12 : 20),
                ),
                child: Text(
                  'Hold to compare',
                  style: style?.copyWith(
                      color: eq.comparing ? scheme.onPrimary : null),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _textButton(String label, VoidCallback? onTap) =>
      usesLiquidGlass(context)
          ? CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 36),
              onPressed: onTap,
              child: Text(label),
            )
          : TextButton(onPressed: onTap, child: Text(label));

  Widget _presets(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final presets = eq.presets;
    final names = presets.keys.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('Presets', [
          if (eq.preset == null) _textButton('Save', _save),
          if (eq.preset case final name? when !Equalizer.isBuiltIn(name))
            _textButton('Delete', () => eq.deletePreset(name)),
        ]),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: usesLiquidGlass(context)
              ? M3EButtonGroup(
                  labels: names,
                  selected: names.indexOf(eq.preset ?? ''),
                  onSelected: (i) => _use(names[i]),
                )
              : Row(
                  children: [
                    for (final name in names)
                      InkWell(
                        borderRadius: BorderRadius.circular(rMd),
                        onTap: () => _use(name),
                        child: SizedBox(
                          width: 88,
                          height: 96,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              MorphShape(
                                from: MaterialShapes.square,
                                to: MaterialShapes.cookie9Sided,
                                morphed: name == eq.preset,
                                size: 60,
                                color: name == eq.preset
                                    ? scheme.primary
                                    : scheme.secondaryContainer,
                                child: EqThumb(
                                  filters: presets[name]!,
                                  color: name == eq.preset
                                      ? scheme.onPrimary
                                      : scheme.onSecondaryContainer,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  void _use(String name) {
    eq.usePreset(name);
    if (!eq.on) eq.change(() => eq.on = true);
  }

  Widget _title(String title, [List<Widget> actions = const []]) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 12, 4),
        child: SizedBox(
          height: 40,
          child: Row(
            children: [
              Expanded(
                child: Text(title,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ),
              ...actions,
            ],
          ),
        ),
      );

  Future<void> _save() async {
    final name = (await _ask('Save preset', 'Name', 'Save'))?.trim() ?? '';
    if (name.isEmpty) return;
    if (Equalizer.isBuiltIn(name)) return showToast('$name is taken');
    eq.savePreset(name);
  }

  Future<String?> _ask(String title, String hint, String action) {
    final controller = TextEditingController();
    return showAppDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(action),
          ),
        ],
      ),
    );
  }

  Widget _info(String title, List<(IconData, String, String)> rows) =>
      IconButton(
        icon: const AppIcon(Icons.info_outline, size: 22),
        tooltip: 'About ${title.toLowerCase()}',
        onPressed: () => showAppSheet(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => _InfoSheet(title: title, rows: rows),
        ),
      );

  Widget _bandControls(BuildContext context) {
    final band = eq.bands[_band];
    final scheme = Theme.of(context).colorScheme;
    return SettingsSection(
      title: 'Band ${_band + 1}',
      action: _info('Bands', const [
        (
          Icons.touch_app_rounded,
          'Band',
          'Each dot on the graph is a band. Pull it up to hear more of that sound or down to hear less.'
        ),
        (
          Icons.graphic_eq_rounded,
          'Frequency',
          'Which sounds the band changes. Low numbers are bass and high numbers are cymbals.'
        ),
        (
          Icons.unfold_more_rounded,
          'Q',
          'How far it reaches. A low Q also changes nearby sounds. A high Q fixes one small spot.'
        ),
        (
          Icons.show_chart_rounded,
          'Shape',
          'Peak changes sounds around the dot. Low shelf changes everything below it and high shelf everything above it.'
        ),
      ]),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SingleChildScrollView(
              controller: _chips,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: M3EButtonGroup(
                labels: [for (final b in eq.bands) freqLabel(b.freq)],
                selected: _band,
                onSelected: _pick,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Text(soundOf(band.freq),
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: scheme.onSurfaceVariant)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: LayoutBuilder(
                builder: (context, box) => EqThumb(
                  filters: [
                    band.copyWith(gain: band.gain == 0 ? 6 : band.gain)
                  ],
                  size: Size(box.maxWidth, 72),
                  range: 12,
                  color: band.gain == 0 ? scheme.outline : scheme.primary,
                ),
              ),
            ),
          ],
        ),
        _slider('Gain', '${gainLabel(band.gain)} dB', band.gain,
            (v) => eq.setBand(_band, band.copyWith(gain: v)),
            min: -12, max: 12, step: 0.5, centered: true),
        _slider(
          'Frequency',
          '${freqLabel(band.freq)} Hz',
          eqXOf(band.freq),
          (v) => eq.setBand(
              _band, band.copyWith(freq: eqFreqAt(v).roundToDouble())),
        ),
        _slider(
          'Q',
          band.q.toStringAsFixed(2),
          band.q,
          (v) => eq.setBand(_band, band.copyWith(q: v)),
          min: 0.3,
          max: 6,
        ),
        Container(
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: M3EButtonGroup(
              labels: const ['Peak', 'Low shelf', 'High shelf'],
              selected: band.type.index,
              onSelected: (i) =>
                  eq.setBand(_band, band.copyWith(type: FilterType.values[i])),
            ),
          ),
        ),
      ],
    );
  }

  Widget _headphones(BuildContext context) => SettingsSection(
        title: 'Headphones',
        action: _info('Headphones', const [
          (
            Icons.headphones_rounded,
            'Correction',
            'Every headphone makes some sounds too loud or too quiet. This evens yours out using lab measurements.'
          ),
          (
            Icons.graphic_eq_rounded,
            'Works with your bands',
            'It runs under your own bands and presets so you can still shape the sound on top.'
          ),
          (
            Icons.content_paste_rounded,
            'Filters',
            'Ready made settings from headphone sites and forums. If yours is missing from the list, export its equalizer text from squig.link and bring it in here.'
          ),
        ]),
        children: [
          ListTile(
            leading: const AppIcon(Icons.headphones_rounded),
            title: Text(eq.headphone ?? 'Find your headphones'),
            subtitle: Text(eq.headphone == null
                ? 'Corrects their sound with AutoEq'
                : 'Correction is on'),
            trailing: eq.headphone == null
                ? null
                : IconButton(
                    icon: const AppIcon(Icons.close_rounded),
                    tooltip: 'Remove',
                    onPressed: () => eq.setHeadphone(null),
                  ),
            onTap: () => showAppSheet(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              builder: (_) => const _HeadphoneSearch(),
            ),
          ),
          ListTile(
            leading: const AppIcon(Icons.content_paste_rounded),
            title: const Text('Paste filters'),
            subtitle: const Text('From a file or your clipboard'),
            onTap: () => showAppSheet(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              builder: (_) => const _ImportSheet(),
            ),
          ),
        ],
      );

  Widget _tone(BuildContext context) => SettingsSection(
        title: 'Tone',
        action: _info('Tone', const [
          (
            Icons.speaker_rounded,
            'Bass and treble',
            'Quick boost or cut for the low end and the high end.'
          ),
          (
            Icons.swap_horiz_rounded,
            'Stereo width',
            'Pushes left and right further apart or closer. 100% is the original.'
          ),
          (
            Icons.headphones_rounded,
            'Crossfeed',
            'Lets each ear hear a bit of the other side like real speakers. Helps old songs with hard left and right.'
          ),
        ]),
        children: [
          _slider('Bass', '${gainLabel(eq.bass)} dB', eq.bass,
              (v) => eq.change(() => eq.bass = v),
              min: -12, max: 12, step: 0.5, centered: true),
          _slider('Treble', '${gainLabel(eq.treble)} dB', eq.treble,
              (v) => eq.change(() => eq.treble = v),
              min: -12, max: 12, step: 0.5, centered: true),
          if (Equalizer.hasStereo) ...[
            _slider('Stereo width', '${(eq.width * 100).round()}%', eq.width,
                (v) => eq.change(() => eq.width = v),
                max: 2, step: 0.05, centered: true),
            _slider('Crossfeed', '${(eq.crossfeed * 100).round()}%',
                eq.crossfeed, (v) => eq.change(() => eq.crossfeed = v)),
          ],
        ],
      );

  Widget _output(BuildContext context) {
    final audio = context.watch<AudioProvider>();
    final manual = eq.manualPreamp;
    return SettingsSection(
      title: 'Output',
      children: [
        if (eq.output case final name?)
          SettingsSwitchTile(
            icon: Icons.speaker_group_rounded,
            title: 'Switch by device',
            subtitle: eq.perOutput
                ? '$name has its own sound'
                : 'One sound for every device',
            value: eq.perOutput,
            onChanged: (v) => eq.change(() => eq.perOutput = v),
          ),
        SettingsSwitchTile(
          icon: Icons.tune_rounded,
          title: 'Auto preamp',
          subtitle: 'Lowers the input so boosts stay clean',
          value: manual == null,
          onChanged: (v) =>
              eq.change(() => eq.manualPreamp = v ? null : eq.preamp),
        ),
        if (manual != null)
          _slider('Preamp', '${gainLabel(manual)} dB', manual.clamp(-24, 6),
              (v) => eq.change(() => eq.manualPreamp = v),
              min: -24, max: 6, step: 0.5),
        _slider('Volume', '${(audio.masterVolume * 100).round()}%',
            audio.masterVolume, audio.setMasterVolume),
        _slider('Tempo', '${(audio.tempoControl * 100).round()}%',
            audio.tempoControl, audio.setTempoControl,
            min: 0.5, max: 2, step: 0.05),
      ],
    );
  }

  Widget _slider(
      String label, String shown, double value, ValueChanged<double> onChanged,
      {double min = 0, double max = 1, double? step, bool centered = false}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
              Text(shown,
                  style: theme.textTheme.labelLarge
                      ?.copyWith(color: theme.colorScheme.primary)),
            ],
          ),
          SliderTheme(
            data: m3eSliderTheme(context, centered: centered)
                .copyWith(padding: EdgeInsets.zero),
            child: AppSlider(
              value: value.clamp(min, max).toDouble(),
              min: min,
              max: max,
              onChanged: step == null
                  ? onChanged
                  : (v) => onChanged((v / step).round() * step),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoSheet extends StatelessWidget {
  const _InfoSheet({required this.title, required this.rows});

  final String title;
  final List<(IconData, String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shapes = [
      MaterialShapes.cookie9Sided,
      MaterialShapes.clover4Leaf,
      MaterialShapes.pentagon,
      MaterialShapes.sunny,
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            sheetHandle(context),
            const SizedBox(height: 12),
            Text(title, style: theme.textTheme.headlineMedium),
            for (final (i, (icon, name, text)) in rows.indexed)
              Padding(
                padding: const EdgeInsets.only(top: 20),
                child: Row(
                  children: [
                    MorphShape(
                      from: shapes[i % shapes.length],
                      size: 52,
                      color: scheme.secondaryContainer,
                      child: AppIcon(icon, color: scheme.onSecondaryContainer),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: theme.textTheme.titleMedium),
                          Text(text,
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(color: scheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HeadphoneSearch extends StatefulWidget {
  const _HeadphoneSearch();

  @override
  State<_HeadphoneSearch> createState() => _HeadphoneSearchState();
}

class _HeadphoneSearchState extends State<_HeadphoneSearch> {
  late final _all = Headphones.all();
  String _query = '';
  Headphone? _loading;

  Future<void> _pick(Headphone h) async {
    setState(() => _loading = h);
    try {
      final filters = await Headphones.load(h);
      Equalizer.instance.setHeadphone(h.name, filters);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      showToast('Couldnt load ${h.name}');
      if (mounted) setState(() => _loading = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Column(
        children: [
          sheetHandle(context),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Find your headphones',
                  style: Theme.of(context).textTheme.headlineMedium),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: QueryField(
              hint: 'Brand or model',
              autofocus: true,
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: FutureBuilder(
              future: _all,
              builder: (context, snap) {
                if (snap.hasError) {
                  return const EmptyShape(
                    icon: Icons.wifi_off_rounded,
                    title: 'Couldnt load the list',
                    body: 'Check your connection and open this again',
                  );
                }
                final all = snap.data;
                if (all == null) return const Center(child: KashouLoader());
                if (_query.isEmpty) {
                  return SingleChildScrollView(
                    child: EmptyShape(
                      icon: Icons.headphones_rounded,
                      title: '${all.length} measurements',
                      body: 'Headphones, IEMs and earbuds from AutoEq',
                    ),
                  );
                }
                final found = Headphones.search(all, _query);
                if (found.isEmpty) {
                  return SingleChildScrollView(
                    child: EmptyShape(
                      icon: Icons.search_off_rounded,
                      title: 'Not in AutoEq yet',
                      body:
                          'Find it on squig.link, make an equalizer there and bring the text to Paste filters',
                      action: FilledButton.tonal(
                        onPressed: () => launchUrl(
                            Uri.parse('https://squig.link'),
                            mode: LaunchMode.externalApplication),
                        child: const Text('Open squig.link'),
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  padding: EdgeInsets.fromLTRB(
                      16, 0, 16, MediaQuery.viewInsetsOf(context).bottom + 24),
                  itemCount: found.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 2),
                  itemBuilder: (context, i) {
                    final h = found[i];
                    return M3EListRow(
                      slot: i,
                      count: found.length,
                      selected: h == _loading,
                      leading: MorphShape(
                        from: MaterialShapes.circle,
                        to: MaterialShapes.cookie9Sided,
                        morphed: h == _loading,
                        size: 44,
                        color: scheme.secondaryContainer,
                        child: h == _loading
                            ? const KashouLoader(size: 24)
                            : AppIcon(
                                h.path.contains('/over-ear/')
                                    ? Icons.headphones_rounded
                                    : Icons.earbuds_rounded,
                                size: 22,
                                color: scheme.onSecondaryContainer),
                      ),
                      label: h.name,
                      supportingText: 'Measured by ${h.source}',
                      onTap: _loading == null ? () => _pick(h) : null,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ImportSheet extends StatefulWidget {
  const _ImportSheet();

  @override
  State<_ImportSheet> createState() => _ImportSheetState();
}

class _ImportSheetState extends State<_ImportSheet> {
  List<EqFilter> _found = [];
  String _name = '';
  bool _empty = false;

  void _read(String name, String text) => setState(() {
        _name = name;
        _found = parseFilters(text);
        _empty = _found.isEmpty;
      });

  Future<void> _file() async {
    try {
      final picked = await FilePicker.pickFiles(
          type: FileType.custom, allowedExtensions: ['txt']);
      final path = picked.isEmpty ? null : picked.single.path;
      if (path == null) return;
      final name = path.split(RegExp(r'[/\\]')).last;
      final text = await File(path).readAsString();
      if (mounted) _read(name.replaceAll(RegExp(r'\.txt$'), ''), text);
    } catch (_) {
      showToast('Couldnt read that file');
    }
  }

  Future<void> _clipboard() async {
    final text = (await Clipboard.getData('text/plain'))?.text ?? '';
    if (mounted) _read('Pasted filters', text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: AnimatedSize(
          duration: EMotion.medium,
          curve: EMotion.standard,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              sheetHandle(context),
              const SizedBox(height: 12),
              Text('Paste filters', style: theme.textTheme.headlineMedium),
              const SizedBox(height: 4),
              Text(
                _empty
                    ? 'No filters in that text. It should have lines like Filter 1: ON PK Fc 100 Hz Gain 3 dB Q 1'
                    : 'Works with Equalizer APO and AutoEq parametric text',
                style: theme.textTheme.bodyMedium?.copyWith(
                    color: _empty ? scheme.error : scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  _source(Icons.folder_open_rounded, 'File',
                      MaterialShapes.cookie9Sided, _file),
                  const SizedBox(width: 12),
                  _source(Icons.content_paste_rounded, 'Clipboard',
                      MaterialShapes.clover4Leaf, _clipboard),
                ],
              ),
              if (_found.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(rLg),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(color: scheme.onPrimaryContainer)),
                      Text('${_found.length} filters',
                          style: TextStyle(color: scheme.onPrimaryContainer)),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, box) => EqThumb(
                          filters: _found,
                          size: Size(box.maxWidth, 96),
                          range: 15,
                          color: scheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    Equalizer.instance.setHeadphone(_name, _found);
                    Navigator.pop(context);
                  },
                  child: const Text('Use these filters'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _source(
      IconData icon, String label, RoundedPolygon shape, VoidCallback onTap) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Expanded(
      child: Material(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(rLg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(
              children: [
                MorphShape(
                  from: shape,
                  size: 64,
                  color: scheme.secondaryContainer,
                  child: AppIcon(icon, color: scheme.onSecondaryContainer),
                ),
                const SizedBox(height: 12),
                Text(label, style: theme.textTheme.titleMedium),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
