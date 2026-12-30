import 'dart:async';
import '../media/ids.dart';
import 'dart:io';
import 'dart:math' as math;

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../navigation/profile_navigation_scope.dart';
import '../providers/seerr_provider.dart';
import '../services/scrunch_sync_client.dart';
import '../services/jellyfin_client.dart';
import '../profiles/active_profile_provider.dart';
import '../services/device_performance.dart';
import '../services/image_cache_service.dart';
import '../services/tmdb_client.dart';
import 'package:flutter/services.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/app_icon.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/collapsible_text.dart';
import '../widgets/fix_version_flow.dart';
import '../widgets/media_detail/detail_pill_chip.dart';
import '../widgets/media_detail/detail_title_text.dart';
import '../widgets/hover_label.dart';
import '../widgets/media_detail/expanding_icon_action_button.dart';
import '../widgets/rating_bottom_sheet.dart';
import 'context_landing_screen.dart';

import '../focus/dpad_navigator.dart';
import '../focus/focus_theme.dart';
import '../focus/focusable_action_bar.dart';
import '../focus/focusable_wrapper.dart';
import '../focus/key_event_utils.dart';
import '../focus/input_mode_tracker.dart';
import '../media/library_query.dart';
import '../media/media_hub.dart';
import '../utils/provider_extensions.dart';
import '../utils/plex_season_display.dart';
import '../utils/external_ids.dart';
import '../media/media_item.dart';
import '../media/episode_collection.dart';
import '../media/media_item_types.dart';
import '../media/media_kind.dart';
import '../media/media_backend.dart';
import '../media/media_role.dart';
import '../models/tmdb/tmdb_cast_member.dart';
import '../media/paged_media_list_state.dart';
import '../widgets/media_rating_badge.dart';
import '../widgets/tag_badge.dart';
import '../services/downloads_availability.dart';
import '../services/tag_rules.dart';
import '../utils/tag_rule_download.dart';
import '../utils/media_label_matcher.dart';
import '../i18n/strings.g.dart';
import '../widgets/optimized_media_image.dart';
import '../utils/media_image_helper.dart';
import '../utils/media_quality_labels.dart';
import '../services/plex_client.dart';
import '../media/media_server_client.dart';
import '../services/media_list_playback_launcher.dart';
import '../utils/content_rating_filter.dart';
import '../utils/content_utils.dart';
import '../utils/rating_utils.dart';
import '../utils/play_button_label.dart';
import '../models/download_models.dart';
import '../services/download_storage_service.dart';
import '../utils/download_version_utils.dart';
import '../utils/download_utils.dart';
import '../services/settings_service.dart';
import '../services/watch_actions.dart';
import '../services/watch_state/watch_state_service.dart';
import '../services/watch_state/watch_state_snackbar.dart';
import '../widgets/settings_builder.dart';
import '../utils/grid_size_calculator.dart';
import '../utils/layout_constants.dart';
import '../models/trakt/trakt_ids.dart';
import '../providers/download_provider.dart';
import '../providers/offline_watch_provider.dart';
import '../providers/comments_provider.dart';
import '../models/scrob/scrob_rating.dart';
import '../models/scrob/scrob_watcher.dart';
import '../providers/scrob_ratings_provider.dart';
import '../providers/trakt_friends_activity_provider.dart';
import '../providers/watch_state_store.dart';
import '../services/trackers/tracker_id_resolver.dart';
import '../services/row_item_limit.dart';
import '../widgets/friends_rail_section.dart';
import '../widgets/scrob_watchers_row.dart';
import '../widgets/trakt_comments_section.dart';
import '../utils/app_logger.dart';
import '../utils/formatters.dart';
import '../utils/scroll_utils.dart';
import '../utils/dialogs.dart';
import '../utils/snackbar_helper.dart';
import '../utils/video_player_navigation.dart';
import '../widgets/app_bar_back_button.dart';
import '../widgets/circular_icon_action_button.dart';
import '../widgets/title_page_corner_buttons.dart';
import '../widgets/horizontal_scroll_with_arrows.dart';
import '../widgets/media_context_menu.dart';
import 'libraries/state_messages.dart';
import '../widgets/overlay_sheet.dart';
import '../widgets/placeholder_container.dart';
import '../mixins/watch_state_aware.dart';
import '../mixins/deletion_aware.dart';
import '../mixins/mounted_set_state_mixin.dart';
import '../mixins/server_bound_media_mixin.dart';
import '../utils/watch_state_notifier.dart';
import '../utils/deletion_notifier.dart';
import '../utils/global_key_utils.dart';
import '../widgets/episode_card.dart';
import '../media/discover_media_item.dart';
import '../media/landing_context.dart';
import '../widgets/focusable_tab_chip.dart';
import '../widgets/generic_hub_row.dart' show HubRowTrailing;
import '../widgets/hub_row_list.dart';
import '../widgets/loading_indicator_box.dart';
import '../widgets/rasterized_gradient.dart';
import '../widgets/tv_spotlight_background.dart';
import '../navigation/tab_navigator.dart';

part 'media_detail/parts/seasons_episodes.dart';
part 'media_detail/parts/tv_layout.dart';
part 'media_detail/parts/focus_scroll.dart';
part 'media_detail/parts/loaders.dart';
part 'media_detail/parts/header.dart';
part 'media_detail/parts/actions.dart';

part 'media_detail/action_buttons.dart';

// BACKLOG-Y9 phase 3.2: was TvBrowseRailLayout.compactTallPosterScale (0.8)
// — a literal port read as oversized once measured precisely against this
// screen's own real card row (same finding as library_recommended_tab.dart's
// phase 3.1 tuning, and the same reasoning: GenericHubRow's TV card clamp
// and TvBrowseRailLayout's are structurally different formulas, so the same
// multiplier doesn't land in the same place). Starting from that already-
// tuned value rather than re-deriving from scratch — same "compact rail
// under a spotlight hero" visual context — pending this screen's own real-
// device pass to confirm or adjust.
const double _tvDetailCardScale = 0.625;
const double _tvDetailActionSize = 46;
const double _tvDetailActionRailGap = 4;
// Gap pulled between the foreground content's real measured bottom edge and
// the rail below it (BACKLOG-Y9 real-device report, 2026-09-21: bottom-
// anchoring content inside a box sized off the rail left a massive gap
// *above* the title; switching to top-anchored content then left the same
// gap *below* it instead, since the rail was still pinned to the screen's
// bottom edge regardless of how tall the content actually was). The rail
// now follows the content's live-measured height instead — same spirit as
// discover_screen.dart/library_recommended_tab.dart's hero-to-rail gap, but
// using a real per-frame measurement rather than their fixed 230px estimate,
// since this screen's content (logo + metadata + genres + description +
// actions) varies far more than those simpler heroes do.
// Real-device report (2026-09-22): 18 was tight enough that the first
// hub's own title (e.g. "Season 1") read as missing — it renders fine,
// just crowded right up against the action row above it with no visual
// separation, easy to mistake for absent rather than just under-spaced.
// Bumped to 36 at the time.
//
// BACKLOG-Y24 follow-up (2026-09-25, real device report + a reference
// sibling codebase's own TV rail, which uses a *4px* hero-to-rail gap):
// 36 was double every other TV hero's gap in this app (Discover/Library
// Recommended/Discovery detail all use 18 — see the doc comment above).
// Reverting all the way to 18 now that the rail header itself is much
// smaller (19px title/18px icon, was 28/28 when the "crowded" report
// above was filed) — the header carries its own visual separation via its
// icon + padding, so 18 shouldn't recreate the original crowding.
//
// Follow-up (2026-09-26): replaced by `TvLayoutConstants.railGap`, shared
// with the inter-rail gap in `hub_row_list.dart` — explicit request to
// make the hero-to-rail gap and every rail-to-rail gap the same single
// value. See that constant's own doc for the full reasoning.
// Sane first-paint default before the real height has been measured once —
// mirrors _tvDetailLiveRailHeight's own "fallback constant, then update to
// the live measurement" pattern, so the rail doesn't have to guess "0" (or
// the old full-box height) for a single frame.
const double _tvDetailForegroundFallbackHeight = 340;
const String _tvDetailSeasonsErrorHubId = 'detail_seasons_error';
const String _tvDetailSeasonHubIdPrefix = 'detail_season_';
const String _tvDetailExtrasHubId = 'detail_extras';
const String _tvDetailActorsHubId = 'detail_actors';
const String _tvDetailActorPersonIdRawKey = 'tvDetailActorPersonId';

