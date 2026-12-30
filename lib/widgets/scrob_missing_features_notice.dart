import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../i18n/strings.g.dart';
import '../profiles/active_profile_provider.dart';
import '../providers/scrob_profile_provider.dart';
import '../providers/scrob_ratings_provider.dart';
import '../providers/scrob_recommendations_provider.dart';
import '../services/scrob/scrob_capabilities.dart';
import '../services/settings_service.dart';
import 'app_icon.dart';
import 'setting_tile.dart';
import 'settings_builder.dart';
import 'settings_section.dart';

/// Where the Scrunchee fork of scrob is published.
const scrobForkUrl = 'https://github.com/migingermohawk/scrob';

/// Says which of Scrunchee's scrob features the connected server turned out not to have (it is a stock
/// scrob, not the Scrunchee fork), what each one does, and offers to ask the server again. Shows
/// nothing at all while nothing is missing, so it never appears for the fork or before a feature has
/// been tried.
class ScrobMissingFeaturesNotice extends StatelessWidget {
  const ScrobMissingFeaturesNotice({super.key});

  static (IconData, String, String) _describe(ScrobFeature f) => switch (f) {
    ScrobFeature.recommendations => (
      Symbols.auto_awesome_rounded,
      t.settings.scrobMissingRecommendations,
      t.settings.scrobMissingRecommendationsDescription,
    ),
    ScrobFeature.watchedIds => (
      Symbols.visibility_off_rounded,
      t.settings.scrobMissingWatchedIds,
      t.settings.scrobMissingWatchedIdsDescription,
    ),
    ScrobFeature.watchers => (
      Symbols.groups_rounded,
      t.settings.scrobMissingWatchers,
      t.settings.scrobMissingWatchersDescription,
    ),
    ScrobFeature.friendRatings => (
      Symbols.star_rounded,
      t.settings.scrobMissingFriendRatings,
      t.settings.scrobMissingFriendRatingsDescription,
    ),
    ScrobFeature.followLists => (
      Symbols.group_rounded,
      t.settings.scrobMissingFollowLists,
      t.settings.scrobMissingFollowListsDescription,
    ),
    ScrobFeature.commentWrite => (
      Symbols.comment_rounded,
      t.settings.scrobMissingCommentWrite,
      t.settings.scrobMissingCommentWriteDescription,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final profileId = context.read<ActiveProfileProvider>().activeId;
    final urlPref = profileId == null
        ? SettingsService.scrobBaseUrl
        : SettingsService.scrobBaseUrlForProfile(profileId);
    return SettingsBuilder(
      prefs: [urlPref],
      builder: (context) {
        final baseUrl = context.settingsRead(urlPref);
        return ListenableBuilder(
          listenable: ScrobCapabilities.instance,
          builder: (context, _) {
            final missing = baseUrl.isEmpty ? const <ScrobFeature>[] : ScrobCapabilities.instance.missing(baseUrl);
            return SettingsSection(
              title: t.settings.scrobMissingTitle,
              description: t.settings.scrobMissingDescription,
              children: [
                if (missing.isNotEmpty) ...[
                  for (final feature in missing) _row(feature),
                  SettingNavigationTile(
                    icon: Symbols.refresh_rounded,
                    title: t.settings.scrobMissingCheckAgain,
                    subtitle: t.settings.scrobMissingCheckAgainDescription,
                    onTap: () => _checkAgain(context, baseUrl),
                  ),
                  SettingNavigationTile(
                    icon: Symbols.open_in_new_rounded,
                    title: t.settings.scrobMissingGetFork,
                    subtitle: t.settings.scrobMissingGetForkDescription,
                    onTap: () => launchUrl(Uri.parse(scrobForkUrl), mode: LaunchMode.externalApplication),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }

  Widget _row(ScrobFeature feature) {
    final (icon, title, description) = _describe(feature);
    return ListTile(leading: AppIcon(icon, fill: 1), title: Text(title), subtitle: Text(description));
  }

  /// Forget what was learned, and let the rows that were hidden try again.
  void _checkAgain(BuildContext context, String baseUrl) {
    ScrobCapabilities.instance.forget(baseUrl);
    context.read<ScrobRecommendationsProvider>().onToggleChanged();
    context.read<ScrobRatingsProvider>().onToggleChanged();
    context.read<ScrobProfileProvider>().onToggleChanged();
  }
}
