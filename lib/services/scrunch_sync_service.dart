import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../connection/request_service_connection.dart';
import '../connection/request_service_registry.dart';
import '../media/library_tab_type.dart';
import '../navigation/navigation_tabs.dart';
import '../profiles/profile_request_service_registry.dart';
import '../providers/comments_provider.dart';
import '../providers/seerr_provider.dart';
import '../utils/app_logger.dart';
import '../utils/media_label_matcher.dart';
import '../providers/scrob_recommendations_provider.dart';
import 'plugin_services_route.dart';
import 'hide_watched_scope.dart';
import 'home_row_order.dart';
import 'navigation_style.dart';
import 'downloads_availability.dart';
import 'request_labels.dart';
import 'tag_rules.dart';
import 'row_item_limit.dart';
import 'jellyfin_client.dart';
import 'scrunch_sync_client.dart';
import 'seasonal/seasons.dart';
import 'seerr_auto_connect_service.dart';
import 'companion_remote/companion_remote_server_keys.dart';
import 'companion_remote/companion_remote_visibility.dart';
import '../focus/focus_pop_out_size.dart';
import 'scrob/scrob_picture_mode.dart';
import 'search/search_page_settings.dart';
import 'settings_service.dart';
import '../navigation/content_pages.dart';
import 'update_channel.dart';
import 'trackers/default_tracker.dart';
import 'trackers/tracker_constants.dart';
import 'trackers/tracker_settings.dart';
import 'tagged_collection_filter.dart';

/// BACKLOG-U10: canonical names for everything a Scrunchee Sync Jellyfin
/// plugin (BACKLOG-G1) can manage, used as the vocabulary for
/// [SettingsService.scrunchManagedFieldsForProfile]/
/// [SettingsService.scrunchFieldOverridesForProfile] and the "Managed by
/// Plugin" settings page. Grouped only where the underlying sub-fields have
/// no independent isNotEmpty signal and are always written together
/// ([mediaSourceBadges], [collectionRows], [seerrConnection]) — everything
/// else matches [ScrunchSyncKeys]' own per-field isNotEmpty gating 1:1.
class ScrunchManagedField {
  static const scrobApiKey = 'scrobApiKey';
  static const scrobUsername = 'scrobUsername';
  static const scrobBaseUrl = 'scrobBaseUrl';
  static const tmdbApiKey = 'tmdbApiKey';
  static const traktClientId = 'traktClientId';
  static const traktClientSecret = 'traktClientSecret';
  static const simklClientId = 'simklClientId';
  static const forgejoBaseUrl = 'forgejoBaseUrl';

  /// Plugin v1.62+: the update channel (Stable, Beta, Pre-release).
  static const updateChannel = 'updateChannel';

  /// Plugin v1.62+: whether the app checks for updates on startup.
  static const autoCheckUpdates = 'autoCheckUpdates';
  static const forgejoApiKey = 'forgejoApiKey';
  static const betaFromForgejo = 'betaFromForgejo';
  static const mediaSourceBadges = 'mediaSourceBadges';

  /// BACKLOG-AA89 (plugin v1.58+): the tag rules (labels, icons, download behaviour).
  static const tagRules = 'tagRules';

  /// BACKLOG-AA93 (plugin v1.59+): whether downloading is offered on this
  /// kind of device.
  static const downloadsByDevice = 'downloadsByDevice';
  static const collectionRows = 'collectionRows';
  static const seerrConnection = 'seerrConnection';
  static const splashScreen = 'splashScreen';
  static const mainNavTabOrder = 'mainNavTabOrder';
  static const homeRowOrder = 'homeRowOrder';
  static const libraryTabOrder = 'libraryTabOrder';
  static const showSeerrRowsOnHome = 'showSeerrRowsOnHome';
  static const includeSeerrInHero = 'includeSeerrInHero';
  static const showTraktIntegration = 'showTraktIntegration';
  static const showSimklIntegration = 'showSimklIntegration';
  static const autoSkip = 'autoSkip';
  static const contentDefaults = 'contentDefaults';
  static const commentsAndRecommendations = 'commentsAndRecommendations';

  /// Feature 48 / BACKLOG-AA31 (plugin v1.41+): Seasonal rows, Seasonal
  /// effects and the season list, bundled — set together on the plugin page.
  static const seasonal = 'seasonal';

  /// Feature 41: one managed field per tracker, covering all of that
  /// tracker's capability toggles (scrobble, watch-state scope, rate,
  /// read/write comments) — they're configured together on its page.
  static String trackerCapabilities(TrackerService service) => 'trackerCapabilities.${service.name}';

  /// Feature 42 / BACKLOG-AA34 (plugin v1.45+): the default tracker.
  static const defaultTracker = 'defaultTracker';

  /// Feature 50 / BACKLOG-AA39 (plugin v1.47+): titles per row.
  static const rowItemLimit = 'rowItemLimit';

  /// BACKLOG-AA90 (plugin v1.56+): the names of the request sheet's buttons.
  static const requestLabels = 'requestLabels';

  /// Feature 53 / BACKLOG-AA53 (plugin v1.48+): the sidebar's look.
  static const navigationStyle = 'navigationStyle';

  /// AB30: the empty Search page's rows, and whether recent searches are kept.
  static const searchRows = 'searchRows';
  static const recentSearches = 'recentSearches';

  /// BACKLOG-AA62 (plugin v1.49+): the TV clock's on/off and 12/24-hour.
  static const clock = 'clock';

  /// BACKLOG-AA61 (plugin v1.49+): whether the Companion Remote is shown.
  static const showCompanionRemote = 'showCompanionRemote';

  /// Feature 71: whether request notifications are on.
  static const requestNotifications = 'requestNotifications';

  /// Plugin v1.66+: when Scrob people show their Jellyfin picture.
  static const jellyfinPicturesForScrob = 'jellyfinPicturesForScrob';

  /// Plugin v1.67+ (Feature 75): the Focus pop-out switch and its size, together.
  static const focusPopOut = 'focusPopOut';

  /// Plugin v1.68+ (Feature 75): the Focus Glow switch.
  static const focusGlow = 'focusGlow';

  /// Plugin v1.69+ (Feature 76): Keep navigation on content pages, for this kind of device.
  static const keepNavOnContentPages = 'keepNavOnContentPages';

