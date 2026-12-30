import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../services/keyboard_shortcuts_service.dart';
import '../../services/settings_service.dart';
import '../../services/update_service.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../services/scrunch_sync_service.dart';
import 'advanced_settings_screen.dart';
import 'appearance_content_settings_screen.dart';
import 'appearance_display_settings_screen.dart';
import 'appearance_home_screen_settings_screen.dart';
import 'appearance_navigation_settings_screen.dart';
import 'appearance_window_settings_screen.dart';
import 'comments_settings_screen.dart';
import 'connections_settings_screen.dart';
import 'downloads_settings_screen.dart';
import 'integrations_settings_screen.dart';
import 'keyboard_settings_screen.dart';
import 'managed_by_plugin_settings_screen.dart';
import 'playback_auto_skip_settings_screen.dart';
import 'playback_behavior_settings_screen.dart';
import 'playback_player_settings_screen.dart';
import 'playback_seek_timing_settings_screen.dart';
import 'playback_subtitles_settings_screen.dart';
import 'seerr_settings_screen.dart';
import 'settings_search_rows.dart';
import 'tag_rules_settings_screen.dart';
import 'theme_settings_screen.dart';
import 'trackers_settings_screen.dart';
import 'updates_settings_screen.dart';

/// One screen a user can open from Settings (BACKLOG-AA98).
///
/// [keywords] are extra words the search matches (the names of the individual settings on that
/// screen), so "subtitle size" finds the subtitle screen. A test checks every screen in the app
/// is listed here, so nothing becomes unreachable.
class SettingsDestination {
  final String id;
  final IconData icon;
  final String Function() title;
  final String Function() description;
  final WidgetBuilder builder;

  /// Whether this screen is offered on this device and for this person (platform, plugin, build).
  final bool Function(BuildContext context) _available;
  final List<String> keywords;

  /// Changes that should refresh the row's description (for example the Theme summary).
  final Listenable Function()? listenable;

  /// The plugin-managed fields that fill this screen when every row on it is managed. When all of
  /// them are hidden for this person the screen has nothing to show, so it is left out (user,
  /// 2026-10-26: "if anything is managed by the plugin and there are no options visible, the
  /// whole section should disappear").
  final List<String> managedFields;
  final String Function(BuildContext context)? subtitle;

  const SettingsDestination({
    required this.id,
    required this.icon,
    required this.title,
    required this.description,
    required this.builder,
    bool Function(BuildContext context) isAvailable = _always,
    this.keywords = const [],
    this.listenable,
    this.managedFields = const [],
    this.subtitle,
  }) : _available = isAvailable;

  /// Whether this screen is offered here: right device and build, and not entirely plugin-managed.
  bool isAvailable(BuildContext context) =>
      _available(context) && (managedFields.isEmpty || managedFields.any((f) => !_hidden(context, f)));

  static bool _always(BuildContext _) => true;
}

class SettingsSectionDef {
  final String Function() title;
  final String Function() description;
  final List<SettingsDestination> destinations;

  const SettingsSectionDef({required this.title, required this.description, required this.destinations});
}

/// One of the eight areas on the Settings screen. An area with a single destination opens it
/// directly ([direct]); otherwise it opens a page of [sections].
class SettingsAreaDef {
  final String id;
  final IconData icon;
  final String Function() title;
  final String Function() description;
  final List<SettingsSectionDef> sections;
  final SettingsDestination? direct;

  const SettingsAreaDef({
    required this.id,
    required this.icon,
    required this.title,
    required this.description,
    this.sections = const [],
    this.direct,
  });

  Iterable<SettingsDestination> get destinations => direct != null ? [direct!] : sections.expand((s) => s.destinations);

  bool isAvailable(BuildContext context) => destinations.any((d) => d.isAvailable(context));
}

bool _hasPluginManaged(BuildContext context) {
  final profileId = context.read<ActiveProfileProvider>().activeId;
  if (profileId == null) return false;
  return SettingsService.instance.read(SettingsService.scrunchManagedFieldsForProfile(profileId)).isNotEmpty;
}