/// A cast entry filled in from TMDB (the server had no cast of its own) has
/// the id `tmdb:<TMDB person id>`; a library person's id is the server's own.
const String tmdbRoleIdPrefix = 'tmdb:';

/// Where a cast tap goes: a TMDB-sourced role opens the person's Discovery
/// page; a library person opens it with "In your library" first; a role with
/// neither (no id, or no server) goes nowhere.
@visibleForTesting
PersonLanding? personLandingForRole(MediaRole actor, {String? serverId, String? serverName, MediaBackend? backend}) {
  final id = actor.id?.trim();
  if (id == null || id.isEmpty) return null;
  if (id.startsWith(tmdbRoleIdPrefix)) {
    final tmdbId = int.tryParse(id.substring(tmdbRoleIdPrefix.length));
    if (tmdbId == null) return null;
    final thumb = actor.thumbPath;
    // The landing page adds the TMDB image base itself, so hand it the
    // relative path, not the full URL the cast card already uses.
    final relative = thumb != null && thumb.startsWith(TmdbCastMember.profileImageBase)
        ? thumb.substring(TmdbCastMember.profileImageBase.length)
        : null;
    return PersonLanding(title: actor.tag, tmdbPersonId: tmdbId, profilePath: relative);
  }
  if (serverId == null) return null;
  return PersonLanding(
    title: actor.tag,
    profilePath: actor.thumbPath,
    libraryPersonId: id,
    serverId: serverId,
    serverName: serverName,
    backend: backend,
  );
}

// BACKLOG-Y11 point 3: Genre/Studio as real, tappable "chip hub" rows on the
// TV rail — this screen's TV hero previously only showed them as a plain,
// non-interactive text line (still does, for the at-a-glance summary; these
// hubs add the same tap-through the non-TV genre/studio chips already have,
// via the shared HubSection._isChipHub rendering Discovery's TV screen also
// uses, rather than a second bespoke chip implementation).
const String _tvDetailGenreHubId = 'detail_genres';
const String _tvDetailStudioHubId = 'detail_studios';
const String _tvDetailGenreRawKey = 'tvDetailGenre';
const String _tvDetailStudioRawKey = 'tvDetailStudio';
// BACKLOG-Y29 follow-up (2026-10-03, explicit user direction): "on TV I do
// want a comments row and rating just like mobile and desktop... when I
// tap/click/press the comments and ratings... button I am taken to that
// rail." These three render through HubSection's new embedded-section
// branch (see `HubSection.embeddedSectionBuilder`) instead of
// `GenericHubRow`'s card list — the real Friends Activity/Scrob
// Ratings/Comments widgets mobile/desktop already use, not a
// reimplementation. `type` on these hubs isn't read anywhere (unlike
// genre/studio's `_isChipHub`/`_isGenreHub`) — the embedded builder is
// resolved per-hub purely by `id`, same as every other per-hub lookup this
// screen already does (`_handleTvDetailRailItemActivated`, etc.).
const String _tvDetailFriendsActivityHubId = 'detail_friends_activity';
const String _tvDetailCommentsHubId = 'detail_comments_section';

enum _SyncRuleAction { edit, remove, delete }

class _SeasonEpisodePager {
  final Map<String, PagedMediaListState<MediaItem>> _states = {};
  final Set<String> _firstPageLoadsInFlight = {};
  final Set<String> _moreLoadsInFlight = {};

  PagedMediaListState<MediaItem> stateFor(String seasonId) {
    return _states[seasonId] ?? const PagedMediaListState<MediaItem>();
  }

  bool hasState(String seasonId) => _states.containsKey(seasonId);

  bool beginFirstPageLoad(String seasonId) => _firstPageLoadsInFlight.add(seasonId);
  void endFirstPageLoad(String seasonId) => _firstPageLoadsInFlight.remove(seasonId);

  bool beginMoreLoad(String seasonId) => _moreLoadsInFlight.add(seasonId);
  void endMoreLoad(String seasonId) => _moreLoadsInFlight.remove(seasonId);

  void markFirstPageLoading(String seasonId) {
    _states[seasonId] = stateFor(seasonId).startInitialLoad();
  }

  void completeFirstPage(String seasonId, List<MediaItem> episodes, int total) {
    _states[seasonId] = stateFor(seasonId).completeInitialLoad(episodes, total);
  }

  void failFirstPage(String seasonId) {
    _states[seasonId] = stateFor(seasonId).failInitialLoad();
  }

  void markMoreLoading(String seasonId) {
    _states[seasonId] = stateFor(seasonId).startLoadMore();
  }

  void completeMoreLoad(
    String seasonId, {
    required int expectedOffset,
    required List<MediaItem> episodes,
    required int total,
  }) {
    _states[seasonId] = stateFor(
      seasonId,
    ).completeLoadMore(expectedOffset: expectedOffset, pageItems: episodes, total: total);
  }

  void failMoreLoad(String seasonId) {
    _states[seasonId] = stateFor(seasonId).failLoadMore();
  }

  void resetSeason(String seasonId) {
    _states.remove(seasonId);
    _firstPageLoadsInFlight.remove(seasonId);
    _moreLoadsInFlight.remove(seasonId);
  }

  /// Drops cached episode pages for seasons outside [keepSeasonIds].
  /// In-flight sets are left alone — a completing prefetch just re-adds one
  /// bounded page. Evicted seasons transparently refetch through the normal
  /// unloaded-hub path when refocused.
  void retainOnly(Set<String> keepSeasonIds) {
    _states.removeWhere((seasonId, _) => !keepSeasonIds.contains(seasonId));
  }

  void removeEpisode(String episodeId) {
    for (final entry in _states.entries.toList()) {
      _states[entry.key] = entry.value.removeWhere((episode) => episode.id == episodeId);
    }
  }

  void updateEpisode(String seasonId, int index, MediaItem updated) {
    final state = _states[seasonId];
    if (state == null || index < 0 || index >= state.items.length) return;
    final next = List<MediaItem>.of(state.items);
    next[index] = updated;
    _states[seasonId] = state.replaceItems(next);
  }

  void patchEpisode(String episodeId, MediaItem Function(MediaItem existing) patch) {
    for (final entry in _states.entries.toList()) {
      var changed = false;
      final next = <MediaItem>[];
      for (final episode in entry.value.items) {
        if (episode.id == episodeId) {
          changed = true;
          next.add(patch(episode));
        } else {
          next.add(episode);
        }
      }
      if (changed) _states[entry.key] = entry.value.replaceItems(next);
    }
  }
}

class MediaDetailScreen extends StatefulWidget {
  final MediaItem metadata;
  final bool isOffline;

  /// If provided, auto-selects this season index when the screen loads.
  /// Used when navigating to a show from a season context.
  final int? initialSeasonIndex;
  final String? initialSeasonId;
  final String? initialEpisodeId;

  const MediaDetailScreen({
    super.key,
    required this.metadata,
    this.isOffline = false,
    this.initialSeasonIndex,
    this.initialSeasonId,
    this.initialEpisodeId,
  });

  /// Called at the start of every build of a title page, for tests that
  /// count redraws (SP-20).
  @visibleForTesting
  static VoidCallback? debugOnBuild;

  @override
  State<MediaDetailScreen> createState() => _MediaDetailScreenState();
}

/// The route name of a title's detail page, so the player can tell whether that page is already
/// underneath it (and go back to it instead of opening a second copy).
String mediaDetailRouteName(String id) => 'media-detail:$id';

PageRoute<bool> mediaDetailRoute({
  required MediaItem metadata,
  bool isOffline = false,
  int? initialSeasonIndex,
  String? initialSeasonId,
  String? initialEpisodeId,
}) {
  final page = MediaDetailScreen(
    metadata: metadata,
    isOffline: isOffline,
    initialSeasonIndex: initialSeasonIndex,
    initialSeasonId: initialSeasonId,
    initialEpisodeId: initialEpisodeId,
  );
  final settings = RouteSettings(name: mediaDetailRouteName(metadata.id));
  if (!PlatformDetector.isTV()) return MaterialPageRoute<bool>(settings: settings, builder: (_) => page);

  return PageRouteBuilder<bool>(
    settings: settings,
    // Opaque so the covered route stops painting/building once the fade
    // completes (the framework only offstages routes below after the
    // transition settles, so push/pop fades still composite over live
    // content). The detail screen paints a full-screen opaque background
    // immediately, and the video player route is itself opaque and never
    // sits below a detail route, so nothing can leak through.
    opaque: true,
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (_, animation, _, child) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic),
        child: child,
      );
    },
    transitionDuration: AppDurations.animMedium,
    reverseTransitionDuration: AppDurations.animMedium,
  );
}

