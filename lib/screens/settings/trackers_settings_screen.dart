import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../providers/discover_watched_cache.dart';
import '../../providers/trackers_provider.dart';
import '../../providers/trakt_account_provider.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/settings_service.dart';
import '../../services/trackers/default_tracker.dart';
import '../../services/trackers/tracker_constants.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/centred_sliver.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_section.dart';
import '../../services/scrob/scrob_tracker.dart';
import 'scrob_tracker_settings_screen.dart';
import 'settings_utils.dart';
import 'tracker_settings_screen.dart';
import 'trakt_settings_screen.dart';

/// Unified hub for all watch-progress trackers: scrob, Trakt, Simkl. Each row opens
/// its service-specific settings screen.
///
/// Whether each row shows at all is plugin-syncable (jf-scrunchee-plugin
/// v1.25.0.0+, "Trackers visibility" - real request: reduce clutter for a
/// person on the server with no use for either tracker). The two toggles below
/// control that independently of connection state - a hidden row's own
/// account, if any, stays connected in the background, it's just not shown
/// here to tap into.
class TrackersSettingsScreen extends StatelessWidget {
  const TrackersSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<ActiveProfileProvider>(
      builder: (context, activeProfile, _) {
        final profileId = activeProfile.activeId;
        final showTraktPref = profileId == null
            ? SettingsService.showTraktIntegration
            : SettingsService.showTraktIntegrationForProfile(profileId);
        final showSimklPref = profileId == null
            ? SettingsService.showSimklIntegration
            : SettingsService.showSimklIntegrationForProfile(profileId);

        return FocusedScrollScaffold(
          maxContentWidth: settingsMaxContentWidth,
          title: Text(t.trackers.title),
          slivers: [
            SliverList(
              delegate: SliverChildListDelegate([
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Text(
                    t.trackers.hubSubtitle,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ),
                SettingsGroup(
                  children: [
                    PluginGatedSetting(
                      fieldName: ScrunchManagedField.showTraktIntegration,
                      builder: (context) => SettingSwitchTile(
                        pref: showTraktPref,
                        icon: Symbols.visibility_rounded,
                        title: t.settings.showTraktIntegration,
                        subtitle: t.settings.showTraktIntegrationDescription,
                      ),
                    ),
                    PluginGatedSetting(
                      fieldName: ScrunchManagedField.showSimklIntegration,
                      builder: (context) => SettingSwitchTile(
                        pref: showSimklPref,
                        icon: Symbols.visibility_rounded,
                        title: t.settings.showSimklIntegration,
                        subtitle: t.settings.showSimklIntegrationDescription,
                      ),
                    ),
                  ],
                ),
                SettingsBuilder(
                  prefs: [showTraktPref, showSimklPref],
                  builder: (context) {
                    final showTrakt = context.settingsRead(showTraktPref);
                    final showSimkl = context.settingsRead(showSimklPref);
                    return SettingsGroup(
                      children: [_scrob(profileId), if (showTrakt) _trakt(), if (showSimkl) _simkl()],
                    );
                  },
                ),
                // Feature 42 / BACKLOG-AA34.
                PluginGatedSetting(
                  fieldName: ScrunchManagedField.defaultTracker,
                  builder: (context) => SettingsGroup(children: [_DefaultTrackerTile(profileId: profileId)]),
                ),
                const SizedBox(height: 24),
              ]),
            ),
          ],
        );
      },
    );
  }

  /// scrob has no sign-in — configured by base URL + API key (usually
  /// plugin-synced), so its row always opens its page.
  Widget _scrob(String? profileId) => SettingsBuilder(
    prefs: [
      profileId == null ? SettingsService.scrobBaseUrl : SettingsService.scrobBaseUrlForProfile(profileId),
      profileId == null ? SettingsService.scrobApiKey : SettingsService.scrobApiKeyForProfile(profileId),
    ],
    builder: (context) => ListTile(
      leading: const _TrackerLogo('assets/scrob_mark.png'),
      title: Text(t.trackers.services.scrob),
      subtitle: Text(ScrobTracker.instance.isConnected ? t.trackers.scrobConfigured : t.trackers.scrobNotSetUp),
      trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ScrobTrackerSettingsScreen())),
    ),
  );

  Widget _trakt() => Consumer<TraktAccountProvider>(
    builder: (context, account, _) => _TrackerHubRow(
      leading: const _TrackerLogo('assets/trakt_circlemark.svg'),
      title: t.trakt.title,
      username: account.isConnected ? account.username : null,
      onTap: () {
        if (account.isConnected) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => const TraktSettingsScreen()));
        } else {
          startTraktConnection(context);
        }
      },
    ),
  );

  Widget _simkl() => Consumer<TrackersProvider>(
    builder: (context, account, _) => _TrackerHubRow(
      leading: const _TrackerLogo('assets/simkl_mark.svg'),
      title: t.trackers.services.simkl,
      username: account.isSimklConnected ? account.simklUsername : null,
      onTap: () {
        if (account.isSimklConnected) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => TrackerSettingsScreen(config: TrackerConfig.simkl())),
          );
        } else {
          startSimklConnection(context);
        }
      },
    ),
  );
}

