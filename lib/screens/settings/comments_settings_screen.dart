import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../providers/comments_provider.dart';
import '../../providers/scrob_ratings_provider.dart';
import '../../providers/scrob_recommendations_provider.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/settings_service.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import 'scrob_tracker_settings_screen.dart';

/// Open, login-free comments across Trakt/TMDB/scrob (BACKLOG-U5) — its own
/// top-level Integrations entry, per the user's own framing ("in
/// integrations, have a section called comments"), not nested under
/// Trakt's settings screen the way the old Trakt-only comments toggle was.
/// None of the three sources need an account connection to *read*
/// (verified live 2026-09-07); scrob still needs its own base URL/API
/// key/username, entered directly here since there's no other Trakt/TMDB-
/// style "connect" flow for it — see ScrobClient's own doc for why a
/// static key, not OAuth, is the right model.
class CommentsSettingsScreen extends StatelessWidget {
  const CommentsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profileId = context.watch<ActiveProfileProvider>().activeId;
    final showTraktCommentsPref = profileId == null
        ? SettingsService.showTraktComments
        : SettingsService.showTraktCommentsForProfile(profileId);
    final showTmdbCommentsPref = profileId == null
        ? SettingsService.showTmdbComments
        : SettingsService.showTmdbCommentsForProfile(profileId);
    final showScrobCommentsPref = profileId == null
        ? SettingsService.showScrobComments
        : SettingsService.showScrobCommentsForProfile(profileId);
    final showScrobRecommendationsPref = profileId == null
        ? SettingsService.showScrobRecommendations
        : SettingsService.showScrobRecommendationsForProfile(profileId);
    final showScrobFriendsRatingsPref = profileId == null
        ? SettingsService.showScrobFriendsRatings
        : SettingsService.showScrobFriendsRatingsForProfile(profileId);
    return SettingsPage(
      title: Text(t.settings.comments),
      children: [
        // Settings-menu audit (2026-09-08): the only other "friends" feature
        // in the app, Trakt's Friends Activity (Integrations > Trackers >
        // Trakt), lives in a completely different sub-menu with nothing
        // linking the two — a user thinking "I want friend activity" had no
        // way to know both existed. Cross-referenced from both sides.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(t.settings.commentsFriendsCrossReference, style: theme.textTheme.bodySmall),
        ),
        // All five toggles below sync from the plugin under one
        // managed-field name (jf-scrunchee-plugin v1.28.0.0+,
        // ScrunchManagedField.commentsAndRecommendations) - bundled into
        // one PluginGatedSetting rather than five, same reasoning as
        // PlaybackAutoSkipSettingsScreen/AppearanceContentSettingsScreen.
        PluginGatedSetting(
          fieldName: ScrunchManagedField.commentsAndRecommendations,
          builder: (context) => Column(
            children: [
              SettingsGroup(
                children: [
                  SettingSwitchTile(
                    pref: showTraktCommentsPref,
                    icon: Symbols.comment_rounded,
                    title: t.settings.showTraktComments,
                    subtitle: t.settings.showTraktCommentsDescription,
                    onAfterWrite: (_) => context.read<CommentsProvider>().onToggleChanged(),
                  ),
                  SettingSwitchTile(
                    pref: showTmdbCommentsPref,
                    icon: Symbols.comment_rounded,
                    title: t.settings.showTmdbComments,
                    subtitle: t.settings.showTmdbCommentsDescription,
                    onAfterWrite: (_) => context.read<CommentsProvider>().onToggleChanged(),
                  ),
                  SettingSwitchTile(
                    pref: showScrobCommentsPref,
                    icon: Symbols.comment_rounded,
                    title: t.settings.showScrobComments,
                    subtitle: t.settings.showScrobCommentsDescription,
                    onAfterWrite: (_) => context.read<CommentsProvider>().onToggleChanged(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SettingsGroup(
                children: [
                  SettingSwitchTile(
                    pref: showScrobRecommendationsPref,
                    icon: Symbols.recommend_rounded,
                    title: t.settings.showScrobRecommendations,
                    subtitle: t.settings.showScrobRecommendationsDescription,
                    onAfterWrite: (_) => context.read<ScrobRecommendationsProvider>().onToggleChanged(),
                  ),
                  SettingSwitchTile(
                    pref: showScrobFriendsRatingsPref,
                    icon: Symbols.star_rounded,
                    title: t.settings.showScrobFriendsRatings,
                    subtitle: t.settings.showScrobFriendsRatingsDescription,
                    onAfterWrite: (_) => context.read<ScrobRatingsProvider>().onToggleChanged(),
                  ),
                ],
              ),
            ],
          ),
        ),
        // The scrob address and API key are set once, under Trackers, not repeated here.
        SettingsSection(
          title: t.settings.commentsScrobSection,
          description: t.settings.commentsScrobSectionDescription,
          children: [
            SettingNavigationTile(
              icon: Symbols.link_rounded,
              title: t.settings.commentsScrobConnection,
              subtitle: t.settings.commentsScrobConnectionDescription,
              destinationBuilder: (_) => const ScrobTrackerSettingsScreen(),
            ),
          ],
        ),
      ],
    );
  }
}
