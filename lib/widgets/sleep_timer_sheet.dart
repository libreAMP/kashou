import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/audio_provider.dart';
import 'app_icon.dart';
import 'app_sheet.dart';
import 'sheet_handle.dart';

void showSleepTimerSheet(BuildContext context) {
  final audio = context.read<AudioProvider>();
  final at = audio.sleepAt;
  final active = at != null || audio.sleepAfterTrack;
  final left = at?.difference(DateTime.now()).inMinutes;

  showAppSheet(
    context: context,
    builder: (sheet) {
      Widget option(IconData icon, String label, VoidCallback run) => SheetTile(
            leading: AppIcon(icon),
            title: Text(label),
            onTap: () {
              run();
              Navigator.pop(sheet);
            },
          );
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              sheetHandle(sheet),
              ListTile(
                title: const Text('Sleep timer'),
                subtitle: active
                    ? Text(left == null
                        ? 'Stops after this song'
                        : 'Stops in ${left + 1} min')
                    : null,
              ),
              for (final m in [15, 30, 45, 60])
                option(Icons.bedtime_outlined, '$m minutes',
                    () => audio.sleepIn(Duration(minutes: m))),
              option(Icons.music_note_rounded, 'End of this song',
                  audio.sleepWhenTrackEnds),
              if (active)
                option(Icons.close_rounded, 'Turn off', audio.cancelSleep),
            ],
          ),
        ),
      );
    },
  );
}
