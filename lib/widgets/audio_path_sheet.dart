import 'package:flutter/material.dart';
import 'package:material_new_shapes/material_new_shapes.dart';
import 'package:provider/provider.dart';

import '../providers/audio_provider.dart';
import '../providers/settings_provider.dart';
import '../services/audio_output.dart';
import '../services/audio_path.dart';
import '../services/cast_service.dart';
import '../services/equalizer.dart';
import '../services/usb_audio.dart';
import 'app_icon.dart';
import 'app_sheet.dart';
import 'fade_rise.dart';
import 'morph_shape.dart';
import 'sheet_handle.dart';

void showAudioPath(BuildContext context, {VoidCallback? onEqualizer}) =>
    showAppSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AudioPathSheet(onEqualizer: onEqualizer),
    );

class AudioPathSheet extends StatefulWidget {
  const AudioPathSheet({super.key, this.onEqualizer});

  final VoidCallback? onEqualizer;

  @override
  State<AudioPathSheet> createState() => _AudioPathSheetState();
}

class _AudioPathSheetState extends State<AudioPathSheet> {
  final _eq = Equalizer.instance;
  String? _output;

  @override
  void initState() {
    super.initState();
    _eq.addListener(_refresh);
    UsbAudio.instance.addListener(_refresh);
    _refresh();
  }

  @override
  void dispose() {
    _eq.removeListener(_refresh);
    UsbAudio.instance.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _refresh() async {
    final detail = await outputDetail().catchError((_) => null);
    if (mounted) setState(() => _output = detail);
  }

  @override
  Widget build(BuildContext context) {
    final audio = context.watch<AudioProvider>();
    final track = audio.currentTrack;
    if (track == null) return const SizedBox.shrink();
    final steps = audioPath(
      track,
      eq: _eq,
      leveling: context.select<SettingsProvider, bool>(
          (settings) => settings.enableReplayGain),
      casting: CastService.instance.isCasting,
      cached: audio.cachedPath,
      shrunk: audio.isShrunk,
      volume: audio.masterVolume,
      tempo: audio.tempoControl,
      outputDetail: _output,
      usb: UsbAudio.instance.live,
    );
    final badge = CastService.instance.isCasting
        ? null
        : fidelity(
            track,
            cached: audio.cachedPath,
            shrunk: audio.isShrunk,
            volume: audio.masterVolume,
            tempo: audio.tempoControl,
            outputDetail: _output,
            usb: UsbAudio.instance.live,
          );
    final changes = steps.where((s) => s.changes).length;
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            sheetHandle(context),
            const SizedBox(height: 12),
            Text('Audio path', style: theme.textTheme.headlineMedium),
            Text(
              switch (changes) {
                0 => 'Kashou plays this song as it is',
                1 => '1 step changes the sound',
                _ => '$changes steps change the sound',
              },
              style: theme.textTheme.bodyLarge
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            if (badge != null) ...[
              _Badge(badge),
              const SizedBox(height: 24),
            ],
            for (final (i, step) in steps.indexed)
              FadeRise(
                index: i,
                child: _Step(
                  step,
                  last: i == steps.length - 1,
                  onTap: step.title == 'Equalizer' ? widget.onEqualizer : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.badge);

  final Fidelity badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final perfect = badge == Fidelity.bitPerfect;
    return Row(
      children: [
        MorphShape(
          from: MaterialShapes.cookie9Sided,
          to: MaterialShapes.sunny,
          morphed: perfect,
          size: 80,
          color: perfect ? scheme.primary : scheme.primaryContainer,
          child: AppIcon(
            switch (badge) {
              Fidelity.bitPerfect => Icons.check_rounded,
              Fidelity.lossless => Icons.graphic_eq_rounded,
              Fidelity.bluetooth => Icons.bluetooth_rounded,
              Fidelity.compressed => Icons.music_note_rounded,
            },
            size: 32,
            color: perfect ? scheme.onPrimary : scheme.onPrimaryContainer,
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(badge.title, style: theme.textTheme.titleLarge),
              Text(badge.detail,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.step, {required this.last, this.onTap});

  final AudioStep step;
  final bool last;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                MorphShape(
                  from: MaterialShapes.circle,
                  to: MaterialShapes.cookie9Sided,
                  morphed: step.changes,
                  size: 52,
                  color:
                      step.changes ? scheme.primary : scheme.secondaryContainer,
                  child: AppIcon(
                    step.icon,
                    color: step.changes
                        ? scheme.onPrimary
                        : scheme.onSecondaryContainer,
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 3,
                      constraints: const BoxConstraints(minHeight: 20),
                      color: scheme.secondaryContainer,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(step.title, style: theme.textTheme.titleMedium),
                    Text(step.detail,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
            ),
            if (onTap != null)
              const Padding(
                padding: EdgeInsets.only(top: 14),
                child: AppIcon(Icons.chevron_right),
              ),
          ],
        ),
      ),
    );
  }
}
