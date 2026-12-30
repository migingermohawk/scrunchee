import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../services/scrob/scrob_picture_mode.dart';
import '../../services/scrob/scrob_tracker.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/settings_service.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/scrob_missing_features_notice.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import 'scrob_connection_settings.dart';
import 'settings_utils.dart';
import 'tracker_capability_settings.dart';

/// scrob's tracker page (Feature 41): its connection (base URL + API key,
/// usually plugin-managed) and what it does. Unlike Trakt/Simkl there's no
/// sign-in, so this page is reachable whether or not it's set up yet.
class ScrobTrackerSettingsScreen extends StatelessWidget {
  const ScrobTrackerSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final profileId = context.watch<ActiveProfileProvider>().activeId;
    final pictureModePref = profileId == null
        ? SettingsService.scrobPictureMode
        : SettingsService.scrobPictureModeForProfile(profileId);
    return SettingsPage(
      title: Text(t.trackers.services.scrob),
      children: [
        SettingsGroup(title: t.trackers.scrobConnectionHeader, children: const [ScrobConnectionSettings()]),
        // Which of Scrunchee's scrob features this server lacks (a stock Scrob); nothing while it has them all.
        const ScrobMissingFeaturesNotice(),
        const SizedBox(height: 8),
        TrackerCapabilitySettings(tracker: ScrobTracker.instance),
        const SizedBox(height: 8),
        // Display only (ScrobPicturesProvider): Scrob's own pictures are never changed.
        PluginGatedSetting(
          fieldName: ScrunchManagedField.jellyfinPicturesForScrob,
          builder: (_) => SettingsGroup(
            title: t.settings.jellyfinPicturesForScrobHeader,
            children: [
              SettingSelectionTile<ScrobPictureMode, ScrobPictureMode>(
                pref: pictureModePref,
                icon: Symbols.account_circle_rounded,
                title: t.settings.jellyfinPicturesForScrob,
                subtitleBuilder: (mode) => '${_modeLabel(mode)} · ${t.settings.jellyfinPicturesForScrobScope}',
                description: t.settings.jellyfinPicturesForScrobDescription,
                options: [
                  for (final mode in ScrobPictureMode.values) DialogOption(value: mode, title: _modeLabel(mode)),
                ],
                decode: (v) => v,
                encode: (v) => v,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  static String _modeLabel(ScrobPictureMode mode) => switch (mode) {
    ScrobPictureMode.off => t.settings.jellyfinPicturesForScrobOff,
    ScrobPictureMode.missing => t.settings.jellyfinPicturesForScrobMissing,
    ScrobPictureMode.always => t.settings.jellyfinPicturesForScrobAlways,
  };
}
