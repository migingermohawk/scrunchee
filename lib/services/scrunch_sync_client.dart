import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'jellyfin_auth_header.dart';
import 'seasonal/seasons.dart';
import '../utils/app_logger.dart';

/// Keys returned by a self-hosted Scrunchee Sync Jellyfin plugin
/// (`jf-scrunchee-plugin`, BACKLOG-G1) for the calling Jellyfin user —
/// their own scrob API key and scrob account username (plugin v1.9.0.0+ —
/// scrob has no "who am I" endpoint from the key alone, so
/// ScrobRatingsProvider.isAvailable needs the username too, resolved via a
/// username search filtered to is_self; see ScrobClient's own doc), the
/// shared scrob base URL (plugin v1.6.0.0+ — without it, a synced API key
/// has nowhere to connect to), whether the plugin holds the server's TMDB
/// key (the app then reaches TMDB through it and stores no key), the shared
/// media source badge settings and the
/// caller's own collection-rows preference — on/off plus, as of plugin
/// v1.8.0.0's "full source/tag picker" (2026-09-10 bug fix: the app never
/// actually read these three, so a plugin-configured tag row rendered
/// empty — it fell back to the local per-profile Source/Tag/Limit prefs,
/// `TaggedRowSource.collections` by default, which is usually the wrong
/// source once someone's specifically set up a tag), which source
/// (collections/playlists/tags) and, for tags, which tag and row limit
/// (see SettingsService.showMediaSourceBadges/showJellyfinCollectionRows/
/// taggedRowSource/taggedRowTagName/taggedRowTagLimit), the
/// shared Seerr base URL/admin API key, the caller's own mapped Seerr user
/// id (`BACKLOG-D1`, plugin v1.2.0.0+ — an admin-entered pairing to an
/// existing, independent Seerr account; the plugin never creates or links
/// anything on Seerr's own side), and the shared Forgejo base URL used for
/// the app's own Beta/Prerelease update checks (`BACKLOG-H11`), with the
/// token kept on the server and Forgejo reached through the plugin, the shared splash-screen default
/// (plugin v1.12.0.0+, `BACKLOG-G1` §3 — on/off + duration; a user can
/// still override it for themselves, same tier as the media source badges),
/// whether the Trakt/Simkl rows show at all in the Trackers hub
/// (plugin v1.25.0.0+ — reduces clutter for a person on the server with no use
/// for either tracker; same admin-default-plus-per-user-override tier as
/// splash/nav-tab-order/home-row-order, true/shown by default), the six
/// auto-skip intro/credits fields (plugin v1.26.0.0+ — same tier, off/
/// default-pattern by default, matching the app's own current defaults),
/// the three Content-tab fields, and the five Comments-tab visibility
/// fields (plugin v1.28.0.0+ — same tier; Comments fields default false,
/// matching the app's own deliberately-opt-in defaults).
/// One managed tracker's capability settings (plugin v1.39.0.0+, app
/// Feature 41). [service] is the app's `TrackerService` name.
class ScrunchTrackerCapabilities {
  final String service;
  final bool scrobble;
  final String watchScope;
  final bool rate;
  final bool readComments;
  final bool writeComments;

  const ScrunchTrackerCapabilities({
    required this.service,
    this.scrobble = false,
    this.watchScope = 'off',
    this.rate = false,
    this.readComments = false,
    this.writeComments = false,
  });

  factory ScrunchTrackerCapabilities.fromJson(Map<String, dynamic> json) => ScrunchTrackerCapabilities(
    service: (json['Service'] as String? ?? '').toLowerCase(),
    scrobble: json['Scrobble'] as bool? ?? false,
    watchScope: (json['WatchScope'] as String? ?? 'off').toLowerCase(),
    rate: json['Rate'] as bool? ?? false,
    readComments: json['ReadComments'] as bool? ?? false,
    writeComments: json['WriteComments'] as bool? ?? false,
  );
}

class ScrunchSyncKeys {
  final String scrobApiKey;
  final String scrobUsername;
  final String scrobBaseUrl;

  /// True when the plugin holds the server's TMDB key: the app then reaches
  /// TMDB through the plugin (`/ScrunchSync/v1/tmdb/3`). The key itself is
  /// never sent to the app.
  final bool tmdbViaProxy;

  /// True when TMDB pictures should load through the plugin's shared disk
  /// cache (`/ScrunchSync/v1/tmdb/image`); false when the admin turned it off.
  final bool tmdbImagesViaProxy;
  final String traktClientId;
  final String traktClientSecret;
  final String simklClientId;
  final bool showMediaSourceBadges;
  final String mediaSourceBadgePosition;
  final String badgeStreamingLabel;
  final String localCopyLabel;

  /// BACKLOG-AA89 (plugin v1.58+): the tag rules for this user as JSON (the
  /// server list, or the ones picked for this person), and whether the
  /// plugin manages rules at all (an older plugin: no).
  final String tagRules;
  final bool tagRulesManaged;

  /// BACKLOG-AA93 (plugin v1.59+): whether downloading is offered on each kind
  /// of device for this user: "on", "off", or blank when the plugin does not
  /// say (the app's own setting applies).
  final String downloadsMobile;
  final String downloadsTv;
  final String downloadsDesktop;
  final bool showCollectionRows;
  final String collectionRowsSource;
  final String collectionRowsTagName;
  final int collectionRowsTagLimit;
  final String seerrBaseUrl;

  /// True when Seerr is set up on the server: the app then reaches it through
  /// the plugin's proxy (`/ScrunchSync/v1/seerr/api/v1`), whose server keeps
  /// Seerr's admin key. The key itself is never sent to the app.
  final bool seerrViaProxy;
  final int? seerrUserId;
  final bool seerrShowTrending;
  final String forgejoBaseUrl;

  /// True when the plugin holds the Forgejo token: update checks, update
  /// downloads and log uploads go through the plugin
  /// (`/ScrunchSync/v1/forgejo`). The token itself is never sent to the app.
  final bool forgejoViaProxy;