bool _hidden(BuildContext context, String field) {
  final profileId = context.read<ActiveProfileProvider>().activeId;
  return profileId != null && PluginGatedSetting.isHiddenFor(profileId, field);
}

bool _heroOn(BuildContext c) {
  final id = c.read<ActiveProfileProvider>().activeId;
  final svc = SettingsService.instance;
  return svc.read(id == null ? SettingsService.includeSeerrInHero : SettingsService.includeSeerrInHeroForProfile(id));
}

bool _seerrHasRows(BuildContext c) =>
    !(_hidden(c, ScrunchManagedField.seerrConnection) &&
        _hidden(c, ScrunchManagedField.showSeerrRowsOnHome) &&
        (_hidden(c, ScrunchManagedField.includeSeerrInHero) && !_heroOn(c)) &&
        _hidden(c, ScrunchManagedField.requestLabels));

bool _commentsHasRows(BuildContext c) =>
    !(_hidden(c, ScrunchManagedField.commentsAndRecommendations) &&
        _hidden(c, ScrunchManagedField.scrobBaseUrl) &&
        _hidden(c, ScrunchManagedField.scrobApiKey));

bool _apiKeysHasRows(BuildContext c) {
  final profileId = c.read<ActiveProfileProvider>().activeId;
  final svc = SettingsService.instance;
  final showTrakt = profileId == null
      ? svc.read(SettingsService.showTraktIntegration)
      : svc.read(SettingsService.showTraktIntegrationForProfile(profileId));
  final showSimkl = profileId == null
      ? svc.read(SettingsService.showSimklIntegration)
      : svc.read(SettingsService.showSimklIntegrationForProfile(profileId));
  return !_hidden(c, ScrunchManagedField.tmdbApiKey) ||
      (showTrakt &&
          !(_hidden(c, ScrunchManagedField.traktClientId) && _hidden(c, ScrunchManagedField.traktClientSecret))) ||
      (showSimkl && !_hidden(c, ScrunchManagedField.simklClientId));
}