  /// Feature 57 (plugin v1.51+): whether this device receives Send to.
  static const companionRemoteHost = 'companionRemoteHost';

  const ScrunchManagedField._();
}

/// Result of one [runScrunchSync] attempt, for a caller to decide its own UI
/// reaction (silent for the startup path, a snackbar + live list refresh for
/// the "Managed by Scrunchee Plugin" settings page).
sealed class ScrunchSyncOutcome {
  const ScrunchSyncOutcome();
}

/// The server has no Scrunchee Sync plugin (its keys address answered 404).
/// Not treated as an error by callers; a miss is normal.
class ScrunchSyncNotFound extends ScrunchSyncOutcome {
  const ScrunchSyncNotFound();
}

/// The plugin couldn't be asked (CON-02): a refused sign-in, a server error,
/// no answer in time, no connection, or an answer that wasn't its keys.
/// Shown as "Couldn't reach Scrunchee Sync (reason)", not "nothing found".
class ScrunchSyncUnreachable extends ScrunchSyncOutcome {
  final ScrunchSyncFailure failure;
  final int? status;
  const ScrunchSyncUnreachable(this.failure, {this.status});
}

/// The plugin answered, but supplied nothing for this Jellyfin user (or
/// everything it supplied is currently overridden) — a real "found the
/// plugin, nothing configured for you yet" state, distinct from not found.
class ScrunchSyncFoundNothingManaged extends ScrunchSyncOutcome {
  const ScrunchSyncFoundNothingManaged();
}

/// The plugin is currently managing [fields] (see [ScrunchManagedField]) for
/// this profile.
class ScrunchSyncFoundManaging extends ScrunchSyncOutcome {
  final Set<String> fields;
  const ScrunchSyncFoundManaging(this.fields);
}

const _seerrAutoConnectService = SeerrAutoConnectService();

/// The single sync implementation — was previously duplicated between
/// `main_screen.dart`'s cold-start path and `comments_settings_screen.dart`'s
/// manual button (plus a third, narrower Forgejo-only copy in
/// `updates_settings_screen.dart`), which is exactly how the scrobBaseUrl and
/// collection-row-on-startup bugs happened this session: a field got fixed
/// in one copy and not the other(s). BACKLOG-U10 consolidates every write
/// into this one function, called from the startup path and from the new
/// "Managed by Scrunchee Plugin" settings page's Sync Now action.
///
/// [profileId] drives both the per-profile value prefs (collection rows,
/// Seerr) and the new per-profile managed/override bookkeeping — when null
/// (no active profile), value writes fall back to the old global prefs and
/// the managed/override bookkeeping is skipped entirely (nothing sensible to
/// key it by).
///
/// A field currently in [SettingsService.scrunchFieldOverridesForProfile] is
/// skipped entirely — its value is left untouched (preserving whatever the
/// user set manually) and it's excluded from the returned/stored managed set
/// for this pass, even if the plugin still supplies it. Turning an override
/// back off doesn't retroactively refresh the stale value — only the next
/// sync does that, by design (see that pref's own doc comment).
Future<ScrunchSyncOutcome> runScrunchSync(
  BuildContext context, {
  required JellyfinClient jellyfinClient,
  required String? profileId,
  @visibleForTesting http.Client? debugHttpClient,
}) async {
  try {
    return await _runScrunchSync(
      context,
      jellyfinClient: jellyfinClient,
      profileId: profileId,
      debugHttpClient: debugHttpClient,
    );
  } finally {
    // Start-up calls waiting on the TMDB/Forgejo route go ahead either way.
    PluginServicesRoute.instance.markSynced();
  }
}