/// Feature 42 / BACKLOG-AA34: which tracker Discovery reads watched titles
/// back from. Picking one widens its watch-state scope to Discovery and
/// moves Discovery's own marked-watched list into it.
class _DefaultTrackerTile extends StatelessWidget {
  final String? profileId;

  const _DefaultTrackerTile({required this.profileId});

  String _label(TrackerService? service) {
    if (service == null) return t.trackers.defaultTrackerNone;
    final tracker = DefaultTracker.candidates.where((c) => c.service == service).firstOrNull;
    if (tracker == null) return service.name;
    return tracker.isConnected
        ? tracker.displayName
        : t.trackers.defaultTrackerNotConnected(service: tracker.displayName);
  }

  Future<void> _pick(BuildContext context, TrackerService? current) async {
    final picked = await showSelectionDialog<String>(
      context: context,
      title: t.trackers.defaultTracker,
      options: [
        DialogOption(value: '', title: t.trackers.defaultTrackerNone),
        for (final tracker in DefaultTracker.candidates)
          DialogOption(value: tracker.service.name, title: _label(tracker.service)),
      ],
      currentValue: current?.name ?? '',
    );
    if (picked == null || !context.mounted) return;
    final service = TrackerService.values.where((s) => s.name == picked).firstOrNull;
    if (service == current) return;
    final cache = context.read<DiscoverWatchedCache?>();
    await DefaultTracker.choose(profileId, service);
    if (service == null || cache == null) return;
    final moved = await cache.useDefaultTracker();
    if (moved > 0 && context.mounted) {
      showSuccessSnackBar(context, t.trackers.defaultTrackerMoved(count: moved, service: _label(service)));
    }
  }

  @override
  Widget build(BuildContext context) => SettingsBuilder(
    prefs: [DefaultTracker.pref(profileId)],
    builder: (context) {
      context.settingsRead(DefaultTracker.pref(profileId));
      final current = DefaultTracker.chosen(profileId);
      return ListTile(
        leading: const AppIcon(Symbols.visibility_off_rounded, fill: 1),
        title: Text(t.trackers.defaultTracker),
        subtitle: Text('${_label(current)}\n${t.trackers.defaultTrackerDescription}'),
        trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
        onTap: () => _pick(context, current),
      );
    },
  );
}

class _TrackerHubRow extends StatelessWidget {
  final Widget leading;
  final String title;

  /// Non-null when connected. When null, the subtitle shows "Not connected".
  final String? username;

  final VoidCallback onTap;

  const _TrackerHubRow({required this.leading, required this.title, required this.username, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: leading,
      title: Text(title),
      subtitle: Text(username != null ? t.trackers.connectedAs(username: username!) : t.trackers.notConnected),
      trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
      onTap: onTap,
    );
  }
}

/// 24x24 SVG logo driven by [IconTheme]. Uses [SvgTheme.currentColor] so SVGs
/// with multiple explicit fills (one part keeping a fixed brand color while
/// the rest follows the theme) render correctly alongside single-color
/// wordmarks.
class _TrackerLogo extends StatelessWidget {
  final String asset;
  const _TrackerLogo(this.asset);

  @override
  Widget build(BuildContext context) {
    if (!asset.endsWith('.svg')) return Image.asset(asset, width: 24, height: 24);
    final color = IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface;
    return SvgPicture.asset(asset, width: 24, height: 24, theme: SvgTheme(currentColor: color));
  }
}