  /// Where Beta updates come from: 'github', 'forgejo', or '' when the plugin
  /// leaves it to the app's own setting (BACKLOG-AA79).
  final String betaSource;
  final bool splashScreenEnabled;
  final int splashScreenDurationSeconds;
  final String mainNavTabOrder;
  final String homeRowOrder;
  final String homeHiddenRows;
  final String libraryTabOrder;
  final String libraryHiddenTabs;
  final bool showTraktIntegration;
  final bool showSimklIntegration;

  /// Managed trackers only — absent (older plugin) or empty means none.
  final List<ScrunchTrackerCapabilities> trackerCapabilities;
  final bool autoSkipIntro;
  final bool autoSkipCredits;
  final bool forceSkipMarkerFallback;
  final int autoSkipDelay;
  final String introPattern;
  final String creditsPattern;
  final bool liveTvDefaultFavorites;
  final bool hideSpoilers;
  final String discoveryMaxMovieCertification;
  final String discoveryExcludedGenres;
  final String discoveryWatchRegion;
  final String discoveryStreamingPlatforms;
  final bool allowStreamReplace;

  /// Feature 42 / BACKLOG-AA18 (plugin v1.45+): whether this user may start
  /// a library scan through the plugin (admins always); an older plugin
  /// omits it (no).
  final bool allowLibraryRefresh;

  /// BACKLOG-AA88 (plugin v1.54+): whether this user may remove every account
  /// and profile from their device (admins always); an older plugin omits it
  /// (yes, as without a plugin).
  final bool allowRemoveAllAccounts;

  /// BACKLOG-AA88 (plugin v1.55+): which profiles this user may manage,
  /// "none", "own" or "all"; an older plugin omits it ("all").
  final String profileManagement;

  /// BACKLOG-AA90 (plugin v1.56+): the names of the request sheet's two
  /// buttons for this user (server default plus per-user override); blank
  /// means the app's own wording.
  final String requestLabel;
  final String request4kLabel;

  /// Feature 42 / BACKLOG-AA20 (plugin v1.45+): whether this user may use
  /// "Fix this version" (admins always; an older plugin omits it).
  final bool allowFixVersion;

  /// Feature 42 / BACKLOG-AA29 (plugin v1.45+): everything the plugin
  /// manages is locked for this user — manual overrides are ignored.
  final bool lockedByAdmin;

  /// Feature 42 / BACKLOG-AA34 (plugin v1.45+): the default tracker's
  /// service name; empty when the user chooses (or an older plugin).
  final String defaultTracker;

  /// Feature 50 / BACKLOG-AA39 (plugin v1.47+): titles per row; 0 when the
  /// user chooses (or an older plugin).
  final int rowItemLimit;

  /// Feature 53 / BACKLOG-AA53 (plugin v1.48+): the sidebar's look (`faded`
  /// or `solid`); empty when the user chooses (or an older plugin).
  final String navigationStyle;

  /// AB30: the rows on the empty Search page (`both`, `library`, `trending` or
  /// `none`) and whether recent searches are kept (`on`/`off`); empty when the
  /// user chooses (or an older plugin).
  final String searchRows;
  final String recentSearches;

  /// BACKLOG-AA62 (plugin v1.49+): the TV clock - `on`/`off` and `12`/`24`;
  /// empty when the user chooses (or an older plugin).
  final String clockEnabled;

  /// BACKLOG-AA61 (plugin v1.49+): show the Companion Remote (`on`/`off`);
  /// empty when the user chooses (or an older plugin).
  final String showCompanionRemote;

  /// Feature 71: in-app request notifications (`on`/`off`); empty when the person chooses (or an older plugin).
  final String requestNotifications;

  /// Plugin v1.66+: when Jellyfin pictures replace Scrob ones (`off`/`missing`/`always`, the
  /// `ScrobPictureMode` names); empty when the person chooses (or an older plugin).
  final String jellyfinPicturesForScrob;

  /// Plugin v1.67+ (Feature 75): how much a focused poster grows (`off`/`small`/`medium`/`large`);
  /// empty when the person chooses (or an older plugin).
  final String focusPopOut;

  /// Plugin v1.68+ (Feature 75): whether focused cards glow on TV and desktop (`on`/`off`); empty
  /// when the person chooses (or an older plugin).
  final String focusGlow;

  /// Plugin v1.69+ (Feature 76): whether content pages keep the navigation, for each kind of device
  /// (`on`/`off`); empty when the person chooses (or an older plugin).
  final String keepNavMobile;
  final String keepNavTv;
  final String keepNavDesktop;

  /// BACKLOG-AA98 (plugin v1.60+): whether Seerr's trending titles join the home hero
  /// (`on`/`off`); empty when the person chooses (or an older plugin).
  final String includeSeerrInHero;

  /// Feature 57 (plugin v1.51+): whether this device receives Send to and
  /// remote control (`on`/`off`); empty when the user chooses (or an older
  /// plugin).
  final String companionRemoteHost;

  /// Feature 77 (plugin v1.2+): this user's Send to & Remote key, base64;
  /// empty from an older plugin.
  final String companionRemoteKey;
  final String clockFormat;

  /// BACKLOG-X4 follow-up (plugin v1.35+): whether the Discovery
  /// restrictions apply to this user; an older plugin omits it (off).
  final bool discoveryRestrictionsEnabled;

  /// Plugin v1.37+: whether this user may use the Pre-release update channel.
  /// An older plugin omits it - allowed, so nothing changes until the admin
  /// upgrades.
  final bool allowPrereleaseUpdates;

  /// Plugin v1.62+: which update channel this person follows (`stable`, `beta`, `prerelease`);
  /// empty when the person chooses (or an older plugin).
  final String updateChannel;

  /// Plugin v1.64+: may cancel and refresh other people's requests without being an administrator.
  final bool canManageRequests;