class _MediaDetailScreenState extends State<MediaDetailScreen>
    with WatchStateAware, DeletionAware, MountedSetStateMixin, ServerBoundMediaMixin, RouteAware {
  /// Public input alias — used as the live source of truth until the detail
  /// fetch returns. Holds backend-neutral [MediaItem] data.
  MediaItem get _metadata => _fullMetadata ?? widget.metadata;

  List<MediaItem> _seasons = [];
  bool _isLoadingSeasons = false;
  bool _seasonsLoadFailed = false; // the seasons fetch threw (vs. a genuinely empty show)
  Completer<void>? _seasonsCompleter;
  List<MediaItem> _episodes = [];
  PagedMediaListState<MediaItem> _allEpisodes = const PagedMediaListState<MediaItem>();
  int _episodesLoadGeneration = 0;
  bool _showEpisodesDirectly = false;
  MediaItem? _fullMetadata;
  MediaItem? _onDeckEpisode;
  bool _isLoadingMetadata = true;
  List<MediaItem>? _extras;
  List<MediaHub> _relatedHubs = [];
  final _relatedHubListKey = GlobalKey<HubRowListState>();
  bool _hasLoadedExtras = false;
  bool _hasLoadedRelatedHubs = false;

  /// True when the active client is a [CastLazyLoadClient] (Jellyfin) — cast
  /// is fetched separately via [_loadCast] instead of coming bundled in
  /// [_fullMetadata]. Plex still returns roles bundled with the main detail
  /// fetch (see [_effectiveRoles]), so this stays false there and the cast
  /// section behaves exactly as it did before this split.
  bool _usesLazyCast = false;
  List<MediaRole>? _cast;
  String? _trailerYoutubeKey;
  // BACKLOG-Y28 follow-up (2026-09-27): TMDB-relative logo path for this
  // item's studio, resolved by name via TmdbClient.fetchCompanyLogoPath —
  // see _loadStudioLogo. Keyed by studio name (not just a single nullable
  // field) so a stale in-flight lookup from a previous item can't
  // overwrite the current one after a fast re-navigation; only the entry
  // matching the current metadata.studio is ever read.
  final Map<String, String?> _studioLogoPaths = {};
  // BACKLOG-Y28 follow-up (2026-09-30, explicit user direction): Discovery's
  // own genre-browse row shows a random backdrop from that genre behind the
  // colour tint (via Jellyseerr's genreslider endpoint) — Library items
  // aren't Seerr-backed, so this resolves an equivalent per-genre backdrop
  // via TmdbClient.fetchGenreBackdropPath instead. Same keyed-by-name cache
  // pattern as _studioLogoPaths, for the same reason.
  final Map<String, String?> _genreBackdropPaths = {};

  /// See [_MediaDetailLoaders._pageExternalIds].
  Future<ExternalIds>? _externalIdsLoad;
  // BACKLOG-Y28 follow-up (2026-09-30, explicit user direction): file size
  // as a plain hero info chip, next to year/content-rating/duration. Only
  // meaningful for a single playable file (movie/episode) — a show/season
  // has no one file size of its own. Null until resolved or unavailable.
  int? _heroFileSizeBytes;
  // BACKLOG-U2: resolved once via TrackerIdResolver (same lookup the Rate
  // sheet already uses) — Plex needs a separate GUID fetch, Jellyfin has it
  // inline, so this can't be read synchronously from _metadata like the
  // rest of the page.
  TraktIds? _traktIds;
  // BACKLOG-U3 — fetched purely to size/show the "Friends" rating chip;
  // TraktFriendsActivitySection fetches its own copy for the row itself
  // (see that widget's doc for why this isn't threaded between them).
  List<TraktFriendActivity>? _friendsActivityForChip;
  // Same reasoning, for the scrob rating chip (BACKLOG-U6 follow-up,
  // 2026-09-10) — ScrobRatingsSection fetches its own copy for the row
  // itself, this is a second cheap fetch purely to size/show the chip.
  ScrobRating? _scrobOwnRatingForChip;
  // Feature 46: "Watched by" for the hero, fetched here (not by the widget)
  // so the hero reserves its line only when someone has watched it.
  List<ScrobWatcher>? _heroWatchers;
  final _commentsKey = GlobalKey<TraktCommentsSectionState>();
  final _friendsRailKey = GlobalKey<FriendsRailSectionState>();
  final _tvDetailRailKey = GlobalKey<HubRowListState>();
  PageRoute<dynamic>? _route;
  RouteObserver<PageRoute<dynamic>>? _routeObserver;
  late final ScrollController _scrollController;
  bool _watchStateChanged = false;
  final ValueNotifier<double> _scrollOffset = ValueNotifier<double>(0);
  bool _suppressBackAfterPop = false;
  bool _tvDetailRevealed = false;
  bool _tvDetailRevealScheduled = false;
  bool _hasLoadedSeasons = false;
  bool _hasLoadedEpisodes = false;
  // Real, measured rail height reported live by HubRowList.onHeightChanged
  // (BACKLOG-Y9 phase 3.2) — replaces the old TvBrowseRailLayout.estimateHeight
  // synchronous formula estimate. Starts at the shared fallback constant,
  // same as every other HubRowList spotlight consumer, until the rail has
  // actually laid out once.
  double _tvDetailLiveRailHeight = HubRowList.spotlightFallbackHeight;
  // Real, measured height of the foreground content block (logo/metadata/
  // genres/description/actions) reported live by _buildTvDetailForeground —
  // lets the rail below it sit a fixed gap under wherever the content
  // actually ends, instead of being pinned to the screen's bottom edge
  // regardless of content height. Starts at the fallback constant until the
  // first real measurement lands.
  double _tvDetailForegroundHeight = _tvDetailForegroundFallbackHeight;
  // Mobile/desktop equivalent — real, measured height of
  // _buildHeroHeaderContent's own content box (logo/chips/action row),
  // reported live so _buildHeroHeader's backdrop-to-theme gradient can
  // start its steep fade-to-solid right where that content begins instead
  // of at a fixed fraction of the whole backdrop height regardless of how
  // tall the content actually is (BACKLOG-Y29 follow-up, 2026-10-03,
  // explicit user direction: "as we get to the end of the hero box... can
  // we start the fading process from there all the way down"). 0 until the
  // first real measurement lands, which just means the gradient falls back
  // to fading from the very bottom for one frame — never worse than doing
  // nothing.
  double _heroContentHeight = 0;
  final _heroContentKey = GlobalKey();
  // ValueNotifier (not setState) so d-pad scrubbing across episodes rebuilds
  // only the foreground info panel, never the whole screen with its rail
  // (same isolation pattern as DiscoverScreen._spotlightItem).
  final ValueNotifier<MediaItem?> _tvDetailFocusedEpisode = ValueNotifier(null);
  bool _tvDetailActionRowHasFocus = false;

  // Inline season tabs
  int _selectedSeasonIndex = 0;
  final _seasonEpisodePager = _SeasonEpisodePager();
  List<FocusNode> _seasonTabFocusNodes = [];

  MediaItem _withFallbackLibrary(MediaItem item, MediaItem fallback) {
    return item.copyWith(
      libraryId: item.libraryId ?? fallback.libraryId,
      libraryTitle: item.libraryTitle ?? fallback.libraryTitle,
    );
  }

  final Map<int, GlobalKey<MediaContextMenuState>> _seasonContextMenuKeys = {};
  final ScrollController _seasonTabsScrollController = ScrollController();
  final FocusNode _firstEpisodeFocusNode = FocusNode(debugLabel: 'first_episode');
  final FocusNode _lastEpisodeFocusNode = FocusNode(debugLabel: 'last_episode');
  final FocusNode _initialEpisodeFocusNode = FocusNode(debugLabel: 'initial_episode');
  String? _lastEpisodeFocusPinnedKey;
  bool _suppressNextLastEpisodeFocusLoad = false;
  bool _initialDetailFocusApplied = false;
  bool _initialEpisodePagingInFlight = false;
  bool _initialEpisodePagingDone = false;
  static const int _episodesPageSize = 200;
  // Sentinel at the end of the inline episode list; its viewport position drives
  // lazy paging (the list is shrink-wrapped, so it can't self-detect near-end).
  final GlobalKey _episodeTailKey = GlobalKey();

  late final FocusNode _playButtonFocusNode;
  late final FocusNode _ratingChipFocusNode;
  late final FocusNode _friendsRatingChipFocusNode;
  late final FocusNode _scrobRatingChipFocusNode;

  // Leading buttons (back / up-one-level / home) were pointer-only until
  // AppBarBackButton/CircularIconActionButton gained real Focus support —
  // these nodes are what UP-navigation from the action row now targets
  // (#29 follow-up: "can no longer press up to select the home icon").
  late final FocusNode _backButtonFocusNode;
  late final FocusNode _upOneLevelFocusNode;
  late final FocusNode _homeButtonFocusNode;

  // TV hero description: the box that holds it has a fixed height budgeted
  // by _buildTvDetailForeground's layout algorithm. "Show more" expands it
  // in place (BACKLOG-V3) — the logo shrinks first (down to 0) to make room,
  // same as it already does under normal layout pressure, before the
  // description itself would ever be cut short. _tvDescriptionExpandedFor
  // holds the description text currently expanded (not a bare bool) so it
  // self-resets when a different item's (shorter) description replaces it,
  // with no extra reset wiring needed. _tvDescriptionFocusable records
  // whether the affordance exists at all this build (regardless of expand
  // state) so _focusAboveActionRow knows whether UP from the action row
  // should land here or skip straight to the back button (#29 follow-up).
  late final FocusNode _tvDescriptionFocusNode;
  bool _tvDescriptionFocusable = false;
  String? _tvDescriptionExpandedFor;

  // Context menu key for the three-dots button
  final _contextMenuKey = GlobalKey<MediaContextMenuState>();

  // Locked focus pattern for overview
  late final FocusNode _overviewFocusNode;
  final _overviewSectionKey = GlobalKey();

  final _seasonsSectionKey = GlobalKey();

  @override
  MediaItem get serverBoundMetadata => _metadata;

  @override
  bool get isServerBoundOffline => widget.isOffline;

  // WatchStateAware: watch the show/movie and all season/episode ratingKeys
  @override
  Set<String>? get watchedIds {
    final keys = <String>{_metadata.id};
    for (final season in _seasons) {
      keys.add(season.id);
    }
    for (final ep in _episodes) {
      keys.add(ep.id);
    }
    return keys;
  }

  @override
  String? get watchStateServerId => serverBoundServerId;

  @override
  Set<String>? get watchedGlobalKeys {
    final serverId = serverBoundServerId;
    if (serverId == null) return null;

    final keys = <String>{toServerBoundGlobalKey(_metadata.id, serverId: ServerId(serverId))};
    for (final season in _seasons) {
      keys.add(toServerBoundGlobalKey(season.id, serverId: ServerId(season.serverId ?? serverId)));
    }
    for (final ep in _episodes) {
      keys.add(toServerBoundGlobalKey(ep.id, serverId: ServerId(ep.serverId ?? serverId)));
    }
    return keys;
  }

  @override
  void onWatchStateChanged(WatchStateEvent event) {
    _watchStateChanged = true;
    if (event.changeType == WatchStateChangeType.removedFromContinueWatching) return;

    // Lists keep their server snapshots untouched; cards and the hero resolve
    // them against [WatchStateStore] at build, so a rebuild is all the
    // visuals need.
    setStateIfMounted(() {});

    if (event.changeType == WatchStateChangeType.progressUpdate && event.isNowWatched != true) return;

    if (widget.isOffline) {
      if (_metadata.isShow) {
        unawaited(_loadOfflineOnDeckEpisode());
      }
      return;
    }

    // Online: refresh server-derived counters and on-deck state. A watched
    // episode can change the hero play target even when the episode row itself
    // was already visible.
    unawaited(_refreshWatchState());
  }

  /// Session-fresh view of [item]: server snapshot + newest watch-state patch.
  MediaItem _fresh(MediaItem item) => context.readFreshWatchState(item);

  List<MediaItem> _freshAll(List<MediaItem> items) => context.readFreshWatchStateAll(items);

  MediaItem _normalizeRefreshedItem(MediaItem item, MediaItem fallback) {
    return _withFallbackLibrary(
      item.copyWith(
        serverId: item.serverId ?? fallback.serverId ?? _metadata.serverId,
        serverName: item.serverName ?? fallback.serverName ?? _metadata.serverName,
      ),
      fallback,
    );
  }

  @override
  Set<String>? get deletionIds {
    final keys = <String>{_metadata.id};
    for (final season in _seasons) {
      keys.add(season.id);
    }
    for (final ep in _episodes) {
      keys.add(ep.id);
    }
    return keys;
  }

  @override
  String? get deletionServerId => serverBoundServerId;

  @override
  Set<String>? get deletionGlobalKeys {
    final serverId = serverBoundServerId;
    if (serverId == null) return null;

    final keys = <String>{toServerBoundGlobalKey(_metadata.id, serverId: ServerId(serverId))};
    for (final season in _seasons) {
      keys.add(toServerBoundGlobalKey(season.id, serverId: ServerId(season.serverId ?? serverId)));
    }
    for (final ep in _episodes) {
      keys.add(toServerBoundGlobalKey(ep.id, serverId: ServerId(ep.serverId ?? serverId)));
    }
    return keys;
  }

  @override
  void onDeletionEvent(DeletionEvent event) {
    // Download-only deletions should only remove items when viewing offline content
    if (event.isDownloadOnly && !widget.isOffline) return;
    if (!event.isDownloadOnly && widget.isOffline) return;

    // Drop the episode from any visible/cached list. This fires whether we're
    // showing a flattened episode list or a season-tabs view of a show.
    final epIndex = _episodes.indexWhere((e) => e.id == event.itemId);
    if (epIndex != -1) {
      setState(() {
        if (_isFlattenEpisodeList) {
          _allEpisodes = _allEpisodes.removeWhere((episode) => episode.id == event.itemId);
          _episodes = _allEpisodes.items;
        } else {
          _episodes.removeAt(epIndex);
        }
      });
    }
    _seasonEpisodePager.removeEpisode(event.itemId);

    if (epIndex != -1 && _showEpisodesDirectly) {
      if (_episodes.isEmpty && (_metadata.isSeason || _metadata.isShow) && mounted) {
        Navigator.of(context).pop();
      }
      return;
    }

    // If we have a season that matches the rating key exactly, then remove it from our list
    final seasonIndex = _seasons.indexWhere((s) => s.id == event.itemId);
    if (seasonIndex != -1) {
      setState(() {
        _seasons.removeAt(seasonIndex);
      });

      // If the show has no more seasons, navigate back up to the library
      if (_seasons.isEmpty && mounted) {
        Navigator.of(context).pop();
        return;
      }
      _refreshWatchState();
      return;
    }

    // If a child item was delete, then update our list to reflect that.
    // If all children were deleted, remove our item.
    // Otherwise, just update the counts.
    for (final parentKey in event.parentChain) {
      final idx = _seasons.indexWhere((s) => s.id == parentKey);
      if (idx != -1) {
        final season = _seasons[idx];
        final newLeafCount = (season.leafCount ?? 1) - 1;
        if (newLeafCount <= 0) {
          // Season is now empty, remove it
          setState(() {
            _seasons.removeAt(idx);
          });

          // Otherwise we have no more seasons, so navigate up
          if (_seasons.isEmpty && mounted) {
            Navigator.of(context).pop();
            return;
          }
        } else {
          setState(() {
            // Otherwise just update the counts
            _seasons[idx] = season.copyWith(leafCount: newLeafCount);
          });
        }
        _refreshWatchState();
        return;
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _scrollController.addListener(_onScroll);
    _lastEpisodeFocusNode.addListener(_onLastEpisodeFocusChanged);
    _playButtonFocusNode = FocusNode(debugLabel: 'play_button');
    _ratingChipFocusNode = FocusNode(debugLabel: 'rating_chip');
    _friendsRatingChipFocusNode = FocusNode(debugLabel: 'friends_rating_chip');
    _scrobRatingChipFocusNode = FocusNode(debugLabel: 'scrob_rating_chip');
    _backButtonFocusNode = FocusNode(debugLabel: 'back_button');
    _upOneLevelFocusNode = FocusNode(debugLabel: 'up_one_level_button');
    _homeButtonFocusNode = FocusNode(debugLabel: 'home_button');
    _tvDescriptionFocusNode = FocusNode(debugLabel: 'tv_description');
    _overviewFocusNode = FocusNode(debugLabel: 'overview');
    _loadFullMetadata();
  }

  // SP-20: while the page fades or slides in, loader results are applied to
  // the state but not drawn; one rebuild shows them all when the transition
  // ends. About a dozen loaders each rebuilt the whole page (on TV the whole
  // row list) during the transition, which made opening a title stutter.
  // Sections below the fold start loading only then ([_afterTransition]).
  bool _transitionDone = false;
  bool _rebuildHeld = false;
  Animation<double>? _routeAnimation;
  ModalRoute<dynamic>? _watchedRoute;
  Timer? _transitionFallback;
  final List<VoidCallback> _afterTransitionQueue = [];

  void _watchRouteTransition(ModalRoute<dynamic>? route) {
    if (_transitionDone) return;
    final animation = route?.animation;
    if (identical(animation, _routeAnimation)) return;
    _routeAnimation?.removeStatusListener(_onRouteAnimationStatus);
    _routeAnimation = animation;
    _watchedRoute = route;
    if (route == null || animation == null) {
      // Never wait in build: release at the end of this frame.
      WidgetsBinding.instance.addPostFrameCallback((_) => _releaseHeldRebuild());
      return;
    }
    animation.addStatusListener(_onRouteAnimationStatus);
    // In case the transition never reports completed (popped half-way).
    _transitionFallback ??= Timer(const Duration(seconds: 1), _releaseHeldRebuild);
    // A route that is already open (the app's first page) never changes status.
    WidgetsBinding.instance.addPostFrameCallback((_) => _releaseIfOpened(route));
  }

  /// A pushed route's first frame is an offstage one, where its animation
  /// reads as completed; it only counts once the route is on stage.
  void _releaseIfOpened(ModalRoute<dynamic> route) {
    if (_transitionDone || !mounted) return;
    if (route.offstage) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _releaseIfOpened(route));
      return;
    }
    if (route.animation?.status == AnimationStatus.completed) _releaseHeldRebuild();
  }

  void _onRouteAnimationStatus(AnimationStatus status) {
    final route = _watchedRoute;
    if (status == AnimationStatus.completed && mounted && route != null && !route.offstage) _releaseHeldRebuild();
  }

  void _releaseHeldRebuild() {
    if (_transitionDone) return;
    _transitionDone = true;
    _routeAnimation?.removeStatusListener(_onRouteAnimationStatus);
    _transitionFallback?.cancel();
    if (!mounted) return;
    if (_rebuildHeld) setState(() {});
    _rebuildHeld = false;
    final queued = List.of(_afterTransitionQueue);
    _afterTransitionQueue.clear();
    for (final run in queued) {
      run();
    }
  }

  /// Runs [run] once the page has finished opening (now, if it has).
  void _afterTransition(VoidCallback run) {
    if (_transitionDone) {
      run();
    } else {
      _afterTransitionQueue.add(run);
    }
  }

  @override
  void setStateIfMounted(VoidCallback fn) {
    if (!mounted) return;
    if (_transitionDone) {
      setState(fn);
      return;
    }
    fn();
    _rebuildHeld = true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _watchRouteTransition(ModalRoute.of(context));
    final routeObserver = ProfileNavigationScope.of(context).routeObserver;
    final route = ModalRoute.of(context);
    if (route is! PageRoute<dynamic>) return;
    if (route == _route && routeObserver == _routeObserver) return;
    _routeObserver?.unsubscribe(this);
    _route = route;
    _routeObserver = routeObserver;
    routeObserver.subscribe(this, route);
  }

  @override
  void didPopNext() {
    _suppressBackAfterPop = true;
    // Returning from a pushed screen (e.g. a Related item's own detail
    // page) — reset the TV browse rail to its top hub rather than leaving
    // it parked on whichever hub (often Related) the user navigated
    // through to get there (#29).
    if (PlatformDetector.isTV()) {
      _tvDetailRailKey.currentState?.resetToTop();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _suppressBackAfterPop = false;
      });
    });
  }

  bool _consumeBackAfterChildPop(KeyEvent event) {
    if (!_suppressBackAfterPop || !event.logicalKey.isBackKey) return false;
    if (event is KeyUpEvent) _suppressBackAfterPop = false;
    return true;
  }

  void _goHome() {
    profileNavigationRegistry.popToTabScreen();
    profileNavigationRegistry.selectHomeTab?.call();
  }

  /// Walks up one level of content hierarchy: episode -> season-selected show
  /// view (episode focus cleared) -> library -> (home is reachable from the
  /// library screen via the existing sidebar, not a further tap here).
  ///
  /// Always pushes/selects forward rather than relying on what's already
  /// underneath in the Navigator stack, so this works the same regardless of
  /// how the user arrived at the current screen (e.g. from search or
  /// Continue Watching, not necessarily by drilling down from the library).
  void _goUpOneLevel() {
    if (widget.initialEpisodeId != null) {
      Navigator.push(
        context,
        mediaDetailRoute(
          metadata: _metadata,
          isOffline: widget.isOffline,
          initialSeasonId: widget.initialSeasonId,
          initialSeasonIndex: widget.initialSeasonIndex,
        ),
      );
      return;
    }

    if (_metadata.kind == MediaKind.season && _metadata.parentId != null) {
      // Degraded fallback: this season page's parent show was unresolvable
      // when it was reached (grandparent metadata unknown), so this is a
      // best-effort "up to show" using only fields the season item itself
      // carries.
      Navigator.push(
        context,
        mediaDetailRoute(
          metadata: MediaItem(
            id: _metadata.parentId!,
            backend: _metadata.backend,
            kind: MediaKind.show,
            title: _metadata.parentTitle ?? _metadata.title,
            thumbPath: _metadata.parentThumbPath,
            libraryId: _metadata.libraryId,
            libraryTitle: _metadata.libraryTitle,
            serverId: _metadata.serverId,
            serverName: _metadata.serverName,
          ),
          isOffline: widget.isOffline,
        ),
      );
      return;
    }

    // Movie or show level -> pop to root, then select this item's library.
    // Skipped while offline: downloaded content isn't organized by library in
    // the UI (it's the flat Downloads tab), and the app already force-switches
    // to Downloads while offline, so selecting a library tab here would just
    // get immediately overridden.
    final serverId = _metadata.serverId;
    final libraryId = _metadata.libraryId;
    profileNavigationRegistry.popToTabScreen();
    if (widget.isOffline || serverId == null || libraryId == null) return;
    profileNavigationRegistry.selectLibrary?.call(buildGlobalKey(ServerId(serverId), libraryId));
  }

  void _popMediaDetailIfBackNotSuppressed() {
    if (_suppressBackAfterPop) {
      _suppressBackAfterPop = false;
      return;
    }
    Navigator.pop(context, _watchStateChanged);
  }

  @override
  void dispose() {
    _transitionFallback?.cancel();
    _routeAnimation?.removeStatusListener(_onRouteAnimationStatus);
    _routeObserver?.unsubscribe(this);
    _scrollController.dispose();
    _scrollOffset.dispose();
    _tvDetailFocusedEpisode.dispose();
    _playButtonFocusNode.dispose();
    _ratingChipFocusNode.dispose();
    _friendsRatingChipFocusNode.dispose();
    _scrobRatingChipFocusNode.dispose();
    _backButtonFocusNode.dispose();
    _upOneLevelFocusNode.dispose();
    _homeButtonFocusNode.dispose();
    _tvDescriptionFocusNode.dispose();
    _overviewFocusNode.dispose();
    for (final node in _seasonTabFocusNodes) {
      node.dispose();
    }
    _seasonTabsScrollController.dispose();
    _firstEpisodeFocusNode.dispose();
    _lastEpisodeFocusNode.removeListener(_onLastEpisodeFocusChanged);
    _lastEpisodeFocusNode.dispose();
    _initialEpisodeFocusNode.dispose();
    super.dispose();
  }

  /// Backend-neutral counterpart of [getServerBoundPlexClient]. Returns a
  /// [MediaServerClient] for Jellyfin items too, so image URLs use the
  /// right server's transcoder.
  MediaServerClient? _getMediaClientForMetadata(BuildContext context) {
    return getServerBoundMediaClient(context);
  }

  MediaServerClient? _getArtworkMediaClient(BuildContext context) {
    if (!widget.isOffline) return _getMediaClientForMetadata(context);
    return context.tryGetMediaClientForServer(serverIdOrNull(_metadata.serverId));
  }

  String? _offlineArtworkLocalPath(BuildContext context, String? artworkPath) {
    if (!widget.isOffline || _metadata.serverId == null) return null;
    final localPath = context.read<DownloadProvider>().getArtworkLocalPath(ServerId(_metadata.serverId!), artworkPath);
    if (localPath == null || !File(localPath).existsSync()) return null;
    return localPath;
  }

  /// Feature 44: a cast tap opens the person's landing page — "In your
  /// library" first, then their Known for / Movies / TV / crew rows.
  void _navigateToActorMedia(MediaRole actor) {
    final landing = personLandingForRole(
      actor,
      serverId: _metadata.serverId,
      serverName: _metadata.serverName,
      backend: _metadata.backend,
    );
    if (landing == null) return;
    unawaited(ContextLandingScreen.open(context, landing));
  }

  /// The library-content [MediaKind] for a query scoped to this item —
  /// `movie` stays `movie`, anything show-related (show/season/episode)
  /// resolves to `show` so a genre/studio chip opened from an episode's own
  /// detail page browses the library's shows, not a literal episode list.
  /// Null for kinds a genre/studio query doesn't make sense for.
  MediaKind? get _libraryQueryKind {
    final kind = _metadata.kind;
    if (kind == MediaKind.movie) return MediaKind.movie;
    if (kind.isShowRelated) return MediaKind.show;
    return null;
  }

  /// Roles to actually render: Jellyfin's lazily-loaded [_cast], or Plex's
  /// roles bundled straight into [_fullMetadata] as before — see
  /// [_usesLazyCast].
  List<MediaRole>? get _effectiveRoles => _usesLazyCast ? _cast : (_fullMetadata ?? _metadata).roles;

  /// BACKLOG-U5 — gated on whether *any* comment source (Trakt/TMDB/scrob)
  /// is toggled on, via the merged [CommentsProvider] rather than the
  /// Trakt-only [TraktCommentsProvider] — none of the three need a
  /// connected Trakt account to read comments (verified live). Also
  /// requires having actually resolved a usable id ([_loadTraktIds]);
  /// movie/show only, same as the trailer section.
  // Read once per build with `select`, so the page only redraws when one of
  // these changes, not on every change to those providers (E7 review).
  bool _commentsAvailable = false;
  bool _friendsActivityAvailable = false;
  bool _scrobRatingsConnected = false;

  /// Get the responsive card width used by seasons/extras/cast rows.
  /// Uses the shared grid size calculator for consistency with library grids.
  double _getResponsiveCardWidth() {
    final density = SettingsService.instance.read(SettingsService.libraryDensity);
    final availableWidth = MediaQuery.sizeOf(context).width;
    return GridSizeCalculator.getCellWidth(availableWidth, context, density);
  }

  IconData _getRelatedHubIcon(MediaHub hub) {
    final lower = hub.title.toLowerCase();
    if (lower.contains('collection')) return Symbols.video_library_rounded;
    // Plex's own real hub title for this content is literally "More Like
    // This" (2026-09-19 real mobile report) — didn't contain "similar", so
    // this fell through to the generic default below, giving Library's own
    // "More Like This" row a different icon than request_detail_screen.dart
    // hardcodes for its own identically-named row.
    if (lower.contains('similar') || lower.contains('more like')) return Symbols.auto_awesome_rounded;
    if (lower.contains('more from') || lower.contains('more with')) return Symbols.person_rounded;
    if (lower.contains('genre') || lower.contains('director')) return Symbols.movie_rounded;
    return Symbols.recommend_rounded;
  }

  static const Widget _sectionLoading = Center(
    child: Padding(padding: .all(32), child: CircularProgressIndicator()),
  );

  Widget _sectionEmpty(BuildContext context, String message) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Text(message, style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: Colors.grey)),
      ),
    );
  }

  /// Retryable error for a section whose fetch threw (vs. [_sectionEmpty], which
  /// means a successful-but-empty result). Reuses the app-wide [ErrorStateWidget]
  /// so the Retry button is dpad-focusable.
  Widget _sectionError(String message, VoidCallback onRetry) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: ErrorStateWidget(
        message: message,
        icon: Symbols.error_outline_rounded,
        onRetry: onRetry,
        retryLabel: t.common.retry,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    MediaDetailScreen.debugOnBuild?.call();
    _commentsAvailable = context.select<CommentsProvider?, bool>((p) => p?.isAvailable ?? false);
    _friendsActivityAvailable = context.select<TraktFriendsActivityProvider?, bool>((p) => p?.isAvailable ?? false);
    _scrobRatingsConnected = context.select<ScrobRatingsProvider?, bool>((p) => p?.isConnected ?? false);
    // Session-fresh hero: server snapshot resolved against the watch-state
    // store (onWatchStateChanged rebuilds on relevant events).
    final metadata = _fresh(_fullMetadata ?? _metadata);
    final isShow = metadata.isShow;
    final isMobile = PlatformDetector.isMobile(context);
    final isTv = PlatformDetector.isTV();
    // BACKLOG-AA52: desktop scrolls but wears the TV hero (left-aligned, fixed backdrop).
    final desktopHero = !isTv && PlatformDetector.shouldUseSideNavigation(context);
    final theme = Theme.of(context);
    final sectionTitleStyle = theme.textTheme.titleLarge?.copyWith(fontWeight: .bold, fontSize: isTv ? 28 : null);

    // Show loading state while fetching full metadata
    if (_isLoadingMetadata) {
      final loading = Focus(
        onKeyEvent: _handleMediaDetailBackKey,
        child: Scaffold(
          appBar: AppBar(),
          body: const Center(child: CircularProgressIndicator()),
        ),
      );
      final blockSystemBack = InputModeTracker.shouldBlockSystemBack(context);
      if (!blockSystemBack) {
        return loading;
      }
      return PopScope(
        canPop: false, // Prevent system back from double-popping on Android keyboard/TV
        // ignore: no-empty-block - required callback, blocks system back on Android TV
        onPopInvokedWithResult: (didPop, result) {},
        child: loading,
      );
    }

    // Determine header height based on screen size. Capped on the non-TV
    // (mobile/desktop) side: a flat 0.6 of screen height looks right on a
    // typical phone/1080p window, but balloons on a large/4K desktop
    // monitor far past what the bottom-anchored title/chips/actions block
    // ever needs, leaving a massive empty gap above it (real-device report,
    // 2026-09-21). The bottom-anchor itself stays — deliberate, see
    // _buildHeroHeaderContent and request_detail_screen.dart's matching
    // hero, both built to keep title text in the gradient's solid-ish zone
    // rather than the raw, undimmed art near the top.
    final size = MediaQuery.sizeOf(context);
    final headerHeight = isTv ? size.height * 1.0 : (size.height * 0.6).clamp(0.0, 780.0).toDouble();

    if (isTv) {
      return _buildTvDetailScreen(context, metadata, _handleMediaDetailBackKey);
    }

    _scheduleInitialMobileDetailFocus(metadata);

    final blockSystemBack = InputModeTracker.shouldBlockSystemBack(context);
    final content = PrimaryScrollController(
      controller: _scrollController,
      child: OverlaySheetHost(
        // blockSystemBack keeps the route from double-popping on Android
        // keyboard/TV (the key handler owns dpad back). The host also closes
        // an open sheet on back.
        canPop: !blockSystemBack,
        child: Focus(
          onKeyEvent: _handleMediaDetailBackKey,
          child: Scaffold(
            body: Stack(
              // The backdrop reaches under the sidebar on a page inside a tab (Feature 76).
              clipBehavior: Clip.none,
              children: [
                if (desktopHero)
                  Positioned.fill(
                    child: TvSpotlightBackground(
                      item: metadata,
                      client: _getArtworkMediaClient(context),
                      showInfo: false,
                      localArtworkPathResolver: widget.isOffline
                          ? (path) => _offlineArtworkLocalPath(context, path)
                          : null,
                      rasterizeGradients: false,
                      fadeRampStart: 0.25,
                      fadeRampEnd: 0.6,
                    ),
                  ),
                CustomScrollView(
                  primary: true,
                  slivers: [
                    // Hero header with background art
                    SliverToBoxAdapter(
                      child: desktopHero
                          ? _buildDesktopHeroHeader(context, metadata)
                          : _buildHeroHeader(context, metadata, size, headerHeight),
                    ),

                    // Main content
                    SliverToBoxAdapter(
                      child: Padding(
                        // Reduced top inset keeps the Overview/first section
                        // tight under the hero's action row (the hero already
                        // contributes its own bottom inset above this).
                        padding: .fromLTRB(
                          isTv ? TvLayoutConstants.horizontalInset : 16,
                          isTv ? 8 : 4,
                          isTv ? TvLayoutConstants.horizontalInset : 16,
                          isTv ? 8 : 16,
                        ),
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            // Summary
                            if (!isTv && !desktopHero && metadata.summary != null && metadata.summary!.isNotEmpty) ...[
                              Text(key: _overviewSectionKey, t.discover.overview, style: sectionTitleStyle),
                              const SizedBox(height: 12),
                              _buildOverviewBlock(metadata, theme, maxLines: isMobile ? 6 : 4),
                              const SizedBox(height: 24),
                            ],

                            // Seasons / Episodes (for TV shows and seasons)
                            if (isShow && !_showEpisodesDirectly) ...[
                              // Season tabs + inline episodes
                              if (_isLoadingSeasons)
                                _sectionLoading
                              else if (_seasonsLoadFailed)
                                _sectionError(t.messages.seasonsLoadFailed, () => unawaited(_loadSeasons()))
                              else if (_seasons.isEmpty)
                                _sectionEmpty(context, t.messages.noSeasonsFound)
                              else ...[
                                Text(key: _seasonsSectionKey, t.libraries.groupings.episodes, style: sectionTitleStyle),
                                const SizedBox(height: 12),
                                _buildSeasonTabs(),
                                const SizedBox(height: 16),
                                if (_isLoadingSeasonEpisodes)
                                  _sectionLoading
                                else if (_seasonEpisodesFirstPageError && _episodes.isEmpty)
                                  _sectionError(
                                    t.messages.episodesLoadFailed,
                                    () => unawaited(_fetchSeasonEpisodes(_selectedSeasonIndex)),
                                  )
                                else if (_episodes.isNotEmpty)
                                  _buildEpisodesList()
                                else
                                  _sectionEmpty(context, t.messages.noEpisodesFoundGeneral),
                              ],
                              const SizedBox(height: 24),
                            ] else if ((isShow && _showEpisodesDirectly) || metadata.isSeason) ...[
                              // Server says flatten — existing behavior unchanged
                              Text(key: _seasonsSectionKey, t.libraries.groupings.episodes, style: sectionTitleStyle),
                              const SizedBox(height: 12),
                              if (_isLoadingSeasons || _isLoadingEpisodes)
                                _sectionLoading
                              else if (_allEpisodesPageError && _episodes.isEmpty)
                                _sectionError(t.messages.episodesLoadFailed, () => unawaited(_fetchAllEpisodes()))
                              else if (_episodes.isNotEmpty)
                                _buildEpisodesList()
                              else
                                _sectionEmpty(context, t.messages.noEpisodesFoundGeneral),
                              const SizedBox(height: 24),
                            ],

                            // Cast, More Like This, Genres, Studio, Extras —
                            // the same rows TV's rail shows, built once by
                            // _detailRowHubs (Feature 45 step 2). TV adds the
                            // episodes before them and the Friends / Ratings /
                            // Comments rows after; phone/desktop keeps its own
                            // episode list and those full sections.
                            if (_detailRowHubs(metadata) case final rowHubs when rowHubs.isNotEmpty) ...[
                              HubRowList(
                                key: _relatedHubListKey,
                                hubs: rowHubs,
                                iconForHub: _getTvDetailHubIcon,
                                inset: true,
                                onNavigateUp: _focusAboveDetailRows,
                                onActivateItem: _handleTvDetailRailItemActivated,
                              ),
                              SizedBox(height: isTv ? 28 : 8),
                            ],

                            // Friends' activity (BACKLOG-U3) — placed
                            // right before Comments: "who watched" reads
                            // naturally ahead of "what they said." Reached
                            // either by scrolling here directly or via the
                            // "Friends" rating chip near the top of the
                            // page, which scrolls down to this key.
                            if (_showFriendsRail)
                              FriendsRailSection(
                                key: _friendsRailKey,
                                ids: _traktIds!,
                                isShow: metadata.isShow,
                                titleStyle: sectionTitleStyle,
                                applyHorizontalPadding: false,
                                onRatingChanged: () => unawaited(_loadScrobRatingForChip(_traktIds!)),
                              ),

                            // Comments (BACKLOG-U2) — deliberately the last
                            // content row. Owns its own title, matching
                            // sibling sections' style here since
                            // RequestDetailScreen's own cast section does
                            // the same (see TraktCommentsSection doc).
                            //
                            // Studio/rating used to trail below this as a
                            // separate "Additional info" block — removed
                            // (2026-09-03): rating duplicated the content-
                            // rating chip already shown in the hero header
                            // above the Play button, and studio reads far
                            // more naturally as a chip up there too than
                            // buried below Comments. See _buildRatingChips.
                            if (_showCommentsSection)
                              TraktCommentsSection(
                                key: _commentsKey,
                                ids: _traktIds!,
                                isShow: metadata.isShow,
                                title: metadata.title ?? '',
                                titleStyle: sectionTitleStyle,
                                // This screen's whole section Column is
                                // already wrapped in 16px padding (see
                                // TraktCommentsSection.applyHorizontalPadding
                                // doc) — adding a second 16px here is what
                                // caused the misalignment (2026-09-02).
                                applyHorizontalPadding: false,
                                onScrobRatingChanged: () => unawaited(_loadScrobRatingForChip(_traktIds!)),
                              ),
                          ],
                        ),
                      ),
                    ),
                    SliverPadding(padding: .only(bottom: MediaQuery.paddingOf(context).bottom)),
                  ],
                ),
                // Back button (always visible), plus Home/"up one level"
                // for movie/show/episode pages (BACKLOG-C6/C9), with the
                // shared scrim behind them once the page scrolls (UI-26).
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: _buildDetailLeadingButtons(context, scrollOffset: _scrollOffset),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return content;
  }

  /// Genre + Studio as "chip hub" rows — shared between the TV rail
  /// (`_tvDetailHubs`) and the non-TV Related Hubs row below. BACKLOG-Y28
  /// follow-up (2026-09-30, explicit user direction): "the view may be
  /// different but everything that hooks into it is mostly shared" — the
  /// `HubRowList`/`HubSection`/`GenericHubRow` rail engine was already
  /// reused non-TV for Related Hubs (Collections/Similar/More From), just
  /// never fed Genre/Studio the way TV's own rail was — they were stuck in
  /// the separate, height-constrained hero-chip rendering instead. This is
  /// the one place that data gets built now, regardless of platform.
  List<MediaHub> _genreStudioHubs(MediaItem metadata) {
    final hubs = <MediaHub>[];
    final genres = metadata.genres ?? const <String>[];
    if (genres.isNotEmpty) {
      hubs.add(
        MediaHub(
          id: _tvDetailGenreHubId,
          title: t.libraries.tabs.genres,
          type: 'genre',
          items: [
            for (final genre in genres)
              MediaItem(
                id: 'detail-genre-item:$genre',
                backend: metadata.backend,
                kind: MediaKind.unknown,
                title: genre,
                // BACKLOG-Y28 follow-up (2026-09-30, explicit user
                // direction): a random backdrop from that genre, resolved
                // by _loadGenreBackdrop — matches Discovery's own genre
                // tiles instead of every genre chip sharing this item's own
                // art. null falls back to GenreTile's plain colour tint.
                thumbPath: _genreBackdropPaths[genre],
                raw: {_tvDetailGenreRawKey: genre},
              ),
          ],
          size: genres.length,
        ),
      );
    }
    final studio = metadata.studio;
    if (studio != null && studio.isNotEmpty) {
      hubs.add(
        MediaHub(
          id: _tvDetailStudioHubId,
          title: t.discover.studio,
          type: 'studio',
          items: [
            MediaItem(
              id: 'detail-studio-item:$studio',
              backend: metadata.backend,
              kind: MediaKind.unknown,
              title: studio,
              // BACKLOG-Y28 follow-up: TMDB-relative logo path resolved by
              // _loadStudioLogo, when it's finished (and found one) —
              // StudioOrNetworkTile already knows to fall back to plain
              // centered text when this is null.
              thumbPath: _studioLogoPaths[studio],
              raw: {_tvDetailStudioRawKey: studio},
            ),
          ],
          size: 1,
        ),
      );
    }
    return hubs;
  }

  /// The detail rows every device shows, in one order (Feature 45 step 2):
  /// Cast, More Like This (_relatedHubs), Genres, Studio, Extras. TV's rail
  /// wraps them with episodes and the social rows ([_tvDetailHubs]);
  /// phone/desktop renders exactly these through its own [HubRowList].
  /// Order: BACKLOG-Y28 follow-up (2026-09-26, explicit user direction).
  List<MediaHub> _detailRowHubs(MediaItem metadata) {
    final actors = _tvDetailActorItems(metadata);
    return [
      if (actors.isNotEmpty)
        MediaHub(id: _tvDetailActorsHubId, title: t.discover.cast, type: 'person', items: actors, size: actors.length),
      ..._relatedHubs.where((hub) => hub.items.isNotEmpty),
      ..._genreStudioHubs(metadata),
      if (!widget.isOffline && _extras != null && _extras!.isNotEmpty)
        MediaHub(
          id: _tvDetailExtrasHubId,
          title: t.discover.extras,
          type: 'clip',
          items: _extras!,
          size: _extras!.length,
        ),
    ];
  }

  /// See `HubRowList.embeddedSectionBuilderForHub` / `HubSection.
  /// embeddedSectionBuilder` — the real mobile/desktop Friends Activity/
  /// Scrob Ratings/Comments widgets, reused as-is for the matching TV hubs
  /// `_tvDetailHubs` adds above, wired with this hub's own resolved
  /// vertical-navigation escape hatches so D-pad up/down at the top/bottom
  /// of whichever one is active correctly steps to its sibling hub instead
  /// of getting stuck.
  Widget Function(BuildContext context, VoidCallback onNavigateUp, VoidCallback onNavigateDown)?
  _tvDetailEmbeddedSectionBuilder(MediaHub hub) {
    // BACKLOG-Y33 follow-up (2026-10-04, real-device report): "the gaps
    // between the bottom of the rail and the title of the next rail is
    // still quite big" — these sections' own default 24px top padding
    // (tuned for a scrolling mobile/desktop column) stacked on top of the
    // rail's own inter-hub gap. See each widget's `topPadding` doc.
    const embeddedTopPadding = 4.0;
    // BACKLOG-Y33 follow-up (2026-10-04, real-device report): "the
    // comments and scrob title is indented" — these sections' own default
    // `applyHorizontalPadding: true` adds a *second* 16px horizontal inset
    // on top of the rail's own left inset (`HubRowList`'s shared
    // `Padding(left: leftInset)`, which every other hub's title already
    // relies on alone), so their title/content sat further right than
    // Genre/Studio/Cast. "the icons look bigger": matches `GenericHubRow`'s
    // own TV rail-header icon size (15) instead of the plain AppIcon
    // default.
    if (hub.id == _tvDetailFriendsActivityHubId) {
      return (context, onNavigateUp, onNavigateDown) => FriendsRailSection(
        key: _friendsRailKey,
        ids: _traktIds!,
        isShow: _metadata.isShow,
        onNavigateUp: onNavigateUp,
        onNavigateDown: onNavigateDown,
        onRatingChanged: () => unawaited(_loadScrobRatingForChip(_traktIds!)),
        tvCardScale: _tvDetailCardScale,
        topPadding: embeddedTopPadding,
        applyHorizontalPadding: false,
      );
    }
    if (hub.id == _tvDetailCommentsHubId) {
      return (context, onNavigateUp, onNavigateDown) => TraktCommentsSection(
        key: _commentsKey,
        ids: _traktIds!,
        isShow: _metadata.isShow,
        title: _metadata.title ?? '',
        onNavigateUp: onNavigateUp,
        onNavigateDown: onNavigateDown,
        onScrobRatingChanged: () => unawaited(_loadScrobRatingForChip(_traktIds!)),
        topPadding: embeddedTopPadding,
        applyHorizontalPadding: false,
        tvCardScale: _tvDetailCardScale,
      );
    }
    return null;
  }

  /// The hero's metadata pills (year, rating, runtime, quality, size, genres,
  /// ratings) — shared by the centred phone hero and the desktop hero.
  List<Widget> _heroChips(MediaItem metadata) => <Widget>[
    if (metadata.year != null) _buildMetadataChip('${metadata.year}'),
    if (metadata case PlexMediaItem(:final editionTitle?)) _buildMetadataChip(editionTitle),
    if (metadata.contentRating != null) _buildMetadataChip(formatContentRating(metadata.contentRating!)),
    if (metadata.durationMs != null) _buildMetadataChip(formatDurationTextual(metadata.durationMs!)),
    for (final label in buildMediaQualityLabels(metadata)) _buildMetadataChip(label),
    // BACKLOG-Y28 follow-up (2026-09-30, explicit user direction):
    // file size, resolved by _loadHeroFileSize — null until it
    // resolves (or on a show/season, which has no file of its own).
    if (_heroFileSizeBytes != null) _buildMetadataChip(ByteFormatter.formatBytes(_heroFileSizeBytes!)),
    // Studio/Genre used to live here as tappable chips (and Genre
    // again as a separate Wrap below) — moved both out entirely
    // (BACKLOG-Y28 follow-up, 2026-09-30, explicit user direction) to
    // the shared Related Hubs `HubRowList` instead, as real chip-hub
    // rows matching TV's own rail — this hero's own height budget
    // could silently drop them entirely on a title with enough other
    // chips/a tall logo, with no visible sign anything was missing.
    // See _genreStudioHubs.
    //
    // Follow-up (2026-09-30, explicit user direction): Genre wanted
    // back here too, but as plain non-interactive info alongside
    // year/content-rating/quality — not a separate tappable chip type
    // like before. Same `_buildMetadataChip` pill every other chip in
    // this row already uses, so it's sized consistently with its
    // neighbors rather than reintroducing a distinct chip style.
    // Studio stays rail-only; only Genre was asked for here.
    for (final genre in metadata.genres ?? const <String>[]) _buildMetadataChip(genre),
    ..._buildRatingChips(metadata),
  ];

  /// One hero chip line: [_buildMetadataChip]'s 13px w600 label at the
  /// device's text scale plus its 6px top/bottom padding, rounded up.
  static double _heroChipLineHeight(TextScaler textScaler) {
    final painter = TextPainter(
      text: const TextSpan(
        text: 'Ag',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout();
    final height = (painter.height + 12).ceilToDouble();
    painter.dispose();
    return height;
  }

  /// Get the primary trailer from the extras list.
  MediaItem? _getPrimaryTrailer() {
    if (_extras == null || _extras!.isEmpty) return null;

    // If there's a trailerKey (Plex `primaryExtraKey`), try to find that specific trailer
    final metadata = _fullMetadata ?? _metadata;
    if (metadata case PlexMediaItem(:final trailerKey?)) {
      // Extract rating key from trailerKey (e.g., "/library/metadata/52601" -> "52601")
      final primaryKey = trailerKey.split('/').last;
      try {
        return _extras!.firstWhere((extra) => extra.id == primaryKey);
      } catch (_) {
        // Primary key not found, fall through to find any trailer
      }
    }

    try {
      return _extras!.firstWhere(_isTrailerExtra);
    } catch (_) {
      // No trailer found, return null (button won't appear)
      return null;
    }
  }

  bool _isTrailerExtra(MediaItem extra) {
    if (extra case PlexMediaItem(:final subtype?)) {
      return subtype.toLowerCase() == 'trailer';
    }
    final raw = extra.raw;
    final extraType = raw?['ExtraType'] as String?;
    final type = raw?['Type'] as String?;
    return extraType?.toLowerCase() == 'trailer' || type?.toLowerCase() == 'trailer';
  }

  /// The episode a season's Play starts (UI-06), with the latest watch state.
  MediaItem? _seasonPlayEpisode() => seasonPlayEpisode(_freshAll(_episodes));

  /// The movie or episode Play will start, with the latest watch state. Null
  /// while a show or season has no episode to name yet. The button's text and
  /// icon both read this, so they cannot disagree.
  MediaItem? _playTarget(MediaItem metadata) {
    if (metadata.isShow) return _onDeckEpisode == null ? null : _fresh(_onDeckEpisode!);
    if (metadata.isSeason) return _seasonPlayEpisode();
    return metadata;
  }

  /// UI-23: see [playButtonText].
  String _getPlayButtonLabel(MediaItem metadata, {bool short = false}) {
    final target = _playTarget(metadata);
    var season = target?.parentIndex;
    var episode = target?.index;
    if (target != null) {
      season ??= metadata.isSeason ? metadata.index ?? 0 : 0;
      episode ??= 0;
    } else if (metadata.isShow) {
      // No on-deck episode: Play starts the first one.
      season = defaultPlaybackSeason(_seasons)?.index ?? 1;
      episode = 1;
    }
    return playButtonText(
      kind: metadata.kind,
      season: season,
      episode: episode,
      offsetMs: target?.viewOffsetMs,
      durationMs: target?.durationMs,
      short: short,
    );
  }

  IconData _getPlayButtonIcon(MediaItem metadata) {
    final offset = _playTarget(metadata)?.viewOffsetMs ?? 0;
    return offset > 0 ? Symbols.resume_rounded : Symbols.play_arrow_rounded;
  }

  /// setState for the part files: it is protected on State, so they call
  /// this instead (the same as the video player's parts). Held while the page
  /// opens, like [setStateIfMounted] (SP-20).
  void _setDetailState(VoidCallback fn) => setStateIfMounted(fn);
}
