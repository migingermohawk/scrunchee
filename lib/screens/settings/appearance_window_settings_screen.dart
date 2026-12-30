import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../i18n/strings.g.dart';
import '../../services/settings_service.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';

class AppearanceWindowSettingsScreen extends StatelessWidget {
  const AppearanceWindowSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: Text(t.settings.window),
      children: [
        SettingsGroup(
          children: [
            SettingSwitchTile(
              pref: SettingsService.startInFullscreen,
              icon: Symbols.fullscreen_rounded,
              title: t.settings.startInFullscreen,
              subtitle: t.settings.startInFullscreenDescription,
            ),
            SettingSwitchTile(
              pref: SettingsService.exitFullscreenOnPlayerClose,
              icon: Symbols.fullscreen_exit_rounded,
              title: t.settings.exitFullscreenOnPlayerClose,
              subtitle: t.settings.exitFullscreenOnPlayerCloseDescription,
            ),
          ],
        ),
      ],
    );
  }
}