  /// Plugin v1.62+: check for updates on startup (`on`/`off`); empty when the person chooses.
  final String autoCheckUpdates;
  final String episodeAction;
  // BACKLOG-Y35 follow-up (2026-10-07, real-device report — "I cannot set
  // this in the plugin which it should be able to"): General-only, not
  // per-user-overridable (matches the app's own treatment of this setting
  // as a single global toggle, not a per-profile one like its siblings
  // above).
  final bool hideWatchedContent;

  /// Feature 46 / BACKLOG-AA28 (plugin v1.40+): where watched titles are
  /// hidden — `off`/`library`/`discovery`/`both`, per user. Null from an
  /// older plugin; [hideWatchedContent] stands in then (on = both).
  final String? hideWatchedScope;

  /// BACKLOG-AA28 (plugin v1.40+): hide "Not interested" titles from Search
  /// and cast View All too, with no way back for the user. Older plugin: off.
  final bool hideNotInterestedEverywhere;

  /// Feature 48 / BACKLOG-AA31 (plugin v1.41+): seasonal Home rows +
  /// Discovery rails, and seasonal effects, per user.
  final bool seasonalRows;
  final bool seasonalRequestRows;
  final bool seasonalEffects;

  /// The seasons on for this user with their dates; null from an older
  /// plugin (the seasonal settings then stay the app's own).
  final List<SeasonWindow>? seasons;
  final bool showTraktComments;
  final bool showTmdbComments;
  final bool showScrobComments;
  final bool showScrobRecommendations;
  final bool showScrobFriendsRatings;

  const ScrunchSyncKeys({
    required this.scrobApiKey,
    this.scrobUsername = '',
    this.scrobBaseUrl = '',
    this.tmdbViaProxy = false,
    this.tmdbImagesViaProxy = false,
    this.traktClientId = '',
    this.traktClientSecret = '',
    this.simklClientId = '',
    this.showMediaSourceBadges = false,
    this.mediaSourceBadgePosition = 'topLeft',
    this.badgeStreamingLabel = '',
    this.localCopyLabel = '',
    this.tagRules = '',
    this.tagRulesManaged = false,
    this.downloadsMobile = '',
    this.downloadsTv = '',
    this.downloadsDesktop = '',
    this.showCollectionRows = false,
    this.collectionRowsSource = 'collections',
    this.collectionRowsTagName = '',
    this.collectionRowsTagLimit = 10,
    this.seerrBaseUrl = '',
    this.seerrViaProxy = false,
    this.seerrUserId,
    this.seerrShowTrending = true,
    this.forgejoBaseUrl = '',
    this.forgejoViaProxy = false,
    this.betaSource = '',
    this.splashScreenEnabled = true,
    this.splashScreenDurationSeconds = 2,
    this.mainNavTabOrder = '',
    this.homeRowOrder = '',
    this.homeHiddenRows = '',
    this.libraryTabOrder = '',
    this.libraryHiddenTabs = '',
    this.showTraktIntegration = true,
    this.showSimklIntegration = true,
    this.trackerCapabilities = const [],
    this.autoSkipIntro = false,
    this.autoSkipCredits = false,
    this.forceSkipMarkerFallback = false,
    this.autoSkipDelay = 5,
    this.introPattern = '',
    this.creditsPattern = '',
    this.liveTvDefaultFavorites = false,
    this.hideSpoilers = false,
    this.discoveryMaxMovieCertification = '',
    this.discoveryExcludedGenres = '',
    this.discoveryWatchRegion = '',
    this.discoveryStreamingPlatforms = '',
    this.allowStreamReplace = false,
    this.allowLibraryRefresh = false,
    this.allowRemoveAllAccounts = true,
    this.profileManagement = 'all',
    this.requestLabel = '',
    this.request4kLabel = '',
    this.allowFixVersion = false,
    this.lockedByAdmin = false,
    this.defaultTracker = '',
    this.rowItemLimit = 0,
    this.navigationStyle = '',
    this.searchRows = '',
    this.recentSearches = '',
    this.clockEnabled = '',
    this.showCompanionRemote = '',
    this.requestNotifications = '',
    this.jellyfinPicturesForScrob = '',
    this.focusPopOut = '',
    this.focusGlow = '',
    this.keepNavMobile = '',
    this.keepNavTv = '',
    this.keepNavDesktop = '',
    this.includeSeerrInHero = '',
    this.companionRemoteHost = '',
    this.companionRemoteKey = '',
    this.clockFormat = '',
    this.discoveryRestrictionsEnabled = false,
    this.allowPrereleaseUpdates = true,
    this.updateChannel = '',
    this.canManageRequests = false,
    this.autoCheckUpdates = '',
    this.episodeAction = 'play',
    this.hideWatchedContent = false,
    this.hideWatchedScope,
    this.hideNotInterestedEverywhere = false,
    this.seasonalRows = true,
    this.seasonalRequestRows = true,
    this.seasonalEffects = true,
    this.seasons,
    this.showTraktComments = false,
    this.showTmdbComments = false,
    this.showScrobComments = false,
    this.showScrobRecommendations = false,
    this.showScrobFriendsRatings = false,
  });

