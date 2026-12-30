import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../services/companion_remote/companion_remote_host_controller.dart';
import '../../services/companion_remote/companion_remote_visibility.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/settings_service.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/companion_remote/pairing_code_dialog.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import 'paired_devices_screen.dart';

class PlaybackBehaviorSettingsScreen extends StatelessWidget {
  const PlaybackBehaviorSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isMobile = PlatformDetector.isMobile(context);
    return SettingsPage(
      title: Text(t.settings.behavior),
      children: [
        // Send to and Remote: the switch in its own section, and "receive on this device" in a second one while
        // it is on (a device that can act as a remote host only).
        Builder(
          builder: (context) {
            final profileId = context.read<ActiveProfileProvider>().activeId;
            final shownPref = CompanionRemoteVisibility.prefFor(profileId);
            return SettingsBuilder(
              prefs: [shownPref],
              builder: (context) => SwitchWithOptions(
                title: t.settings.companionRemoteSection,
                description: t.settings.companionRemoteSectionDescription,
                switchRow: PluginGatedSetting(
                  fieldName: ScrunchManagedField.showCompanionRemote,
                  builder: (context) => SettingSwitchTile(
                    pref: shownPref,
                    icon: Symbols.phone_android_rounded,
                    title: t.settings.showCompanionRemote,
                    subtitle: t.settings.showCompanionRemoteDescription,
                    onAfterWrite: (v) {
                      if (!v) unawaited(applyCompanionRemoteServerSetting(context, false));
                    },
                  ),
                ),
                optionsVisible: PlatformDetector.shouldActAsRemoteHost(context) && context.settingsRead(shownPref),
                optionsTitle: t.settings.companionRemoteOptions,
                optionsDescription: t.settings.companionRemoteOptionsDescription,
                options: [
                  PluginGatedSetting(
                    fieldName: ScrunchManagedField.companionRemoteHost,
                    builder: (context) => SettingSwitchTile(
                      pref: CompanionRemoteHost.prefFor(profileId),
                      icon: Symbols.cast_connected_rounded,
                      title: t.settings.companionRemoteServer,
                      subtitle: t.settings.companionRemoteServerDescription,
                      onAfterWrite: (v) => applyCompanionRemoteServerSetting(context, v),
                    ),
                  ),
                  // Feature 77: pairing by code, for servers without Scrunchee Sync.
                  SettingNavigationTile(
                    icon: Symbols.pin_rounded,
                    title: t.companionRemote.pairCode.title,
                    subtitle: t.companionRemote.pairCode.description,
                    onTap: () => PairingCodeDialog.show(context),
                  ),
                  SettingNavigationTile(
                    icon: Symbols.devices_rounded,
                    title: t.companionRemote.pairCode.pairedDevices,
                    subtitle: t.companionRemote.pairCode.pairedDevicesDescription,
                    destinationBuilder: (_) => const PairedDevicesScreen(),
                  ),
                ],
              ),
            );
          },
        ),
        SettingsGroup(
          children: [
            SettingSwitchTile(
              pref: SettingsService.rememberTrackSelections,
              icon: Symbols.bookmark_rounded,
              title: t.settings.rememberTrackSelections,
              subtitle: t.settings.rememberTrackSelectionsDescription,
            ),
            SettingSwitchTile(
              pref: SettingsService.showChapterMarkersOnTimeline,
              icon: Symbols.bookmarks_rounded,
              title: t.settings.showChapterMarkersOnTimeline,
              subtitle: t.settings.showChapterMarkersOnTimelineDescription,
            ),
            if (!isMobile)
              SettingSwitchTile(
                pref: SettingsService.clickVideoTogglesPlayback,
                icon: Symbols.play_pause_rounded,
                title: t.settings.clickVideoTogglesPlayback,
                subtitle: t.settings.clickVideoTogglesPlaybackDescription,
              ),
            SettingSwitchTile(
              pref: SettingsService.showTrailers,
              icon: Symbols.movie_rounded,
              title: t.settings.showTrailers,
              subtitle: t.settings.showTrailersDescription,
            ),
          ],
        ),
      ],
    );
  }
}