Future<ScrunchSyncOutcome> _runScrunchSync(
  BuildContext context, {
  required JellyfinClient jellyfinClient,
  required String? profileId,
  http.Client? debugHttpClient,
}) async {
  final syncClient = ScrunchSyncClient(
    baseUrl: jellyfinClient.connection.baseUrl,
    accessToken: jellyfinClient.connection.accessToken,
    deviceId: jellyfinClient.connection.deviceId,
    httpClient: debugHttpClient,
  );
  final fetched = await syncClient.fetchKeysOrReason();
  syncClient.dispose();
  final keys = fetched.keys;
  if (fetched.failure case final failure?) return ScrunchSyncUnreachable(failure, status: fetched.status);
  if (keys == null) return const ScrunchSyncNotFound();

  // Feature 77: the Send to & Remote key for this server account (empty from
  // an older plugin, which leaves pairing by code as the way in).
  await CompanionRemoteServerKeys.store(jellyfinClient.connection.id, keys.companionRemoteKey);

  // BACKLOG-AA29: while the admin has locked this profile, its manual
  // overrides are ignored (not cleared), so every managed value applies.
  if (profileId != null) {
    await SettingsService.instance.write(SettingsService.scrunchLockedByAdminForProfile(profileId), keys.lockedByAdmin);
  }
  final overrides = profileId == null
      ? const <String>{}
      : SettingsService.effectiveScrunchFieldOverrides(
          locked: keys.lockedByAdmin,
          overrides: SettingsService.instance.read(SettingsService.scrunchFieldOverridesForProfile(profileId)),
        );
  final managedNow = <String>{};

  Future<void> writeIfManaged(String field, String value, StringPref pref) async {
    if (value.isEmpty || overrides.contains(field)) return;
    await SettingsService.instance.write(pref, value);
    managedNow.add(field);
  }

  // BACKLOG-Z2: scrob credentials are per-profile prefs when a profile is
  // active (each Jellyfin user has their own scrob account, same as Seerr's
  // own per-profile connection) — falls back to the old global prefs only
  // when there's no active profile to key by, same convention
  // showJellyfinCollectionRows' source/tag/limit trio already uses below.
  final scrobApiKeyPref = profileId == null
      ? SettingsService.scrobApiKey
      : SettingsService.scrobApiKeyForProfile(profileId);
  final scrobUsernamePref = profileId == null
      ? SettingsService.scrobUsername
      : SettingsService.scrobUsernameForProfile(profileId);
  final scrobBaseUrlPref = profileId == null
      ? SettingsService.scrobBaseUrl
      : SettingsService.scrobBaseUrlForProfile(profileId);

  await writeIfManaged(ScrunchManagedField.scrobApiKey, keys.scrobApiKey, scrobApiKeyPref);
  // Plugin v1.9.0.0+ — without this, ScrobRatingsProvider.isAvailable stays
  // false forever regardless of how correct the base URL/API key are (scrob
  // has no "who am I" endpoint from the key alone — see ScrunchSyncKeys' own
  // doc) — reported live 2026-09-10, "no way to rate", after a plugin-only
  // setup (no manually-entered username to fall back on).
  await writeIfManaged(ScrunchManagedField.scrobUsername, keys.scrobUsername, scrobUsernamePref);
  // A scrob API key with no base URL leaves scrob comments/ratings/
  // recommendations silently doing nothing (no error, no log line — see
  // CommentsProvider._fetchScrob), so this needs syncing just as eagerly as
  // the key itself.
  await writeIfManaged(ScrunchManagedField.scrobBaseUrl, keys.scrobBaseUrl, scrobBaseUrlPref);
  // TMDB through the plugin, which keeps the key: a key an older plugin
  // handed out is cleared. A key typed in by hand (an override) is kept and used directly.
  final tmdbViaPlugin = keys.tmdbViaProxy && !overrides.contains(ScrunchManagedField.tmdbApiKey);
  if (tmdbViaPlugin) {
    await SettingsService.instance.write(SettingsService.tmdbApiKey, '');
    managedNow.add(ScrunchManagedField.tmdbApiKey);
  }
  // Tracker API app credentials (plugin v1.52.0.0+, BACKLOG-AA79).
  await writeIfManaged(ScrunchManagedField.traktClientId, keys.traktClientId, SettingsService.traktClientId);
  await writeIfManaged(
    ScrunchManagedField.traktClientSecret,
    keys.traktClientSecret,
    SettingsService.traktClientSecret,
  );
  await writeIfManaged(ScrunchManagedField.simklClientId, keys.simklClientId, SettingsService.simklClientId);

  if (keys.forgejoBaseUrl.isNotEmpty && !overrides.contains(ScrunchManagedField.forgejoBaseUrl)) {
    await SettingsService.instance.write(SettingsService.forgejoUpdateBaseUrl, keys.forgejoBaseUrl);
    managedNow.add(ScrunchManagedField.forgejoBaseUrl);
  }
  // Forgejo through the plugin, which keeps the token: same as TMDB above.
  final forgejoViaPlugin = keys.forgejoViaProxy && !overrides.contains(ScrunchManagedField.forgejoApiKey);
  if (forgejoViaPlugin) {
    await SettingsService.instance.write(SettingsService.forgejoUpdateToken, '');
    managedNow.add(ScrunchManagedField.forgejoApiKey);
  }
  PluginServicesRoute.instance.update(
    jellyfinBaseUrl: jellyfinClient.connection.baseUrl,
    headers: scrunchSyncAuthHeaders(
      accessToken: jellyfinClient.connection.accessToken,
      deviceId: jellyfinClient.connection.deviceId,
    ),
    tmdb: tmdbViaPlugin,
    tmdbImages: keys.tmdbImagesViaProxy,
    forgejo: forgejoViaPlugin,
  );

  // Beta update source (plugin v1.52.0.0+, BACKLOG-AA79): 'forgejo' or 'github'
  // is managed; empty leaves the app's own setting.
  final betaFromForgejo = switch (keys.betaSource) {
    'forgejo' => true,
    'github' => false,
    _ => null,
  };
  if (betaFromForgejo != null && !overrides.contains(ScrunchManagedField.betaFromForgejo)) {
    await SettingsService.instance.write(SettingsService.betaFromForgejo, betaFromForgejo);
    managedNow.add(ScrunchManagedField.betaFromForgejo);
  }

  // Pre-release channel access (plugin v1.37+, 2026-10-12): an admin
  // permission, not a preference, so it's never user-overridable. The
  // channel itself is device-wide; a device left on Pre-release by an
  // allowed profile drops to Beta once a non-allowed profile is active.
  await SettingsService.instance.write(
    profileId == null
        ? SettingsService.allowPrereleaseUpdates
        : SettingsService.allowPrereleaseUpdatesForProfile(profileId),
    keys.allowPrereleaseUpdates,
  );
  // The channel itself (plugin v1.62+): device-wide like the pref, managed only when the plugin
  // names one that this person may use (Pre-release needs the allow list above).
  // Whether this profile may manage other people's requests (plugin v1.64+): not a preference.
  if (profileId != null) {
    await SettingsService.instance.write(
      SettingsService.canManageRequestsForProfile(profileId),
      keys.canManageRequests,
    );
  }
  final channel = UpdateChannel.values.where((c) => c.name == keys.updateChannel).firstOrNull;
  if (channel != null && !overrides.contains(ScrunchManagedField.updateChannel)) {
    await SettingsService.instance.write(
      SettingsService.updateChannel,
      channel == UpdateChannel.prerelease && !keys.allowPrereleaseUpdates ? UpdateChannel.beta : channel,
    );
    managedNow.add(ScrunchManagedField.updateChannel);
  }
  final autoCheck = switch (keys.autoCheckUpdates) {
    'on' => true,
    'off' => false,
    _ => null,
  };
  if (autoCheck != null && !overrides.contains(ScrunchManagedField.autoCheckUpdates)) {
    await SettingsService.instance.write(SettingsService.autoCheckUpdatesOnStartup, autoCheck);
    managedNow.add(ScrunchManagedField.autoCheckUpdates);
  }
  if (!keys.allowPrereleaseUpdates &&
      SettingsService.instance.read(SettingsService.updateChannel) == UpdateChannel.prerelease) {
    await SettingsService.instance.write(SettingsService.updateChannel, UpdateChannel.beta);
  }

  // Splash screen is bool-valued with no natural "unset" sentinel (same
  // shape as showMediaSourceBadges below) — once the plugin answers at all,
  // it's treated as managing this field unconditionally, unless overridden.
  if (!overrides.contains(ScrunchManagedField.splashScreen)) {
    await SettingsService.instance.write(SettingsService.splashScreenEnabled, keys.splashScreenEnabled);
    await SettingsService.instance.write(SettingsService.splashScreenDurationSeconds, keys.splashScreenDurationSeconds);
    managedNow.add(ScrunchManagedField.splashScreen);
  }

  // Trakt/Simkl visibility (plugin v1.25.0.0+) — same bool-valued,
  // no-unset-sentinel reasoning as splash above, two independent fields
  // since a server might want one tracker hidden and not the other.
  if (!overrides.contains(ScrunchManagedField.showTraktIntegration)) {
    final showTraktPref = profileId == null
        ? SettingsService.showTraktIntegration
        : SettingsService.showTraktIntegrationForProfile(profileId);
    await SettingsService.instance.write(showTraktPref, keys.showTraktIntegration);
    managedNow.add(ScrunchManagedField.showTraktIntegration);
  }
  if (!overrides.contains(ScrunchManagedField.showSimklIntegration)) {
    final showSimklPref = profileId == null
        ? SettingsService.showSimklIntegration
        : SettingsService.showSimklIntegrationForProfile(profileId);
    await SettingsService.instance.write(showSimklPref, keys.showSimklIntegration);
    managedNow.add(ScrunchManagedField.showSimklIntegration);
  }

  // Auto-skip intro/credits (plugin v1.26.0.0+) — six fields under one
  // managed-field name, same bundling reasoning as splashScreen above but
  // at a larger scale: a person on the server changing this almost always
  // wants to change it as a unit, and one "Managed by Plugin" row is a lot
  // more legible than six.
  if (!overrides.contains(ScrunchManagedField.autoSkip)) {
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
    await SettingsService.instance.write(autoSkipIntroPref, keys.autoSkipIntro);
    await SettingsService.instance.write(autoSkipCreditsPref, keys.autoSkipCredits);
    await SettingsService.instance.write(forceSkipMarkerFallbackPref, keys.forceSkipMarkerFallback);
    await SettingsService.instance.write(autoSkipDelayPref, keys.autoSkipDelay);
    if (keys.introPattern.isNotEmpty) {
      await SettingsService.instance.write(introPatternPref, keys.introPattern);
    }
    if (keys.creditsPattern.isNotEmpty) {
      await SettingsService.instance.write(creditsPatternPref, keys.creditsPattern);
    }
    managedNow.add(ScrunchManagedField.autoSkip);
  }

  // Permissions are not preferences: always written, whatever the person's overrides, so a
  // "Content" row switched to manual can't freeze a permission the admin later takes away.
  // Admins always get every permission from the plugin.
  // BACKLOG-X5 (plugin v1.34+).
  await SettingsService.instance.write(
    profileId == null ? SettingsService.allowStreamReplace : SettingsService.allowStreamReplaceForProfile(profileId),
    keys.allowStreamReplace,
  );
  // Feature 42 / BACKLOG-AA18 (plugin v1.45+).
  await SettingsService.instance.write(
    profileId == null ? SettingsService.allowLibraryRefresh : SettingsService.allowLibraryRefreshForProfile(profileId),
    keys.allowLibraryRefresh,
  );
  // BACKLOG-AA88 (plugin v1.54+).
  await SettingsService.instance.write(
    profileId == null
        ? SettingsService.allowRemoveAllAccounts
        : SettingsService.allowRemoveAllAccountsForProfile(profileId),
    keys.allowRemoveAllAccounts,
  );
  // BACKLOG-AA88 (plugin v1.55+).
  await SettingsService.instance.write(
    profileId == null ? SettingsService.profileManagement : SettingsService.profileManagementForProfile(profileId),
    keys.profileManagement,
  );
  // Feature 42 / BACKLOG-AA20 (plugin v1.45+).
  await SettingsService.instance.write(
    profileId == null ? SettingsService.allowFixVersion : SettingsService.allowFixVersionForProfile(profileId),
    keys.allowFixVersion,
  );

  // Content defaults (plugin v1.28.0.0+) — three fields under one
  // managed-field name, same bundling reasoning as autoSkip above.
  if (!overrides.contains(ScrunchManagedField.contentDefaults)) {
    final liveTvDefaultFavoritesPref = profileId == null
        ? SettingsService.liveTvDefaultFavorites
        : SettingsService.liveTvDefaultFavoritesForProfile(profileId);
    final hideSpoilersPref = profileId == null
        ? SettingsService.hideSpoilers
        : SettingsService.hideSpoilersForProfile(profileId);
    final episodeActionPref = profileId == null
        ? SettingsService.episodeAction
        : SettingsService.episodeActionForProfile(profileId);
    await SettingsService.instance.write(liveTvDefaultFavoritesPref, keys.liveTvDefaultFavorites);
    await SettingsService.instance.write(hideSpoilersPref, keys.hideSpoilers);
    await SettingsService.instance.write(
      episodeActionPref,
      EpisodeAction.values.firstWhereOrNull((e) => e.name == keys.episodeAction) ?? EpisodeAction.play,
    );
    // Feature 46 / BACKLOG-AA28 (plugin v1.40+): hide-watched is a per-user
    // scope now (was one global on/off, BACKLOG-Y35). An older plugin only
    // sends the on/off, which maps to Both / Off.
    await SettingsService.instance.write(
      hideWatchedScopePref(profileId),
      WatchStateScope.values.firstWhereOrNull((v) => v.name == keys.hideWatchedScope) ??
          (keys.hideWatchedContent ? WatchStateScope.both : WatchStateScope.off),
    );
    await SettingsService.instance.write(hideNotInterestedEverywherePref(profileId), keys.hideNotInterestedEverywhere);
    // BACKLOG-X4 (plugin v1.31+): Discovery restrictions share this managed
    // name — an older plugin omits the keys, which resets them to unrestricted.
    await SettingsService.instance.write(
      profileId == null
          ? SettingsService.discoveryMaxMovieCertification
          : SettingsService.discoveryMaxMovieCertificationForProfile(profileId),
      keys.discoveryMaxMovieCertification,
    );
    await SettingsService.instance.write(
      profileId == null
          ? SettingsService.discoveryExcludedGenres
          : SettingsService.discoveryExcludedGenresForProfile(profileId),
      keys.discoveryExcludedGenres,
    );
    // BACKLOG-AA2 (plugin v1.33+): Streaming Platforms region + picker.
    await SettingsService.instance.write(
      profileId == null
          ? SettingsService.discoveryWatchRegion
          : SettingsService.discoveryWatchRegionForProfile(profileId),
      keys.discoveryWatchRegion,
    );
    await SettingsService.instance.write(
      profileId == null
          ? SettingsService.discoveryStreamingPlatforms
          : SettingsService.discoveryStreamingPlatformsForProfile(profileId),
      keys.discoveryStreamingPlatforms,
    );
    // BACKLOG-X4 follow-up (plugin v1.35+): the restrictions' on/off switch
    // moved from a local-only toggle into the plugin.
    await SettingsService.instance.write(
      profileId == null
          ? SettingsService.discoveryRestrictionsEnabled
          : SettingsService.discoveryRestrictionsEnabledForProfile(profileId),
      keys.discoveryRestrictionsEnabled,
    );
    managedNow.add(ScrunchManagedField.contentDefaults);
  }

  // Seasonal content (plugin v1.41+). An older plugin sends no season list,
  // so the switches stay the app's own rather than being reset.
  final seasons = keys.seasons;
  if (seasons != null && !overrides.contains(ScrunchManagedField.seasonal)) {
    await SettingsService.instance.write(seasonalRowsPref(profileId), keys.seasonalRows);
    await SettingsService.instance.write(seasonalRequestRowsPref(profileId), keys.seasonalRequestRows);
    await SettingsService.instance.write(seasonalEffectsPref(profileId), keys.seasonalEffects);
    await SettingsService.instance.write(seasonWindowsPref(profileId), encodeSeasonWindows(seasons));
    managedNow.add(ScrunchManagedField.seasonal);
  }

  // Comments/recommendations visibility (plugin v1.28.0.0+) — five fields
  // under one managed-field name, same bundling reasoning as autoSkip
  // above. All default false in the app already (deliberately opt-in), so
  // an unconfigured plugin changes nothing.
  if (!overrides.contains(ScrunchManagedField.commentsAndRecommendations)) {
    // BACKLOG-Y37 follow-up (2026-10-04, real-device report): plugin
    // v1.29.2 confirmed, well past the v1.28.0.0 field-support threshold —
    // these came back permanently false anyway, cause not yet confirmed
    // (older cached plugin response? field name mismatch? server-side
    // toggle off?). Logging the raw parsed values so the next sync capture
    // shows what was actually received instead of guessing further.
    appLogger.d(
      'runScrunchSync: commentsAndRecommendations — '
      'trakt=${keys.showTraktComments} tmdb=${keys.showTmdbComments} '
      'scrobComments=${keys.showScrobComments} scrobRecs=${keys.showScrobRecommendations} '
      'scrobFriendsRatings=${keys.showScrobFriendsRatings}',
    );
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
    await SettingsService.instance.write(showTraktCommentsPref, keys.showTraktComments);
    await SettingsService.instance.write(showTmdbCommentsPref, keys.showTmdbComments);
    await SettingsService.instance.write(showScrobCommentsPref, keys.showScrobComments);
    await SettingsService.instance.write(showScrobRecommendationsPref, keys.showScrobRecommendations);
    await SettingsService.instance.write(showScrobFriendsRatingsPref, keys.showScrobFriendsRatings);
    managedNow.add(ScrunchManagedField.commentsAndRecommendations);
  }

  // Tracker capabilities (plugin v1.39.0.0+, Feature 41) — one managed field
  // per tracker the plugin lists; trackers it doesn't list stay the user's
  // own. Runs after the comments block so a tracker entry's Read comments
  // wins over the Comments section's per-source toggle when both are set.
  for (final entry in keys.trackerCapabilities) {
    final service = TrackerService.values.where((s) => s.name == entry.service).firstOrNull;
    if (service == null) continue; // a tracker this app version doesn't have
    final field = ScrunchManagedField.trackerCapabilities(service);
    if (overrides.contains(field)) continue;
    final settings = SettingsService.instance;
    Future<void> writeCap(TrackerCapability capability, bool value) =>
        settings.write(TrackerSettings.capabilityPref(service, capability, profileId: profileId), value);
    await writeCap(TrackerCapability.scrobble, entry.scrobble);
    await settings.write(
      TrackerSettings.watchScopePref(service, profileId: profileId),
      WatchStateScope.values.where((s) => s.name == entry.watchScope).firstOrNull ?? WatchStateScope.off,
    );
    await writeCap(TrackerCapability.rate, entry.rate);
    await writeCap(TrackerCapability.readComments, entry.readComments);
    await writeCap(TrackerCapability.writeComments, entry.writeComments);
    managedNow.add(field);
  }

  // Default tracker (Feature 42 / BACKLOG-AA34, plugin v1.45+): managed only
  // when the admin picked one; empty leaves the choice to the user. Its
  // watch-state scope always covers Discovery (the plugin widens it too when
  // it manages that tracker).
  final defaultService = TrackerService.values.where((s) => s.name == keys.defaultTracker).firstOrNull;
  if (defaultService != null && !overrides.contains(ScrunchManagedField.defaultTracker)) {
    await DefaultTracker.choose(profileId, defaultService);
    managedNow.add(ScrunchManagedField.defaultTracker);
  }

  // Titles per row (Feature 50 / BACKLOG-AA39, plugin v1.47+): managed only
  // when the admin set a number; 0 leaves it to the user.
  // BACKLOG-AA90 (plugin v1.56+): both request button names together; a blank
  // one goes back to the app's own wording.
  if ((keys.requestLabel.isNotEmpty || keys.request4kLabel.isNotEmpty) &&
      !overrides.contains(ScrunchManagedField.requestLabels)) {
    await SettingsService.instance.write(RequestLabels.normalPrefFor(profileId), keys.requestLabel);
    await SettingsService.instance.write(RequestLabels.altPrefFor(profileId), keys.request4kLabel);
    managedNow.add(ScrunchManagedField.requestLabels);
  }
  if (keys.rowItemLimit > 0 && !overrides.contains(ScrunchManagedField.rowItemLimit)) {
    await SettingsService.instance.write(RowItemLimit.prefFor(profileId), RowItemLimit.normalize(keys.rowItemLimit));
    managedNow.add(ScrunchManagedField.rowItemLimit);
  }

  // Navigation style (Feature 53 / BACKLOG-AA53, plugin v1.48+): managed only
  // when the admin picked one; empty leaves it to the user.
  final navigationStyle = NavigationStyle.values.firstWhereOrNull((v) => v.name == keys.navigationStyle);
  if (navigationStyle != null && !overrides.contains(ScrunchManagedField.navigationStyle)) {
    await SettingsService.instance.write(NavigationStyles.prefFor(profileId), navigationStyle);
    managedNow.add(ScrunchManagedField.navigationStyle);
  }

  // The empty Search page (AB30): per profile; managed only when the plugin decides.
  final searchRows = EmptySearchRows.values.firstWhereOrNull((v) => v.name == keys.searchRows);
  if (searchRows != null && !overrides.contains(ScrunchManagedField.searchRows)) {
    await SettingsService.instance.write(SearchPageSettings.rowsPref(profileId), searchRows);
    managedNow.add(ScrunchManagedField.searchRows);
  }
  final keepRecent = switch (keys.recentSearches) {
    'on' => true,
    'off' => false,
    _ => null,
  };
  if (keepRecent != null && !overrides.contains(ScrunchManagedField.recentSearches)) {
    await SettingsService.instance.write(SearchPageSettings.recentPref(profileId), keepRecent);
    if (!keepRecent) await SearchPageSettings.clearRecent(profileId);
    managedNow.add(ScrunchManagedField.recentSearches);
  }

  // Companion Remote (BACKLOG-AA61, plugin v1.49+): per profile; managed only
  // when the admin (or a per-user override) said on or off.
  final showRemote = switch (keys.showCompanionRemote) {
    'on' => true,
    'off' => false,
    _ => null,
  };
  if (showRemote != null && !overrides.contains(ScrunchManagedField.showCompanionRemote)) {
    await SettingsService.instance.write(CompanionRemoteVisibility.prefFor(profileId), showRemote);
    managedNow.add(ScrunchManagedField.showCompanionRemote);
  }

  // Request notifications (Feature 71): per profile; managed only when the plugin said on or off.
  final notify = switch (keys.requestNotifications) {
    'on' => true,
    'off' => false,
    _ => null,
  };
  if (notify != null && !overrides.contains(ScrunchManagedField.requestNotifications)) {
    await SettingsService.instance.write(
      profileId == null
          ? SettingsService.requestNotifications
          : SettingsService.requestNotificationsForProfile(profileId),
      notify,
    );
    managedNow.add(ScrunchManagedField.requestNotifications);
  }

  // Jellyfin pictures for Scrob (plugin v1.66+): per profile; managed only when the plugin named a
  // mode (empty: the person chooses).
  final pictureMode = ScrobPictureMode.values.firstWhereOrNull((m) => m.name == keys.jellyfinPicturesForScrob);
  if (pictureMode != null && !overrides.contains(ScrunchManagedField.jellyfinPicturesForScrob)) {
    await SettingsService.instance.write(
      profileId == null ? SettingsService.scrobPictureMode : SettingsService.scrobPictureModeForProfile(profileId),
      pictureMode,
    );
    managedNow.add(ScrunchManagedField.jellyfinPicturesForScrob);
  }

  // Focus pop-out (Feature 75, plugin v1.67+): device-wide like the setting itself; the plugin
  // resolves the person's override. "off" turns the switch off; a size turns it on with that size.
  // Empty leaves both to the person.
  final popOutSize = FocusPopOutSize.values.firstWhereOrNull((s) => s.name == keys.focusPopOut);
  if ((popOutSize != null || keys.focusPopOut == 'off') && !overrides.contains(ScrunchManagedField.focusPopOut)) {
    await SettingsService.instance.write(SettingsService.focusPopOut, popOutSize != null);
    if (popOutSize != null) await SettingsService.instance.write(SettingsService.focusPopOutSize, popOutSize);
    managedNow.add(ScrunchManagedField.focusPopOut);
  }

  // Focus Glow (Feature 75, plugin v1.68+; Windows feedback 2026-11-08): device-wide like the
  // switch itself; the plugin resolves the person's override. Empty leaves it to the person.
  final focusGlow = switch (keys.focusGlow) {
    'on' => true,
    'off' => false,
    _ => null,
  };
  if (focusGlow != null && !overrides.contains(ScrunchManagedField.focusGlow)) {
    await SettingsService.instance.write(SettingsService.focusGlow, focusGlow);
    managedNow.add(ScrunchManagedField.focusGlow);
  }

  // Seerr trending in the home hero (BACKLOG-AA98, plugin v1.60+): per profile; managed only
  // when the plugin said on or off (its default is off); empty leaves the switch to the person.
  final seerrInHero = switch (keys.includeSeerrInHero) {
    'on' => true,
    'off' => false,
    _ => null,
  };
  if (seerrInHero != null && !overrides.contains(ScrunchManagedField.includeSeerrInHero)) {
    final heroPref = profileId == null
        ? SettingsService.includeSeerrInHero
        : SettingsService.includeSeerrInHeroForProfile(profileId);
    await SettingsService.instance.write(heroPref, seerrInHero);
    managedNow.add(ScrunchManagedField.includeSeerrInHero);
  }

  // Receiving server (Feature 57, plugin v1.51+): per profile; managed only
  // when the admin (or a per-user override) said on or off.
  final remoteHost = switch (keys.companionRemoteHost) {
    'on' => true,
    'off' => false,
    _ => null,
  };
  if (remoteHost != null && !overrides.contains(ScrunchManagedField.companionRemoteHost)) {
    await SettingsService.instance.write(CompanionRemoteHost.prefFor(profileId), remoteHost);
    managedNow.add(ScrunchManagedField.companionRemoteHost);
  }

  // TV clock (BACKLOG-AA62, plugin v1.49+): server-wide, so the global
  // prefs; managed only when the admin set on/off or 12/24, else the user's.
  final clockOn = switch (keys.clockEnabled) {
    'on' => true,
    'off' => false,
    _ => null,
  };
  final clock24 = switch (keys.clockFormat) {
    '24' => true,
    '12' => false,
    _ => null,
  };
  if ((clockOn != null || clock24 != null) && !overrides.contains(ScrunchManagedField.clock)) {
    if (clockOn != null) await SettingsService.instance.write(SettingsService.clockEnabled, clockOn);
    if (clock24 != null) await SettingsService.instance.write(SettingsService.clockUse24Hour, clock24);
    managedNow.add(ScrunchManagedField.clock);
  }

  // Main nav tab order (BACKLOG-G1 §3) — per-profile once a profile is
  // active, same reasoning as the scrob credentials above (two profiles on
  // one device shouldn't clobber each other's synced order). Run through
  // resolveMainNavTabOrder before writing so unknown/stale names from the
  // plugin are handled the same way a locally-typed-in order already is.
  if (keys.mainNavTabOrder.isNotEmpty && !overrides.contains(ScrunchManagedField.mainNavTabOrder)) {
    final navTabOrderPref = profileId == null
        ? SettingsService.mainNavTabOrder
        : SettingsService.mainNavTabOrderForProfile(profileId);
    final parsedOrder = resolveMainNavTabOrder(keys.mainNavTabOrder.split(',').where((s) => s.isNotEmpty).toList());
    await SettingsService.instance.write(navTabOrderPref, parsedOrder.map((t) => t.name).toList());
    managedNow.add(ScrunchManagedField.mainNavTabOrder);
  }

  // Home row order + visibility (BACKLOG-G1 §3) — a single managed field
  // covering both, same grouping convention as mediaSourceBadges below.
  // The plugin only ever hands back bare row ids (see
  // Api/HomeRowAdminController.cs's own doc) — it has no way to know the
  // app's own per-connection server id, which MediaHub.homeRowId (the key
  // Home's rendering and resolveHomeRowOrder() actually compare against)
  // prefixes onto every id except the fixed continueWatchingRowId sentinel.
  // So this composes the real keys here, the one place that already has
  // jellyfinClient (and therefore its serverId) in scope — otherwise a
  // plugin-set order would silently never match any live row. Written
  // unreconciled against "what's live right now" beyond that — the app's
  // existing resolveHomeRowOrder() already handles stale/unknown/new ids
  // wherever the order is actually consumed (Home's own build, and
  // HomeRowOrderScreen).
  if (keys.homeRowOrder.isNotEmpty && !overrides.contains(ScrunchManagedField.homeRowOrder)) {
    String composeHomeRowId(String rawId) => composePluginHomeRowId(rawId, '${jellyfinClient.serverId}');

    final homeRowOrderPref = profileId == null
        ? SettingsService.homeRowOrder
        : SettingsService.homeRowOrderForProfile(profileId);
    final homeHiddenRowsPref = profileId == null
        ? SettingsService.homeHiddenRows
        : SettingsService.homeHiddenRowsForProfile(profileId);
    await SettingsService.instance.write(
      homeRowOrderPref,
      keys.homeRowOrder.split(',').where((s) => s.isNotEmpty).map(composeHomeRowId).toList(),
    );
    await SettingsService.instance.write(
      homeHiddenRowsPref,
      keys.homeHiddenRows.split(',').where((s) => s.isNotEmpty).map(composeHomeRowId).toList(),
    );
    managedNow.add(ScrunchManagedField.homeRowOrder);
  }

  // Library-tab order + visibility (BACKLOG-Y38) — per-profile once a
  // profile is active, same tier as mainNavTabOrder above. Sits BELOW the
  // app's own per-library order override in precedence — see
  // resolveLibraryTabOrder's (libraries_screen.dart) own doc for the full
  // chain. Unknown/stale names from the plugin are dropped (never
  // reconciled-with-append here — that already happens wherever the order
  // is actually consumed, same as homeRowOrder above).
  appLogger.d(
    'runScrunchSync: libraryTabOrder — raw order="${keys.libraryTabOrder}" raw hidden="${keys.libraryHiddenTabs}" '
    'profileId=$profileId alreadyOverridden=${overrides.contains(ScrunchManagedField.libraryTabOrder)}',
  );
  if ((keys.libraryTabOrder.isNotEmpty || keys.libraryHiddenTabs.isNotEmpty) &&
      !overrides.contains(ScrunchManagedField.libraryTabOrder)) {
    final knownTabNames = LibraryTabType.values.map((t) => t.name).toSet();
    final libraryTabOrderPref = profileId == null
        ? SettingsService.libraryTabOrder
        : SettingsService.libraryTabOrderForProfile(profileId);
    final libraryHiddenTabsPref = profileId == null
        ? SettingsService.libraryHiddenTabs
        : SettingsService.libraryHiddenTabsForProfile(profileId);
    if (keys.libraryTabOrder.isNotEmpty) {
      await SettingsService.instance.write(
        libraryTabOrderPref,
        keys.libraryTabOrder.split(',').where(knownTabNames.contains).toList(),
      );
    }
    await SettingsService.instance.write(
      libraryHiddenTabsPref,
      keys.libraryHiddenTabs.split(',').where(knownTabNames.contains).toList(),
    );
    managedNow.add(ScrunchManagedField.libraryTabOrder);
  }

  // Media source badges have no manual UI anywhere in the app (2026-09-09
  // user request, "these were admin settings anyway") — always written
  // together once the plugin answers at all, unless overridden, in which
  // case the last-written values just stay frozen (there's nothing to edit
  // them with, but the "don't touch this" promise still applies uniformly).
  if (!overrides.contains(ScrunchManagedField.mediaSourceBadges)) {
    await SettingsService.instance.write(SettingsService.showMediaSourceBadges, keys.showMediaSourceBadges);
    await SettingsService.instance.write(
      SettingsService.mediaSourceBadgePosition,
      MediaSourceBadgePosition.values.firstWhere(
        (v) => v.name == keys.mediaSourceBadgePosition,
        orElse: () => MediaSourceBadgePosition.topLeft,
      ),
    );
    managedNow.add(ScrunchManagedField.mediaSourceBadges);
  }

  // BACKLOG-AA93 (plugin v1.59+): downloading on or off for this kind of
  // device; blank means the plugin says nothing and the app's own switch rules.
  final downloadsForThisDevice = switch (DeviceClass.current()) {
    DeviceClass.mobile => keys.downloadsMobile,
    DeviceClass.tv => keys.downloadsTv,
    DeviceClass.desktop => keys.downloadsDesktop,
  };
  if ((downloadsForThisDevice == 'on' || downloadsForThisDevice == 'off') &&
      !overrides.contains(ScrunchManagedField.downloadsByDevice)) {
    await SettingsService.instance.write(DownloadsAvailability.prefFor(profileId), downloadsForThisDevice == 'on');
    managedNow.add(ScrunchManagedField.downloadsByDevice);
  }

  // Feature 76 (plugin v1.69+): Keep navigation on content pages, per profile, for this kind of
  // device; blank leaves the app's own switch to the person.
  final keepNavForThisDevice = switch (DeviceClass.current()) {
    DeviceClass.mobile => keys.keepNavMobile,
    DeviceClass.tv => keys.keepNavTv,
    DeviceClass.desktop => keys.keepNavDesktop,
  };
  if ((keepNavForThisDevice == 'on' || keepNavForThisDevice == 'off') &&
      !overrides.contains(ScrunchManagedField.keepNavOnContentPages)) {
    await SettingsService.instance.write(ContentPagesInTab.prefFor(profileId), keepNavForThisDevice == 'on');
    managedNow.add(ScrunchManagedField.keepNavOnContentPages);
  }

  // BACKLOG-AA89 (plugin v1.58+): the tag rules, the server list or the
  // ones picked for this person. Managed whenever the plugin holds any rules
  // at all, so a person whose list is empty is not left with stale rules.
  if (keys.tagRulesManaged && !overrides.contains(ScrunchManagedField.tagRules)) {
    await SettingsService.instance.write(
      TagRules.prefFor(profileId),
      keys.tagRules.trim().isEmpty ? '[]' : keys.tagRules,
    );
    managedNow.add(ScrunchManagedField.tagRules);
  }

  // showJellyfinCollectionRows is the on/off toggle itself — genuinely
  // plugin-only, no manual UI to preserve, always written. Only the
  // downstream source/tag/limit trio (which DOES have a manual editor,
  // _TaggedRowsSection) is override-gated.
  await SettingsService.instance.write(SettingsService.showJellyfinCollectionRows, keys.showCollectionRows);
  if (keys.showCollectionRows && !overrides.contains(ScrunchManagedField.collectionRows)) {
    final sourcePref = profileId == null
        ? SettingsService.taggedRowSource
        : SettingsService.taggedRowSourceForProfile(profileId);
    final tagNamePref = profileId == null
        ? SettingsService.taggedRowTagName
        : SettingsService.taggedRowTagNameForProfile(profileId);
    final tagLimitPref = profileId == null
        ? SettingsService.taggedRowTagLimit
        : SettingsService.taggedRowTagLimitForProfile(profileId);
    await SettingsService.instance.write(
      sourcePref,
      TaggedRowSource.values.firstWhere(
        (v) => v.name == keys.collectionRowsSource,
        orElse: () => TaggedRowSource.collections,
      ),
    );
    await SettingsService.instance.write(tagNamePref, keys.collectionRowsTagName);
    await SettingsService.instance.write(tagLimitPref, keys.collectionRowsTagLimit);
    managedNow.add(ScrunchManagedField.collectionRows);
  }

  final canConnectSeerr = keys.seerrViaProxy && keys.seerrUserId != null;
  if (canConnectSeerr &&
      !overrides.contains(ScrunchManagedField.seerrConnection) &&
      profileId != null &&
      context.mounted) {
    final result = await _seerrAutoConnectService.connectViaPlugin(
      registry: context.read<RequestServiceRegistry>(),
      profileRegistry: context.read<ProfileRequestServiceRegistry>(),
      profileId: profileId,
      seerrUserId: keys.seerrUserId!,
      jellyfinConnectionId: jellyfinClient.connection.id,
      jellyfinBaseUrl: jellyfinClient.connection.baseUrl,
    );
    if (result.success && context.mounted) {
      await context.read<SeerrProvider>().reloadConnection();
      managedNow.add(ScrunchManagedField.seerrConnection);
    } else if (!result.success) {
      appLogger.w('runScrunchSync: Seerr auto-connect failed: ${result.error}');
    }
  } else if (!canConnectSeerr &&
      !overrides.contains(ScrunchManagedField.seerrConnection) &&
      profileId != null &&
      context.mounted) {
    // The plugin no longer supplies enough to (re)connect this profile to
    // Seerr — either the admin removed this user's mapping, or Seerr access
    // was turned off server-wide. Revoke any existing connection rather
    // than just skipping the write: leaving a prior sync's
    // ProfileRequestServiceConnection row in place meant a profile whose
    // plugin access was pulled stayed fully able to browse Discovery/submit
    // requests until something else happened to clear it — reported live
    // 2026-09-14 (Seerr removed from a profile in the plugin, yet that
    // profile could still browse Discovery). Every such row was created
    // by a prior plugin sync in the first place (BACKLOG-D1 removed the
    // only other, manual auth path), so it's always safe for the same sync
    // mechanism to remove it too.
    final registry = context.read<RequestServiceRegistry>();
    final base = (await registry.list()).firstWhereOrNull((c) => c.kind == RequestServiceKind.seerr);
    if (base != null) {
      final profileRegistry = context.read<ProfileRequestServiceRegistry>();
      final existing = await profileRegistry.get(profileId, base.id);
      if (existing != null) {
        await profileRegistry.remove(profileId, base.id);
        appLogger.i('runScrunchSync: revoked Seerr access for profile "$profileId" (plugin no longer supplies it)');
        if (context.mounted) await context.read<SeerrProvider>().reloadConnection();
      }
    }
  }

  // Per-user "Show Discovery Rows" default (BACKLOG-G1 §3 follow-up,
  // 2026-09-15) — only meaningful once this profile is actually mapped to a
  // Seerr account (same canConnectSeerr gate as the connect/revoke block
  // above), since the field lives on the same UserSeerrLink entry.
  if (canConnectSeerr && !overrides.contains(ScrunchManagedField.showSeerrRowsOnHome)) {
    final showSeerrRowsPref = profileId == null
        ? SettingsService.showSeerrRowsOnHome
        : SettingsService.showSeerrRowsOnHomeForProfile(profileId);
    await SettingsService.instance.write(showSeerrRowsPref, keys.seerrShowTrending);
    managedNow.add(ScrunchManagedField.showSeerrRowsOnHome);
  }

  if (profileId != null) {
    await SettingsService.instance.write(SettingsService.scrunchSyncPluginFoundForProfile(profileId), true);
    await SettingsService.instance.write(
      SettingsService.scrunchManagedFieldsForProfile(profileId),
      managedNow.toList(),
    );
  }

  if (context.mounted) {
    context.read<CommentsProvider>().onToggleChanged();
    // The plugin may have just set the scrob URL/key and the recommendations
    // toggle — re-check the Home row without waiting for an app restart.
    context.read<ScrobRecommendationsProvider?>()?.onToggleChanged();
  }

  return managedNow.isEmpty ? const ScrunchSyncFoundNothingManaged() : ScrunchSyncFoundManaging(managedNow);
}