  factory ScrunchSyncKeys.fromJson(Map<String, dynamic> json) => ScrunchSyncKeys(
    scrobApiKey: json['ScrobApiKey'] as String? ?? '',
    scrobUsername: json['ScrobUsername'] as String? ?? '',
    scrobBaseUrl: json['ScrobBaseUrl'] as String? ?? '',
    tmdbViaProxy: json['TmdbViaProxy'] as bool? ?? false,
    tmdbImagesViaProxy: json['TmdbImagesViaProxy'] as bool? ?? false,
    traktClientId: json['TraktClientId'] as String? ?? '',
    traktClientSecret: json['TraktClientSecret'] as String? ?? '',
    simklClientId: json['SimklClientId'] as String? ?? '',
    showMediaSourceBadges: json['ShowMediaSourceBadges'] as bool? ?? false,
    mediaSourceBadgePosition: json['MediaSourceBadgePosition'] as String? ?? 'topLeft',
    badgeStreamingLabel: json['BadgeStreamingLabel'] as String? ?? '',
    localCopyLabel: json['LocalCopyLabel'] as String? ?? '',
    tagRules: json['TagRules'] as String? ?? '',
    tagRulesManaged: json['TagRulesManaged'] as bool? ?? false,
    downloadsMobile: json['DownloadsMobile'] as String? ?? '',
    downloadsTv: json['DownloadsTv'] as String? ?? '',
    downloadsDesktop: json['DownloadsDesktop'] as String? ?? '',
    showCollectionRows: json['ShowCollectionRows'] as bool? ?? false,
    collectionRowsSource: json['CollectionRowsSource'] as String? ?? 'collections',
    collectionRowsTagName: json['CollectionRowsTagName'] as String? ?? '',
    collectionRowsTagLimit: json['CollectionRowsTagLimit'] as int? ?? 10,
    seerrBaseUrl: json['SeerrBaseUrl'] as String? ?? '',
    seerrViaProxy: json['SeerrViaProxy'] as bool? ?? false,
    seerrUserId: json['SeerrUserId'] as int?,
    seerrShowTrending: json['SeerrShowTrending'] as bool? ?? true,
    forgejoBaseUrl: json['ForgejoBaseUrl'] as String? ?? '',
    forgejoViaProxy: json['ForgejoViaProxy'] as bool? ?? false,
    betaSource: json['BetaSource'] as String? ?? '',
    splashScreenEnabled: json['SplashScreenEnabled'] as bool? ?? true,
    splashScreenDurationSeconds: json['SplashScreenDurationSeconds'] as int? ?? 2,
    mainNavTabOrder: json['MainNavTabOrder'] as String? ?? '',
    homeRowOrder: json['HomeRowOrder'] as String? ?? '',
    homeHiddenRows: json['HomeHiddenRows'] as String? ?? '',
    libraryTabOrder: json['LibraryTabOrder'] as String? ?? '',
    libraryHiddenTabs: json['LibraryHiddenTabs'] as String? ?? '',
    showTraktIntegration: json['ShowTraktIntegration'] as bool? ?? true,
    showSimklIntegration: json['ShowSimklIntegration'] as bool? ?? true,
    trackerCapabilities: [
      for (final entry in (json['TrackerCapabilities'] as List? ?? const []))
        if (entry is Map<String, dynamic>) ScrunchTrackerCapabilities.fromJson(entry),
    ],
    autoSkipIntro: json['AutoSkipIntro'] as bool? ?? false,
    autoSkipCredits: json['AutoSkipCredits'] as bool? ?? false,
    forceSkipMarkerFallback: json['ForceSkipMarkerFallback'] as bool? ?? false,
    autoSkipDelay: json['AutoSkipDelay'] as int? ?? 5,
    introPattern: json['IntroPattern'] as String? ?? '',
    creditsPattern: json['CreditsPattern'] as String? ?? '',
    liveTvDefaultFavorites: json['LiveTvDefaultFavorites'] as bool? ?? false,
    hideSpoilers: json['HideSpoilers'] as bool? ?? false,
    discoveryMaxMovieCertification: json['DiscoveryMaxMovieCertification'] as String? ?? '',
    discoveryExcludedGenres: json['DiscoveryExcludedGenres'] as String? ?? '',
    discoveryWatchRegion: json['DiscoveryWatchRegion'] as String? ?? '',
    discoveryStreamingPlatforms: json['DiscoveryStreamingPlatforms'] as String? ?? '',
    allowStreamReplace: json['AllowStreamReplace'] as bool? ?? false,
    allowLibraryRefresh: json['AllowLibraryRefresh'] as bool? ?? false,
    allowRemoveAllAccounts: json['AllowRemoveAllAccounts'] as bool? ?? true,
    profileManagement: json['ProfileManagement'] as String? ?? 'all',
    requestLabel: json['RequestLabel'] as String? ?? '',
    request4kLabel: json['Request4kLabel'] as String? ?? '',
    allowFixVersion: json['AllowFixVersion'] as bool? ?? false,
    lockedByAdmin: json['LockedByAdmin'] as bool? ?? false,
    defaultTracker: json['DefaultTracker'] as String? ?? '',
    rowItemLimit: json['RowItemLimit'] as int? ?? 0,
    navigationStyle: json['NavigationStyle'] as String? ?? '',
    searchRows: json['SearchRows'] as String? ?? '',
    recentSearches: json['RecentSearches'] as String? ?? '',
    clockEnabled: json['ClockEnabled'] as String? ?? '',
    showCompanionRemote: json['ShowCompanionRemote'] as String? ?? '',
    requestNotifications: json['RequestNotifications'] as String? ?? '',
    jellyfinPicturesForScrob: json['JellyfinPicturesForScrob'] as String? ?? '',
    focusPopOut: json['FocusPopOut'] as String? ?? '',
    focusGlow: json['FocusGlow'] as String? ?? '',
    keepNavMobile: json['KeepNavMobile'] as String? ?? '',
    keepNavTv: json['KeepNavTv'] as String? ?? '',
    keepNavDesktop: json['KeepNavDesktop'] as String? ?? '',
    includeSeerrInHero: json['IncludeSeerrInHero'] as String? ?? '',
    companionRemoteHost: json['CompanionRemoteHost'] as String? ?? '',
    companionRemoteKey: json['CompanionRemoteKey'] as String? ?? '',
    clockFormat: json['ClockFormat'] as String? ?? '',
    discoveryRestrictionsEnabled: json['DiscoveryRestrictionsEnabled'] as bool? ?? false,
    allowPrereleaseUpdates: json['AllowPrereleaseUpdates'] as bool? ?? true,
    updateChannel: json['UpdateChannel'] as String? ?? '',
    canManageRequests: json['CanManageRequests'] as bool? ?? false,
    autoCheckUpdates: json['AutoCheckUpdates'] as String? ?? '',
    episodeAction: json['EpisodeAction'] as String? ?? 'play',
    hideWatchedContent: json['HideWatchedContent'] as bool? ?? false,
    hideWatchedScope: (json['HideWatchedScope'] as String?)?.toLowerCase(),
    hideNotInterestedEverywhere: json['HideNotInterestedEverywhere'] as bool? ?? false,
    seasonalRows: json['SeasonalRows'] as bool? ?? true,
    seasonalRequestRows: json['SeasonalRequestRows'] as bool? ?? true,
    seasonalEffects: json['SeasonalEffects'] as bool? ?? true,
    seasons: json['Seasons'] is List
        ? [for (final item in json['Seasons'] as List) ?SeasonWindow.fromJson(item)]
        : null,
    showTraktComments: json['ShowTraktComments'] as bool? ?? false,
    showTmdbComments: json['ShowTmdbComments'] as bool? ?? false,
    showScrobComments: json['ShowScrobComments'] as bool? ?? false,
    showScrobRecommendations: json['ShowScrobRecommendations'] as bool? ?? false,
    showScrobFriendsRatings: json['ShowScrobFriendsRatings'] as bool? ?? false,
  );
}

