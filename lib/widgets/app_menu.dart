import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

typedef MenuAction = (String, SingleActivator?, VoidCallback);

SingleActivator commandKey(LogicalKeyboardKey key,
        {bool shift = false, bool alt = false}) =>
    SingleActivator(key,
        meta: Platform.isMacOS,
        control: !Platform.isMacOS,
        shift: shift,
        alt: alt);

class AppMenu extends StatelessWidget {
  const AppMenu({super.key, required this.menus, required this.child});

  final Map<String, List<MenuAction>> menus;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!Platform.isMacOS) {
      return CallbackShortcuts(
        bindings: {
          for (final (_, key, run) in menus.values.expand((m) => m))
            if (key != null) key: run,
        },
        child: child,
      );
    }
    PlatformMenu system(
            String label, List<PlatformProvidedMenuItemType> items) =>
        PlatformMenu(label: label, menus: [
          for (final type in items) PlatformProvidedMenuItem(type: type),
        ]);
    return PlatformMenuBar(
      menus: [
        system('Kashou', const [
          PlatformProvidedMenuItemType.about,
          PlatformProvidedMenuItemType.hide,
          PlatformProvidedMenuItemType.hideOtherApplications,
          PlatformProvidedMenuItemType.showAllApplications,
          PlatformProvidedMenuItemType.quit,
        ]),
        for (final MapEntry(key: label, value: actions) in menus.entries)
          PlatformMenu(label: label, menus: [
            for (final (name, key, run) in actions)
              PlatformMenuItem(label: name, shortcut: key, onSelected: run),
          ]),
        system('Window', const [
          PlatformProvidedMenuItemType.minimizeWindow,
          PlatformProvidedMenuItemType.zoomWindow,
          PlatformProvidedMenuItemType.toggleFullScreen,
        ]),
      ],
      child: child,
    );
  }
}
