import 'package:flutter/cupertino.dart' show CupertinoButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_new_shapes/material_new_shapes.dart';
import 'package:provider/provider.dart';

import '../providers/audio_provider.dart';
import '../services/equalizer.dart';
import '../services/headphones.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../utils/toast.dart';
import 'adaptive_controls.dart';
import 'app_icon.dart';
import 'app_sheet.dart';
import 'eq_graph.dart';
import 'loading_indicator.dart';
import 'm3e_button_group.dart';
import 'morph_shape.dart';
import 'settings_tiles.dart';
import 'sheet_handle.dart';

class EqualizerWidget extends StatefulWidget {
  const EqualizerWidget({super.key, this.controller});

  final ScrollController? controller;

  @override
  State<EqualizerWidget> createState() => _EqualizerWidgetState();
}

class _EqualizerWidgetState extends State<EqualizerWidget> {
  final eq = Equalizer.instance;
  int _band = 5;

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
                Text(eq.on ? eq.preset ?? 'Custom' : 'Off',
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
          onSelected: (i) => setState(() => _band = i),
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

  Future<String?> _ask(String title, String hint, String action,
      {int lines = 1}) {
    final controller = TextEditingController();
    return showAppDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: lines,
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

  Widget _bandControls(BuildContext context) {
    final band = eq.bands[_band];
    return SettingsSection(
      title: 'Band ${_band + 1}',
      children: [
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
            subtitle: const Text('Equalizer APO or AutoEq text'),
            onTap: _paste,
          ),
        ],
      );

  Future<void> _paste() async {
    final text = (await Clipboard.getData('text/plain'))?.text ?? '';
    var filters = parseFilters(text);
    if (filters.isEmpty) {
      final typed = await _ask(
          'Paste filters', 'Filter 1: ON PK Fc 100 Hz Gain 3 dB Q 1', 'Use',
          lines: 6);
      if (typed == null) return;
      filters = parseFilters(typed);
    }
    if (filters.isEmpty) return showToast('No filters in that text');
    eq.setHeadphone('Pasted filters', filters);
    showToast('${filters.length} filters added');
  }

  Widget _tone(BuildContext context) => SettingsSection(
        title: 'Tone',
        children: [
          _slider('Bass', '${gainLabel(eq.bass)} dB', eq.bass,
              (v) => eq.change(() => eq.bass = v),
              min: -12, max: 12, step: 0.5),
          _slider('Treble', '${gainLabel(eq.treble)} dB', eq.treble,
              (v) => eq.change(() => eq.treble = v),
              min: -12, max: 12, step: 0.5),
          if (Equalizer.hasStereo) ...[
            _slider('Stereo width', '${(eq.width * 100).round()}%', eq.width,
                (v) => eq.change(() => eq.width = v),
                max: 2, step: 0.05),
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
      {double min = 0, double max = 1, double? step}) {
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
            data: m3eSliderTheme(context),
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
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Column(
        children: [
          sheetHandle(context),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Search headphones'),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
          ),
          Expanded(
            child: FutureBuilder(
              future: _all,
              builder: (context, snap) {
                if (snap.hasError) {
                  return const Center(child: Text('Couldnt load the list'));
                }
                final all = snap.data;
                if (all == null) return const Center(child: KashouLoader());
                final found = Headphones.search(all, _query);
                if (found.isEmpty) {
                  return const Center(child: Text('Nothing found'));
                }
                return ListView.builder(
                  padding: EdgeInsets.only(
                      bottom: MediaQuery.viewInsetsOf(context).bottom + 24),
                  itemCount: found.length,
                  itemBuilder: (context, i) => ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    title: Text(found[i].name),
                    subtitle: Text('AutoEq, measured by ${found[i].source}'),
                    trailing: found[i] == _loading
                        ? const SizedBox.square(
                            dimension: 28, child: KashouLoader())
                        : null,
                    onTap: _loading == null ? () => _pick(found[i]) : null,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