/// Reads (never writes) from a Scrunchee Sync Jellyfin plugin instance, if
/// one is installed on the connected Jellyfin server. Entirely optional —
/// most Jellyfin servers won't have this plugin at all, so every failure
/// mode (plugin absent, network error, malformed response) returns null
/// rather than throwing; callers just keep whatever local value the user
/// already has.
/// The Jellyfin session headers Scrunchee Sync's endpoints are called with,
/// also used for its Seerr proxy (see `SeerrClient.authenticateViaPlugin`).
/// Same Device and Version as the app's own Jellyfin calls
/// ([JellyfinClientIdentity]), so the server sees one device, not two.
Map<String, String> scrunchSyncAuthHeaders({required String accessToken, required String deviceId}) => {
  'Authorization': buildJellyfinAuthHeader(
    clientName: 'Scrunchee',
    clientVersion: JellyfinClientIdentity.version,
    deviceName: JellyfinClientIdentity.deviceName,
    deviceId: deviceId,
    accessToken: accessToken,
  ),
  'X-Emby-Token': accessToken,
};

/// Why a call to Scrunchee Sync failed, for "Couldn't reach Scrunchee Sync
/// (reason)" (CON-02).
enum ScrunchSyncFailure { signIn, server, timeout, network, badAnswer }

/// What [ScrunchSyncClient.fetchKeysOrReason] got: the keys, no plugin on
/// the server (404), or a failed call and why.
class ScrunchSyncKeysFetch {
  final ScrunchSyncKeys? keys;
  final ScrunchSyncFailure? failure;

  /// The HTTP status behind [ScrunchSyncFailure.server] or
  /// [ScrunchSyncFailure.badAnswer].
  final int? status;

  const ScrunchSyncKeysFetch.found(ScrunchSyncKeys this.keys) : failure = null, status = null;
  const ScrunchSyncKeysFetch.notInstalled() : keys = null, failure = null, status = null;
  const ScrunchSyncKeysFetch.failed(ScrunchSyncFailure this.failure, {this.status}) : keys = null;
}

/// The reason in a non-200 answer from the plugin. Its endpoints produce
/// JSON, so a message comes as a JSON string with an apostrophe escaped
/// (`"isn\u0027t"`); decoded, not just stripped of its quotes. Anything else
/// is shown as the text it is, or `HTTP <status>` when empty.
String pluginErrorText(int status, String body) {
  final text = body.trim();
  if (text.startsWith('"')) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is String && decoded.trim().isNotEmpty) return decoded.trim();
    } on FormatException {
      // Not JSON after all: fall through to the text.
    }
  }
  final reason = text.replaceAll('"', '');
  return reason.isEmpty ? 'HTTP $status' : reason;
}

class ScrunchSyncClient {
  final String baseUrl;
  final String accessToken;
  final String deviceId;
  final http.Client _http;

