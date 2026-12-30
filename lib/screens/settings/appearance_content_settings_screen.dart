import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../services/hide_watched_scope.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/seasonal/seasons.dart';
import '../../services/settings_service.dart';
import '../../services/trackers/tracker_settings.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import 'settings_utils.dart';

/// liveTvDefaultFavorites/hideSpoilers/episodeAction sync from the plugin
/// under one managed-field name (jf-scrunchee-plugin v1.28.0.0+,
/// ScrunchManagedField.contentDefaults) - bundled into one
/// [PluginGatedSetting] rather than three, same reasoning as
/// PlaybackAutoSkipSettingsScreen.
class AppearanceContentSettingsScreen extends StatelessWidget {
  const AppearanceContentSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Watched at build level so the tile can be excluded with a plain `if` —
    // a child that renders SizedBox.shrink() would corrupt the group corners.
    final hasMultipleProfiles = context.watch<ActiveProfileProvider>().hasMultipleProfiles;
    final profileId = context.watch<ActiveProfileProvider>().activeId;
    final liveTvDefaultFavoritesPref = profileId == null
        ? SettingsService.liveTvDefaultFavorites
        : SettingsService.liveTvDefaultFavoritesForProfile(profileId);
    final hideSpoilersPref = profileId == null
        ? SettingsService.hideSpoilers
        : SettingsService.hideSpoilersForProfile(profileId);
    final episodeActionPref = profileId == null
        ? SettingsService.episodeAction
        : SettingsService.episodeActionForProfile(profileId);
    final discoveryRestrictionsPref = profileId == null
        ? SettingsService.discoveryRestrictionsEnabled
        : SettingsService.discoveryRestrictionsEnabledForProfile(profileId);
    return SettingsPage(
      title: Text(t.settings.content),
      children: [
        PluginGatedSetting(
          fieldName: ScrunchManagedField.contentDefaults,
          builder: (context) => SettingsGroup(
            children: [
              SettingSwitchTile(
                pref: liveTvDefaultFavoritesPref,
                icon: Symbols.star_rounded,
                title: t.settings.liveTvDefaultFavorites,
                subtitle: t.settings.liveTvDefaultFavoritesDescription,
              ),
              SettingSwitchTile(
                pref: hideSpoilersPref,
                icon: Symbols.visibility_off_rounded,
                title: t.settings.hideSpoilers,
                subtitle: t.settings.hideSpoilersDescription,
              ),
              _episodeActionSelector(episodeActionPref),
              // Feature 46 / BACKLOG-AA28: was one global on/off (BACKLOG-Y35);
              // now a per-profile scope so Library and Discovery can differ,
              // plugin-managed per user like its siblings.
              SettingSelectionTile<WatchStateScope, WatchStateScope>(
                pref: hideWatchedScopePref(profileId),
                icon: Symbols.visibility_off_rounded,
                title: t.settings.hideWatchedContent,
                subtitleBuilder: (scope) => '${_scopeLabel(scope)} · ${t.settings.hideWatchedScope.description}',
                options: [
                  for (final scope in WatchStateScope.values) DialogOption(value: scope, title: _scopeLabel(scope)),
                ],
                decode: (v) => v,
                encode: (v) => v,
              ),
              SettingSwitchTile(
                pref: hideNotInterestedEverywherePref(profileId),
                icon: Symbols.block_rounded,
                title: t.settings.hideNotInterestedEverywhere,
                subtitle: t.settings.hideNotInterestedEverywhereDescription,
              ),
              // BACKLOG-X4 follow-up (2026-10-12, real-device ask): the
              // on/off switch is plugin-managed now (server default +
              // per-user override), so it joins this gated group - hidden
              // while the plugin supplies it, like its siblings.
              SettingSwitchTile(
                pref: discoveryRestrictionsPref,
                icon: Symbols.shield_rounded,
                title: t.settings.discoveryRestrictions,
                subtitle: t.settings.discoveryRestrictionsDescription,
              ),
            ],
          ),
        ),
        // Feature 48 / BACKLOG-AA31: plugin-managed per user (server
        // default + override) under their own managed field; the season list
        // itself is only set on the plugin page.
        PluginGatedSetting(
          fieldName: ScrunchManagedField.seasonal,
          builder: (context) => SettingsGroup(
            children: [
              SettingSwitchTile(
                pref: seasonalRowsPref(profileId),
                icon: Symbols.event_rounded,
                title: t.settings.seasonalRows,
                subtitle: t.settings.seasonalRowsDescription,
              ),
              SettingSwitchTile(
                pref: seasonalRequestRowsPref(profileId),
                icon: Symbols.celebration_rounded,
                title: t.settings.seasonalRequestRows,
                subtitle: t.settings.seasonalRequestRowsDescription,
              ),
              SettingSwitchTile(
                pref: seasonalEffectsPref(profileId),
                icon: Symbols.ac_unit_rounded,
                title: t.settings.seasonalEffects,
                subtitle: t.settings.seasonalEffectsDescription,
              ),
            ],
          ),
        ),
        SettingsGroup(
          children: [
            if (hasMultipleProfiles)
              SettingSwitchTile(
                pref: SettingsService.requireProfileSelectionOnOpen,
                icon: Symbols.person_rounded,
                title: t.settings.requireProfileSelectionOnOpen,
                subtitle: t.settings.requireProfileSelectionOnOpenDescription,
              ),
            SettingSwitchTile(
              pref: SettingsService.autoHidePerformanceOverlay,
              icon: Symbols.speed_rounded,
              title: t.settings.autoHidePerformanceOverlay,
              subtitle: t.settings.autoHidePerformanceOverlayDescription,
            ),
          ],
        ),
      ],
    );
  }

  static String _scopeLabel(WatchStateScope scope) => switch (scope) {
    WatchStateScope.off => t.settings.hideWatchedScope.off,
    WatchStateScope.library => t.settings.hideWatchedScope.library,
    WatchStateScope.discovery => t.settings.hideWatchedScope.discovery,
    WatchStateScope.both => t.settings.hideWatchedScope.both,
  };

  Widget _episodeActionSelector(Pref<EpisodeAction> pref) => SettingSelectionTile<EpisodeAction, EpisodeAction>(
    pref: pref,
    icon: Symbols.tv_rounded,
    title: t.settings.episodeAction,
    options: [
      DialogOption(value: EpisodeAction.play, title: t.settings.episodePlay),
      DialogOption(value: EpisodeAction.details, title: t.settings.episodeDetails),
    ],
    decode: (v) => v,
    encode: (v) => v,
  );
}