/// Everything the Settings screen, the area pages and search are built from.
final List<SettingsAreaDef> settingsAreas = [
  SettingsAreaDef(
    id: 'look',
    icon: Symbols.palette_rounded,
    title: () => t.settings.areaLookAndFeel,
    description: () => t.settings.areaLookAndFeelDescription,
    sections: [
      SettingsSectionDef(
        title: () => t.settings.sectionAppearance,
        description: () => t.settings.sectionAppearanceDescription,
        destinations: [
          SettingsDestination(
            id: 'theme',
            icon: Symbols.palette_rounded,
            title: () => t.settings.theme,
            description: () => t.settings.themeSummaryHint,
            builder: (_) => const ThemeSettingsScreen(),
            keywords: const ['dark', 'light', 'colour', 'color', 'plum', 'base style', 'depth', 'glass', 'flat'],
            listenable: () => Listenable.merge([
              SettingsService.instance.listenable(SettingsService.themeMode),
              SettingsService.instance.listenable(SettingsService.themePreset),
              SettingsService.instance.listenable(SettingsService.depthStyle),
            ]),
            subtitle: (_) {
              final svc = SettingsService.instance;
              return ThemeSettingsScreen.summary(
                svc.read(SettingsService.themeMode),
                svc.read(SettingsService.themePreset),
                svc.read(SettingsService.depthStyle),
              );
            },
          ),
          SettingsDestination(
            id: 'display',
            icon: Symbols.grid_view_rounded,
            title: () => t.settings.display,
            description: () => t.settings.displayDescription,
            builder: (_) => const AppearanceDisplaySettingsScreen(),
            keywords: const [
              'language',
              'density',
              'posters',
              'cards',
              'view mode',
              'splash',
              'startup',
              'episode',
              'glow',
              'pop-out',
              'highlight',
              'focus',
            ],
          ),
          SettingsDestination(
            id: 'window',
            icon: Symbols.desktop_windows_rounded,
            title: () => t.settings.window,
            description: () => t.settings.windowDescription,
            builder: (_) => const AppearanceWindowSettingsScreen(),
            isAvailable: (_) => PlatformDetector.isDesktopOS(),
            keywords: const ['fullscreen', 'tray', 'window size'],
          ),
        ],
      ),
      SettingsSectionDef(
        title: () => t.settings.sectionLibrary,
        description: () => t.settings.sectionLibraryDescription,
        destinations: [
          SettingsDestination(
            id: 'content',
            icon: Symbols.tune_rounded,
            title: () => t.settings.content,
            description: () => t.settings.contentDescription,
            builder: (_) => const AppearanceContentSettingsScreen(),
            keywords: const ['episode', 'spoilers', 'badges', 'ratings'],
          ),
          SettingsDestination(
            id: 'tag_rules',
            icon: Symbols.sell_rounded,
            title: () => t.settings.tagRules,
            description: () => t.settings.tagRulesDescription,
            builder: (_) => const TagRulesSettingsScreen(),
            managedFields: const [ScrunchManagedField.tagRules, ScrunchManagedField.mediaSourceBadges],
            keywords: const ['tags', 'labels'],
          ),
        ],
      ),
    ],
  ),
  SettingsAreaDef(
    id: 'home',
    icon: Symbols.home_rounded,
    title: () => t.settings.areaHomeNavigation,
    description: () => t.settings.areaHomeNavigationDescription,
    sections: [
      SettingsSectionDef(
        title: () => t.settings.sectionHomeScreen,
        description: () => t.settings.sectionHomeScreenDescription,
        destinations: [
          SettingsDestination(
            id: 'home_screen',
            icon: Symbols.home_rounded,
            title: () => t.settings.homeScreen,
            description: () => t.settings.homeScreenDescription,
            builder: (_) => const AppearanceHomeScreenSettingsScreen(),
            keywords: const ['continue watching', 'rows', 'order', 'seasonal', 'collections', 'hero'],
          ),
        ],
      ),
      SettingsSectionDef(
        title: () => t.settings.sectionMoving,
        description: () => t.settings.sectionMovingDescription,
        destinations: [
          SettingsDestination(
            id: 'navigation',
            icon: Symbols.navigation_rounded,
            title: () => t.settings.navigation,
            description: () => t.settings.navigationDescription,
            builder: (_) => const AppearanceNavigationSettingsScreen(),
            keywords: const ['sidebar', 'tabs', 'libraries', 'tv mode', 'clock', 'reorder'],
          ),
        ],
      ),
    ],
  ),
  SettingsAreaDef(
    id: 'playback',
    icon: Symbols.play_circle_rounded,
    title: () => t.settings.areaPlayback,
    description: () => t.settings.areaPlaybackDescription,
    sections: [
      SettingsSectionDef(
        title: () => t.settings.sectionPlayer,
        description: () => t.settings.sectionPlayerDescription,
        destinations: [
          SettingsDestination(
            id: 'player',
            icon: Symbols.play_circle_rounded,
            title: () => t.settings.player,
            description: () => t.settings.playerDescription,
            builder: (_) => const PlaybackPlayerSettingsScreen(),
            keywords: const ['hardware decoding', 'backend', 'mpv', 'exoplayer', 'external player', 'buffer'],
          ),
          SettingsDestination(
            id: 'behavior',
            icon: Symbols.settings_suggest_rounded,
            title: () => t.settings.behavior,
            description: () => t.settings.behaviorDescription,
            builder: (_) => const PlaybackBehaviorSettingsScreen(),
            keywords: const [
              'autoplay',
              'next episode',
              'resume',
              'audio',
              'language',
              'remote',
              'send to',
              'pair',
              'pairing code',
            ],
          ),
        ],
      ),
      SettingsSectionDef(
        title: () => t.settings.sectionSubtitles,
        description: () => t.settings.sectionSubtitlesDescription,
        destinations: [
          SettingsDestination(
            id: 'subtitles',
            icon: Symbols.subtitles_rounded,
            title: () => t.settings.subtitlesAndConfig,
            description: () => t.settings.subtitlesAndConfigDescription,
            builder: (_) => const PlaybackSubtitlesSettingsScreen(),
            keywords: const ['subtitle size', 'font', 'colour', 'position', 'mpv config'],
          ),
        ],
      ),
      SettingsSectionDef(
        title: () => t.settings.sectionControls,
        description: () => t.settings.sectionControlsDescription,
        destinations: [
          SettingsDestination(
            id: 'seek',
            icon: Symbols.replay_10_rounded,
            title: () => t.settings.seekAndTiming,
            description: () => t.settings.seekAndTimingDescription,
            builder: (_) => const PlaybackSeekTimingSettingsScreen(),
            keywords: const ['skip back', 'skip forward', 'seconds', 'timing', 'controls hide'],
          ),
          SettingsDestination(
            id: 'auto_skip',
            icon: Symbols.fast_forward_rounded,
            title: () => t.settings.autoSkip,
            description: () => t.settings.autoSkipDescription,
            builder: (_) => const PlaybackAutoSkipSettingsScreen(),
            managedFields: const [ScrunchManagedField.autoSkip],
            keywords: const ['intro', 'credits', 'recap', 'commercial'],
          ),
          SettingsDestination(
            id: 'keyboard',
            icon: Symbols.keyboard_rounded,
            title: () => t.settings.keyboardShortcuts,
            description: () => t.settings.keyboardShortcutsHubDescription,
            builder: (_) => const KeyboardSettingsScreen(),
            isAvailable: (_) => KeyboardShortcutsService.isPlatformSupported(),
            keywords: const ['hotkeys', 'keys', 'shortcuts'],
          ),
        ],
      ),
    ],
  ),
  SettingsAreaDef(
    id: 'downloads',
    icon: Symbols.download_rounded,
    title: () => t.settings.areaDownloads,
    description: () => t.settings.areaDownloadsDescription,
    direct: SettingsDestination(
      id: 'downloads',
      icon: Symbols.download_rounded,
      title: () => t.settings.areaDownloads,
      description: () => t.settings.downloadsHubDescription,
      builder: (_) => const DownloadsSettingsScreen(),
      keywords: const ['offline', 'wifi', 'storage', 'chunks', 'quality'],
    ),
  ),
  SettingsAreaDef(
    id: 'accounts',
    icon: Symbols.hub_rounded,
    title: () => t.settings.areaAccounts,
    description: () => t.settings.areaAccountsDescription,
    sections: [
      SettingsSectionDef(
        title: () => t.settings.sectionServers,
        description: () => t.settings.sectionServersDescription,
        destinations: [
          SettingsDestination(
            id: 'connections',
            icon: Symbols.add_link_rounded,
            title: () => t.connections.sectionTitle,
            description: () => t.settings.connectionsHubDescription,
            builder: (_) => const ConnectionsSettingsScreen(),
            keywords: const ['jellyfin', 'plex', 'server', 'profiles', 'log out', 'add server', 'remove accounts'],
          ),
        ],
      ),
      SettingsSectionDef(
        title: () => t.settings.sectionRequests,
        description: () => t.settings.sectionRequestsDescription,
        destinations: [
          SettingsDestination(
            id: 'seerr',
            icon: Symbols.travel_explore_rounded,
            title: () => t.seerr.sectionTitle,
            description: () => t.seerr.sectionDescription,
            builder: (_) => const SeerrSettingsScreen(),
            isAvailable: _seerrHasRows,
            keywords: const ['seerr', 'overseerr', 'jellyseerr', 'request', 'request button'],
          ),
          SettingsDestination(
            id: 'trackers',
            icon: Symbols.sync_rounded,
            title: () => t.settings.trackers,
            description: () => t.settings.trackersDescription,
            builder: (_) => const TrackersSettingsScreen(),
            keywords: const ['trakt', 'simkl', 'scrobble', 'watch history', 'rate', 'sync'],
          ),
          SettingsDestination(
            id: 'comments',
            icon: Symbols.comment_rounded,
            title: () => t.settings.comments,
            description: () => t.settings.commentsDescription,
            builder: (_) => const CommentsSettingsScreen(),
            isAvailable: _commentsHasRows,
            keywords: const ['reviews', 'recommendations', 'ratings'],
          ),
        ],
      ),
      SettingsSectionDef(
        title: () => t.settings.sectionKeys,
        description: () => t.settings.sectionKeysDescription,
        destinations: [
          SettingsDestination(
            id: 'api_keys',
            icon: Symbols.key_rounded,
            title: () => t.settings.apiKeys,
            description: () => t.settings.apiKeysDescription,
            builder: (_) => const IntegrationsSettingsScreen(),
            isAvailable: _apiKeysHasRows,
            keywords: const ['tmdb', 'client id', 'client secret', 'trakt app', 'simkl app'],
          ),
        ],
      ),
    ],
  ),
  SettingsAreaDef(
    id: 'server',
    icon: Symbols.admin_panel_settings_rounded,
    title: () => t.settings.areaServer,
    description: () => t.settings.areaServerDescription,
    direct: SettingsDestination(
      id: 'managed',
      icon: Symbols.admin_panel_settings_rounded,
      title: () => t.settings.areaServer,
      description: () => t.settings.managedByPluginDescription,
      builder: (_) => const ManagedByPluginSettingsScreen(),
      isAvailable: _hasPluginManaged,
      keywords: const ['plugin', 'managed', 'sync now', 'override', 'server'],
    ),
  ),
  SettingsAreaDef(
    id: 'updates',
    icon: Symbols.system_update_rounded,
    title: () => t.settings.updates,
    description: () => t.settings.updatesHubDescription,
    direct: SettingsDestination(
      id: 'updates',
      icon: Symbols.system_update_rounded,
      title: () => t.settings.updates,
      description: () => t.settings.updatesHubDescription,
      builder: (_) => const UpdatesSettingsScreen(),
      isAvailable: (_) => UpdateService.isUpdateCheckEnabled,
      keywords: const [
        'beta',
        'stable',
        'channel',
        'check for updates',
        'version',
        'sources',
        'forgejo',
        'github',
        'token',
      ],
    ),
  ),
  SettingsAreaDef(
    id: 'advanced',
    icon: Symbols.tune_rounded,
    title: () => t.settings.areaAdvanced,
    description: () => t.settings.areaAdvancedDescription,
    direct: SettingsDestination(
      id: 'advanced',
      icon: Symbols.tune_rounded,
      title: () => t.settings.areaAdvanced,
      description: () => t.settings.advancedHubDescription,
      builder: (_) => const AdvancedSettingsScreen(),
      keywords: const [
        'logs',
        'debug',
        'cache',
        'reset',
        'backup',
        'restore',
        'about',
        'version',
        'build',
        'licences',
        'licenses',
      ],
    ),
  ),
];