  ScrunchSyncClient({required this.baseUrl, required this.accessToken, required this.deviceId, http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  void dispose() => _http.close();

  /// Fetches every key/setting this plugin holds for the calling user (see
  /// [ScrunchSyncKeys]'s own doc comment for the full list).
  /// Returns null when the plugin isn't installed (404), the request fails
  /// for any other reason, or the response isn't the expected shape — for
  /// callers that only need the keys; [fetchKeysOrReason] says which.
  Future<ScrunchSyncKeys?> fetchKeys() async => (await fetchKeysOrReason()).keys;

  /// [fetchKeys], telling "no plugin" (404) apart from a failed call
  /// (CON-02): a refused sign-in, a server error, no answer in time or no
  /// connection should say "couldn't reach", not "nothing found".
  Future<ScrunchSyncKeysFetch> fetchKeysOrReason() async {
    try {
      final response = await _http
          .get(Uri.parse('$baseUrl/ScrunchSync/v1/keys'), headers: _authHeaders())
          .timeout(const Duration(seconds: 8));
      final status = response.statusCode;
      if (status == 404) return const ScrunchSyncKeysFetch.notInstalled();
      if (status == 401 || status == 403) return const ScrunchSyncKeysFetch.failed(ScrunchSyncFailure.signIn);
      if (status != 200) return ScrunchSyncKeysFetch.failed(ScrunchSyncFailure.server, status: status);
      final Object? data;
      try {
        data = jsonDecode(response.body);
      } on FormatException {
        return ScrunchSyncKeysFetch.failed(ScrunchSyncFailure.badAnswer, status: status);
      }
      if (data is! Map<String, dynamic>)
        return ScrunchSyncKeysFetch.failed(ScrunchSyncFailure.badAnswer, status: status);
      return ScrunchSyncKeysFetch.found(ScrunchSyncKeys.fromJson(data));
    } on TimeoutException {
      return const ScrunchSyncKeysFetch.failed(ScrunchSyncFailure.timeout);
    } catch (e) {
      appLogger.d('ScrunchSync GET /keys failed', error: e);
      return const ScrunchSyncKeysFetch.failed(ScrunchSyncFailure.network);
    }
  }

  Map<String, String> _authHeaders({bool json = false}) => {
    ...scrunchSyncAuthHeaders(accessToken: accessToken, deviceId: deviceId),
    'Accept': 'application/json',
    if (json) 'Content-Type': 'application/json',
  };

  /// BACKLOG-X5 (plugin v1.34+): removes a stream-only title's file from its
  /// Radarr/Sonarr and from Seerr (file first, then Seerr), then files a
  /// download request as this user. The plugin enforces the server /
  /// per-user "allow stream replace" setting itself.
  Future<SeerrRemovalResult> replaceStream({required int tmdbId, required bool isMovie}) async {
    try {
      final response = await _http
          .post(
            Uri.parse('$baseUrl/ScrunchSync/v1/seerr/replace-stream'),
            headers: _authHeaders(json: true),
            body: jsonEncode({'tmdbId': tmdbId, 'mediaType': isMovie ? 'movie' : 'tv'}),
          )
          .timeout(const Duration(seconds: 90));
      // Logged so a failure shows up in a shared log (2026-10-12: the first
      // D23 report's log had no trace of the call at all).
      appLogger.d('ScrunchSync POST /seerr/replace-stream (tmdb $tmdbId) -> ${response.statusCode} ${response.body}');
      return SeerrRemovalResult.fromResponse(response.statusCode, response.body);
    } catch (e) {
      appLogger.w('ScrunchSync replace-stream failed', error: e);
      return SeerrRemovalResult(error: e.toString());
    }
  }

  /// Feature 42 / BACKLOG-AA18 (plugin v1.45+): starts Jellyfin's library
  /// scan, or reports the one already running. The plugin checks the
  /// permission and cooldowns itself.
  ///
  /// With [libraryId] (BACKLOG-AA84, plugin v1.53+) only that library is
  /// scanned: [mode] `scan` looks for new and changed files, `metadata` also
  /// searches for missing metadata and images. Without it, every library.
  Future<LibraryRefreshStatus> startLibraryRefresh({
    String? libraryId,
    LibraryRefreshMode mode = LibraryRefreshMode.scan,
  }) => _libraryRefresh('POST', libraryId: libraryId, mode: mode);

  /// The library scan's state now (see [startLibraryRefresh]).
  Future<LibraryRefreshStatus> libraryRefreshStatus({String? libraryId}) =>
      _libraryRefresh('GET', libraryId: libraryId);

  Future<LibraryRefreshStatus> _libraryRefresh(String method, {String? libraryId, LibraryRefreshMode? mode}) async {
    try {
      final path = libraryId == null ? 'library/refresh' : 'library/${Uri.encodeComponent(libraryId)}/refresh';
      var uri = Uri.parse('$baseUrl/ScrunchSync/v1/$path');
      if (libraryId != null && mode != null) uri = uri.replace(queryParameters: {'mode': mode.name});
      final response =
          await (method == 'POST' ? _http.post(uri, headers: _authHeaders()) : _http.get(uri, headers: _authHeaders()))
              .timeout(const Duration(seconds: 20));
      appLogger.d('ScrunchSync $method /$path -> ${response.statusCode} ${response.body}');
      return LibraryRefreshStatus.fromResponse(response.statusCode, response.body);
    } catch (e) {
      appLogger.w('ScrunchSync library refresh failed', error: e);
      return LibraryRefreshStatus(error: e.toString());
    }
  }

  /// Feature 42 / BACKLOG-AA20 (plugin v1.45+): blocklists the release
  /// behind Jellyfin item [itemId]'s file in the Radarr/Sonarr that has it,
  /// deletes the file and searches for another. The plugin checks the
  /// permission itself.
  Future<FixVersionResult> fixVersion({required String itemId, required FixVersionReason reason}) async {
    try {
      final response = await _http
          .post(
            Uri.parse('$baseUrl/ScrunchSync/v1/seerr/fix-version'),
            headers: _authHeaders(json: true),
            body: jsonEncode({'ItemId': itemId, 'Reason': reason.name}),
          )
          .timeout(const Duration(minutes: 4));
      appLogger.d(
        'ScrunchSync POST /seerr/fix-version ($itemId, ${reason.name}) -> ${response.statusCode} ${response.body}',
      );
      return FixVersionResult.fromResponse(response.statusCode, response.body);
    } catch (e) {
      appLogger.w('ScrunchSync fix-version failed', error: e);
      return FixVersionResult(error: e.toString());
    }
  }

  /// Where a fix started by [fixVersion] has got to; null when it couldn't
  /// be checked.
  Future<FixVersionState?> fixVersionStatus(FixVersionTicket ticket) async {
    try {
      final uri = Uri.parse('$baseUrl/ScrunchSync/v1/seerr/fix-version/status').replace(
        queryParameters: {
          'isMovie': '${ticket.isMovie}',
          'instanceId': '${ticket.instanceId}',
          'arrItemId': '${ticket.arrItemId}',
          if (ticket.episodeIds.isNotEmpty) 'episodeIds': ticket.episodeIds.join(','),
        },
      );
      final response = await _http.get(uri, headers: _authHeaders()).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        appLogger.d('ScrunchSync GET /seerr/fix-version/status -> ${response.statusCode} ${response.body}');
        return null;
      }
      final data = jsonDecode(response.body);
      final state = data is Map ? data['State'] : null;
      return FixVersionState.values.where((s) => s.name == state).firstOrNull;
    } catch (e) {
      appLogger.d('ScrunchSync fix-version status failed', error: e);
      return null;
    }
  }

  /// BACKLOG-D23 (plugin v1.34+): cancels one of this user's own Seerr
  /// requests. A not-yet-downloaded title is also removed from its
  /// Radarr/Sonarr; already-downloaded media is only deleted when
  /// [deleteMedia] is true.
  Future<SeerrRemovalResult> cancelRequest(int requestId, {bool deleteMedia = false}) async {
    try {
      final response = await _http
          .delete(
            Uri.parse('$baseUrl/ScrunchSync/v1/seerr/request/$requestId?deleteMedia=$deleteMedia'),
            headers: _authHeaders(),
          )
          .timeout(const Duration(seconds: 90));
      appLogger.d(
        'ScrunchSync DELETE /seerr/request/$requestId?deleteMedia=$deleteMedia -> ${response.statusCode} ${response.body}',
      );
      return SeerrRemovalResult.fromResponse(response.statusCode, response.body);
    } catch (e) {
      appLogger.w('ScrunchSync cancel-request failed', error: e);
      return SeerrRemovalResult(error: e.toString());
    }
  }

  /// Feature 71 (plugin v1.63+): refreshes a stuck request - the title is removed from Radarr/Sonarr,
  /// the request is deleted and filed again as its original requester. The owner may refresh their
  /// own request, an administrator anyone's.
  Future<SeerrRemovalResult> refreshRequest(int requestId) async {
    try {
      final response = await _http
          .post(Uri.parse('$baseUrl/ScrunchSync/v1/seerr/request/$requestId/refresh'), headers: _authHeaders())
          .timeout(const Duration(seconds: 120));
      appLogger.d('ScrunchSync POST /seerr/request/$requestId/refresh -> ${response.statusCode} ${response.body}');
      return SeerrRemovalResult.fromResponse(response.statusCode, response.body);
    } catch (e) {
      appLogger.w('ScrunchSync refresh-request failed', error: e);
      return SeerrRemovalResult(error: e.toString());
    }
  }

  /// Plugin v1.66+: which Scrob account belongs to which Jellyfin user, for everyone with a Scrob
  /// key and a Jellyfin picture. Null when the plugin can't say (none, older than v1.66, offline).
  Future<List<ScrunchScrobPictureLink>?> fetchScrobPictureLinks() async {
    try {
      final response = await _http
          .get(Uri.parse('$baseUrl/ScrunchSync/v1/scrob-pictures'), headers: _authHeaders())
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body);
      if (data is! List) return null;
      return [
        for (final e in data)
          if (e is Map && e['ScrobUserId'] is int && e['JellyfinUserId'] is String)
            ScrunchScrobPictureLink(
              scrobUserId: e['ScrobUserId'] as int,
              jellyfinUserId: e['JellyfinUserId'] as String,
              imageTag: e['ImageTag'] as String? ?? '',
            ),
      ];
    } catch (e) {
      appLogger.d('ScrunchSync /scrob-pictures failed', error: e);
      return null;
    }
  }

