import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../i18n/strings.g.dart';
import '../../services/keyboard_shortcuts_service.dart';
import '../../services/settings_service.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';

class PlaybackSeekTimingSettingsScreen extends StatefulWidget {
  const PlaybackSeekTimingSettingsScreen({super.key});

  @override
  State<PlaybackSeekTimingSettingsScreen> createState() => _PlaybackSeekTimingSettingsScreenState();
}

class _PlaybackSeekTimingSettingsScreenState extends State<PlaybackSeekTimingSettingsScreen> {
  KeyboardShortcutsService? _keyboardService;

  @override
  void initState() {
    super.initState();
    if (KeyboardShortcutsService.isPlatformSupported()) {
      KeyboardShortcutsService.getInstance().then((s) {
        if (mounted) _keyboardService = s;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: Text(t.settings.seekAndTiming),
      children: [
        SettingsGroup(
          children: [
            SettingNumberTile(
              pref: SettingsService.seekTimeSmall,
              icon: Symbols.replay_10_rounded,
              title: t.settings.smallSkipDuration,
              subtitleBuilder: (v) => t.settings.secondsUnit(seconds: v.toString()),
              labelText: t.settings.secondsLabel,
              suffixText: t.settings.secondsShort,
              min: 1,
              max: 120,
              onAfterWrite: (_) => _keyboardService?.refreshFromStorage(),
            ),
            SettingNumberTile(
              pref: SettingsService.seekTimeLarge,
              icon: Symbols.replay_30_rounded,
              title: t.settings.largeSkipDuration,
              subtitleBuilder: (v) => t.settings.secondsUnit(seconds: v.toString()),
              labelText: t.settings.secondsLabel,
              suffixText: t.settings.secondsShort,
              min: 1,
              max: 120,
              onAfterWrite: (_) => _keyboardService?.refreshFromStorage(),
            ),
            SettingNumberTile(
              pref: SettingsService.rewindOnResume,
              icon: Symbols.replay_rounded,
              title: t.settings.rewindOnResume,
              subtitleBuilder: (v) => t.settings.secondsUnit(seconds: v.toString()),
              labelText: t.settings.secondsLabel,
              suffixText: t.settings.secondsShort,
              min: 0,
              max: 10,
            ),
            SettingNumberTile(
              pref: SettingsService.sleepTimerDuration,
              icon: Symbols.bedtime_rounded,
              title: t.settings.defaultSleepTimer,
              subtitleBuilder: (v) => t.settings.minutesUnit(minutes: v.toString()),
              labelText: t.settings.minutesLabel,
              suffixText: t.settings.minutesShort,
              min: 5,
              max: 240,
            ),
            SettingNumberTile(
              pref: SettingsService.maxVolume,
              icon: Symbols.volume_up_rounded,
              title: t.settings.maxVolume,
              subtitleBuilder: (v) => t.settings.maxVolumePercent(percent: v.toString()),
              labelText: t.settings.maxVolumeDescription,
              suffixText: '%',
              min: 100,
              max: 300,
            ),
          ],
        ),
      ],
    );
  }
}