/// One search result: a settings page, or a single setting on it ([row]).
class SettingsSearchHit {
  final SettingsAreaDef area;
  final SettingsDestination destination;
  final SettingsRowDef? row;

  const SettingsSearchHit(this.area, this.destination, [this.row]);
}

/// Search over [settingsAreas]: pages by their name, description and keywords, then single settings
/// by name and then by description ([settingsRowsByDestination]). Only screens that are available now
/// are searched, and a setting the plugin hides, or one this device doesn't show, is never found.
List<SettingsSearchHit> searchSettings(BuildContext context, String query) {
  final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return const [];
  final pages = <SettingsSearchHit>[];
  final rows = <SettingsSearchHit>[];
  final described = <SettingsSearchHit>[];
  for (final area in settingsAreas) {
    for (final d in area.destinations) {
      if (!d.isAvailable(context)) continue;
      final hay = '${d.title()} ${d.description()} ${d.keywords.join(' ')} ${area.title()}'.toLowerCase();
      if (words.every(hay.contains)) pages.add(SettingsSearchHit(area, d));
      for (final row in settingsRowsByDestination[d.id] ?? const <SettingsRowDef>[]) {
        if (row.isAvailable != null && !row.isAvailable!(context)) continue;
        final field = row.managedField;
        if (field != null && _hidden(context, field)) continue;
        final rowHay = '${row.title()} ${row.pageTitle?.call() ?? ''}'.toLowerCase();
        if (words.every(rowHay.contains)) {
          rows.add(SettingsSearchHit(area, d, row));
        } else if (words.every('$rowHay ${row.description?.call() ?? ''}'.toLowerCase().contains)) {
          described.add(SettingsSearchHit(area, d, row));
        }
      }
    }
  }
  return [...pages, ...rows, ...described];
}