  /// Feature 46 / BACKLOG-AA27 (plugin v1.40+): this user's own Discovery
  /// "Not interested" and marked-watched lists as the plugin stores them.
  Future<ScrunchHiddenTitlesResult> fetchHiddenTitles() =>
      _hiddenTitlesCall(() => _http.get(Uri.parse('$baseUrl/ScrunchSync/v1/hidden'), headers: _authHeaders()));

  /// Applies [changes] in order to this user's lists and returns the result.
  Future<ScrunchHiddenTitlesResult> updateHiddenTitles(List<ScrunchHiddenTitleChange> changes) => _hiddenTitlesCall(
    () => _http.post(
      Uri.parse('$baseUrl/ScrunchSync/v1/hidden'),
      headers: _authHeaders(json: true),
      body: jsonEncode({
        'Changes': [for (final c in changes) c.toJson()],
      }),
    ),
  );

  Future<ScrunchHiddenTitlesResult> _hiddenTitlesCall(Future<http.Response> Function() send) async {
    try {
      final response = await send().timeout(const Duration(seconds: 10));
      // No plugin, or one older than v1.40: nowhere to save to.
      if (response.statusCode == 404) return const ScrunchHiddenTitlesResult.unsupported();
      if (response.statusCode != 200) {
        appLogger.w('ScrunchSync /hidden -> ${response.statusCode} ${response.body}');
        return const ScrunchHiddenTitlesResult.failed();
      }
      final data = jsonDecode(response.body);
      if (data is! Map<String, dynamic>) return const ScrunchHiddenTitlesResult.failed();
      List<String> keys(String field) => [
        for (final e in (data[field] as List? ?? const []))
          if (e is Map && e['Key'] is String) e['Key'] as String,
      ];
      return ScrunchHiddenTitlesResult(notInterested: keys('NotInterested'), markedWatched: keys('MarkedWatched'));
    } catch (e) {
      appLogger.w('ScrunchSync /hidden failed', error: e);
      return const ScrunchHiddenTitlesResult.failed();
    }
  }
}

/// One Scrob account and the Jellyfin user it belongs to ([ScrunchSyncClient.fetchScrobPictureLinks]).
class ScrunchScrobPictureLink {
  final int scrobUserId;
  final String jellyfinUserId;

  /// Changes whenever the Jellyfin picture does.
  final String imageTag;

  const ScrunchScrobPictureLink({required this.scrobUserId, required this.jellyfinUserId, required this.imageTag});
}

/// Which of the plugin's two hidden-titles lists a change targets.
enum ScrunchHiddenList { notInterested, markedWatched }

/// One add/remove for [ScrunchSyncClient.updateHiddenTitles]. [key] is the
/// app's `m:<tmdbId>` / `s:<tmdbId>`; [title] is only for the admin page.
class ScrunchHiddenTitleChange {
  final ScrunchHiddenList list;
  final String key;
  final bool remove;
  final String? title;

  const ScrunchHiddenTitleChange({required this.list, required this.key, this.remove = false, this.title});

  Map<String, dynamic> toJson() => {
    'List': list.name,
    'Key': key,
    'Remove': remove,
    if (title != null && title!.isNotEmpty) 'Title': title,
  };

  /// One line per change, for the offline queue: `<list>|<+|->|<key>|<title>`.
  String encode() => '${list.name}|${remove ? '-' : '+'}|$key|${title ?? ''}';

  static ScrunchHiddenTitleChange? decode(String line) {
    final parts = line.split('|');
    if (parts.length < 3) return null;
    final list = ScrunchHiddenList.values.where((l) => l.name == parts[0]).firstOrNull;
    if (list == null || (parts[1] != '+' && parts[1] != '-')) return null;
    final title = parts.length > 3 ? parts.sublist(3).join('|') : '';
    return ScrunchHiddenTitleChange(
      list: list,
      key: parts[2],
      remove: parts[1] == '-',
      title: title.isEmpty ? null : title,
    );
  }
}

