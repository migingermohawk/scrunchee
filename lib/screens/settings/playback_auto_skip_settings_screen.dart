import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/settings_service.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';

/// All six fields here sync from the plugin under one managed-field name
/// (jf-scrunchee-plugin v1.26.0.0+, ScrunchManagedField.autoSkip) - a
/// person on the server changing this almost always wants to change it as a
/// unit, so they're gated together in one [PluginGatedSetting] rather than
/// six independent ones, and the "Managed by Plugin" screen shows one row
/// for all six instead of six.
class PlaybackAutoSkipSettingsScreen extends StatelessWidget {
  const PlaybackAutoSkipSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<ActiveProfileProvider>(
      builder: (context, activeProfile, _) {
        final profileId = activeProfile.activeId;
        final autoSkipIntroPref = profileId == null
            ? SettingsService.autoSkipIntro
            : SettingsService.autoSkipIntroForProfile(profileId);
        final autoSkipCreditsPref = profileId == null
            ? SettingsService.autoSkipCredits
            : SettingsService.autoSkipCreditsForProfile(profileId);
        final forceSkipMarkerFallbackPref = profileId == null
            ? SettingsService.forceSkipMarkerFallback
            : SettingsService.forceSkipMarkerFallbackForProfile(profileId);
        final autoSkipDelayPref = profileId == null
            ? SettingsService.autoSkipDelay
            : SettingsService.autoSkipDelayForProfile(profileId);
        final introPatternPref = profileId == null
            ? SettingsService.introPattern
            : SettingsService.introPatternForProfile(profileId);
        final creditsPatternPref = profileId == null
            ? SettingsService.creditsPattern
            : SettingsService.creditsPatternForProfile(profileId);

        return SettingsPage(
          title: Text(t.settings.autoSkip),
          children: [
            PluginGatedSetting(
              fieldName: ScrunchManagedField.autoSkip,
              builder: (context) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SettingsSection(
                    title: t.settings.autoSkipSection,
                    description: t.settings.autoSkipSectionDescription,
                    children: [
                      SettingSwitchTile(
                        pref: autoSkipIntroPref,
                        icon: Symbols.fast_forward_rounded,
                        title: t.settings.autoSkipIntro,
                        subtitle: t.settings.autoSkipIntroDescription,
                      ),
                      SettingSwitchTile(
                        pref: autoSkipCreditsPref,
                        icon: Symbols.skip_next_rounded,
                        title: t.settings.autoSkipCredits,
                        subtitle: t.settings.autoSkipCreditsDescription,
                      ),
                    ],
                  ),
                  SettingsSection(
                    title: t.settings.autoSkipFineTuning,
                    description: t.settings.autoSkipFineTuningDescription,
                    children: [
                      SettingSwitchTile(
                        pref: forceSkipMarkerFallbackPref,
                        icon: Symbols.tune_rounded,
                        title: t.settings.forceSkipMarkerFallback,
                        subtitle: t.settings.forceSkipMarkerFallbackDescription,
                      ),
                      SettingNumberTile(
                        pref: autoSkipDelayPref,
                        icon: Symbols.timer_rounded,
                        title: t.settings.autoSkipDelay,
                        subtitleBuilder: (v) => t.settings.autoSkipDelayDescription(seconds: v.toString()),
                        labelText: t.settings.secondsLabel,
                        suffixText: t.settings.secondsShort,
                        min: 1,
                        max: 30,
                      ),
                      SettingRegexTile(
                        pref: introPatternPref,
                        icon: Symbols.match_case_rounded,
                        title: t.settings.introPattern,
                        subtitle: t.settings.introPatternDescription,
                        defaultValue: SettingsService.defaultIntroPattern,
                      ),
                      SettingRegexTile(
                        pref: creditsPatternPref,
                        icon: Symbols.match_case_rounded,
                        title: t.settings.creditsPattern,
                        subtitle: t.settings.creditsPatternDescription,
                        defaultValue: SettingsService.defaultCreditsPattern,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
