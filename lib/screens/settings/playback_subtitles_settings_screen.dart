import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../i18n/strings.g.dart';
import '../../services/settings_service.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import 'mpv_config_screen.dart';
import 'subtitle_styling_screen.dart';

class PlaybackSubtitlesSettingsScreen extends StatelessWidget {
  const PlaybackSubtitlesSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsBuilder(
      prefs: const [SettingsService.useExoPlayer],
      builder: (context) {
        final exoActive = Platform.isAndroid && SettingsService.instance.read(SettingsService.useExoPlayer);
        return SettingsPage(
          title: Text(t.settings.subtitlesAndConfig),
          children: [
            SettingsGroup(
              children: [
                SettingNavigationTile(
                  icon: Symbols.subtitles_rounded,
                  title: t.settings.subtitleStyling,
                  subtitle: t.settings.subtitleStylingDescription,
                  destinationBuilder: (_) => const SubtitleStylingScreen(),
                ),
                if (!exoActive) _mpvConfigTile(),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _mpvConfigTile() => SettingNavigationTile(
    icon: Symbols.tune_rounded,
    title: t.mpvConfig.title,
    subtitle: t.mpvConfig.description,
    destinationBuilder: (_) => const MpvConfigScreen(),
  );
}