/// Outcome of a hidden-titles call: the lists ([ok]), no store to save to
/// ([unsupported] — no plugin or an older one), or a failure worth retrying.
class ScrunchHiddenTitlesResult {
  final List<String>? notInterested;
  final List<String>? markedWatched;
  final bool unsupported;

  const ScrunchHiddenTitlesResult({required List<String> this.notInterested, required List<String> this.markedWatched})
    : unsupported = false;

  const ScrunchHiddenTitlesResult.unsupported() : notInterested = null, markedWatched = null, unsupported = true;

  const ScrunchHiddenTitlesResult.failed() : notInterested = null, markedWatched = null, unsupported = false;

  bool get ok => notInterested != null;
}

/// The library scan's state from the plugin (Feature 42 / BACKLOG-AA18).
/// What a per-library refresh does (BACKLOG-AA84); [name] is the plugin's `mode`.
enum LibraryRefreshMode { scan, metadata }

class LibraryRefreshStatus {
  /// "idle", "running" or "cancelling".
  final String state;

  /// The running scan's progress, 0–100.
  final double? progress;

  /// Seconds until this user may start another scan (0 = now).
  final int cooldownSeconds;

  /// Whether this call started the scan.
  final bool started;

  /// Refused because of a cooldown (HTTP 429) — [cooldownSeconds] says how long.
  final bool coolingDown;

  final String? error;

  const LibraryRefreshStatus({
    this.state = 'idle',
    this.progress,
    this.cooldownSeconds = 0,
    this.started = false,
    this.coolingDown = false,
    this.error,
  });

  bool get running => state != 'idle';

  factory LibraryRefreshStatus.fromResponse(int status, String body) {
    if (status == 200 || status == 429) {
      try {
        final data = jsonDecode(body);
        if (data is Map<String, dynamic>) {
          return LibraryRefreshStatus(
            state: data['State'] as String? ?? 'idle',
            progress: (data['Progress'] as num?)?.toDouble(),
            cooldownSeconds: (data['CooldownSeconds'] as num?)?.toInt() ?? 0,
            started: data['Started'] as bool? ?? false,
            coolingDown: status == 429,
          );
        }
      } catch (_) {}
    }
    return LibraryRefreshStatus(error: pluginErrorText(status, body));
  }
}

/// Outcome of a plugin-side Seerr removal ([ScrunchSyncClient.replaceStream] /
/// [ScrunchSyncClient.cancelRequest]). `removed` and `requested` are
/// separate so a half-finished sequence is visible to the UI.
class SeerrRemovalResult {
  final bool removed;
  final bool requested;
  final String? error;

  const SeerrRemovalResult({this.removed = false, this.requested = false, this.error});

  bool get ok => error == null && removed;

  factory SeerrRemovalResult.fromResponse(int status, String body) {
    if (status == 200) {
      try {
        final data = jsonDecode(body);
        if (data is Map<String, dynamic>) {
          return SeerrRemovalResult(
            removed: data['Removed'] as bool? ?? false,
            requested: data['Requested'] as bool? ?? false,
            error: data['Error'] as String?,
          );
        }
      } catch (_) {}
    }
    return SeerrRemovalResult(error: pluginErrorText(status, body));
  }
}

/// Feature 42 / BACKLOG-AA20: why a file is being replaced (also the Seerr
/// issue's type and text).
enum FixVersionReason { wontPlay, badQuality, wrongLanguage, badAudioOrSubs }

/// Where a "Fix this version" has got to: no download yet, downloading, the
/// arr has the new file (Jellyfin not yet), or Jellyfin has it.
enum FixVersionState { searching, downloading, imported, ready }

/// What the plugin needs to check a fix's progress.
class FixVersionTicket {
  final bool isMovie;
  final int instanceId;
  final int arrItemId;
  final List<int> episodeIds;

  const FixVersionTicket({
    required this.isMovie,
    required this.instanceId,
    required this.arrItemId,
    this.episodeIds = const [],
  });

  Map<String, dynamic> toJson() => {
    'IsMovie': isMovie,
    'InstanceId': instanceId,
    'ArrItemId': arrItemId,
    'EpisodeIds': episodeIds,
  };

  static FixVersionTicket? fromJson(Object? json) {
    if (json is! Map) return null;
    final instanceId = json['InstanceId'];
    final arrItemId = json['ArrItemId'];
    if (instanceId is! int || arrItemId is! int) return null;
    return FixVersionTicket(
      isMovie: json['IsMovie'] == true,
      instanceId: instanceId,
      arrItemId: arrItemId,
      episodeIds: [
        for (final e in (json['EpisodeIds'] as List? ?? const []))
          if (e is int) e,
      ],
    );
  }
}

/// Outcome of [ScrunchSyncClient.fixVersion]; each step is separate so a
/// half-finished fix is visible.
class FixVersionResult {
  final bool blocklisted;
  final bool deleted;
  final bool searching;
  final FixVersionTicket? ticket;
  final String? error;

  const FixVersionResult({
    this.blocklisted = false,
    this.deleted = false,
    this.searching = false,
    this.ticket,
    this.error,
  });

  bool get ok => error == null && deleted && searching;

  factory FixVersionResult.fromResponse(int status, String body) {
    if (status == 200) {
      try {
        final data = jsonDecode(body);
        if (data is Map<String, dynamic>) {
          return FixVersionResult(
            blocklisted: data['Blocklisted'] as bool? ?? false,
            deleted: data['Deleted'] as bool? ?? false,
            searching: data['Searching'] as bool? ?? false,
            ticket: FixVersionTicket.fromJson(data['Ticket']),
            error: data['Error'] as String?,
          );
        }
      } catch (_) {}
    }
    return FixVersionResult(error: pluginErrorText(status, body));
  }
}
