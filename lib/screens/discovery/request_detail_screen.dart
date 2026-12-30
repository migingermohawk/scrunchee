import 'dart:async';

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../focus/focusable_action_bar.dart';
import '../../focus/focusable_button.dart';
import '../../focus/input_mode_tracker.dart';
import '../../i18n/strings.g.dart';
import '../../media/discover_media_item.dart';
import '../../media/ids.dart';
import '../../media/media_backend.dart';
import '../../media/media_hub.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../media/media_server_client.dart';
import '../../media/seerr_media_detail.dart';
import '../../media/seerr_request_options.dart';
import '../../navigation/profile_navigation_scope.dart';
import '../../providers/multi_server_provider.dart';
import '../../providers/seerr_provider.dart';
import '../../services/settings_service.dart';
import '../../providers/discover_watched_cache.dart';
import '../../services/trackers/tracker.dart';
import '../../services/trackers/tracker_id_resolver.dart';
import '../../services/trackers/tracker_registry.dart';
import '../../services/watch_actions.dart';
import '../../services/watch_state/library_match_finder.dart';
import '../../services/watch_state/watch_state_service.dart';
import '../../utils/external_ids.dart';
import '../../utils/scroll_utils.dart';
import '../../widgets/overlay_sheet.dart';
import '../../widgets/rating_bottom_sheet.dart';
import '../../services/watch_state/watch_state_snackbar.dart';
import '../../services/tmdb_client.dart';
import '../../utils/app_logger.dart';
import '../../utils/content_rating_filter.dart';
import '../../utils/formatters.dart';
import '../../utils/grid_size_calculator.dart';
import '../../utils/layout_constants.dart';
import '../../utils/platform_detector.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_bar_back_button.dart';
import '../../widgets/app_icon.dart';
import '../../focus/dpad_navigator.dart';
import '../../focus/focusable_wrapper.dart';
import '../../widgets/media_rating_badge.dart';
import '../../widgets/collapsible_text.dart';
import '../../widgets/app_menu.dart';
import '../../widgets/circular_icon_action_button.dart';
import '../../widgets/title_page_corner_buttons.dart';
import '../../widgets/media_detail/detail_pill_chip.dart';
import '../../widgets/media_detail/detail_title_text.dart';
import '../../widgets/seerr_request_sheet.dart';
import '../../models/trakt/trakt_ids.dart';
import '../../providers/comments_provider.dart';
import '../../providers/scrob_ratings_provider.dart';
import '../../providers/trakt_friends_activity_provider.dart';
import '../../widgets/hub_row_list.dart';
import '../../widgets/friends_rail_section.dart';
import '../../widgets/scrob_watchers_row.dart';
import '../../widgets/trakt_comments_section.dart';
import '../../widgets/loading_indicator_box.dart';
import '../../widgets/media_detail/expanding_icon_action_button.dart';
import '../../widgets/seerr_status_badge.dart';
import '../../widgets/tv_spotlight_background.dart';
import '../media_detail_screen.dart';
import 'seerr_request_cancel.dart';
import '../settings/async_form_state_mixin.dart';
import '../context_landing_screen.dart';
import '../../media/landing_context.dart';
import 'package:scrunchee/widgets/tmdb_image.dart';
import '../../navigation/tab_navigator.dart';

const _tmdbBackdropBase = 'https://image.tmdb.org/t/p/w780';
// BACKLOG-Y11: a bigger backdrop than the non-TV/inline hero's w780 — this
// one fills the entire TV screen behind everything (TvSpotlightBackground,
// the same widget Library/Home use), same convention those callers already
// use for their own (server-image, not TMDB) full-screen art.
const _tmdbHeroBackdropBase = 'https://image.tmdb.org/t/p/w1280';
const _tmdbProfileBase = 'https://image.tmdb.org/t/p/w185';
const _tmdbLogoBase = 'https://image.tmdb.org/t/p/w154';

// BACKLOG-Y11: raw keys used to round-trip a genre/studio/cast-member's real
// id through the synthetic MediaItems fed to the shared rail engine
// (HubRowList/HubSection) — mirrors media_detail_screen.dart's own
// `_tvDetailActorPersonIdRawKey` convention for the same reason (the rail
// only knows how to carry MediaItems, not SeerrGenre/SeerrCompany/
// SeerrCastMember directly).
const _tvGenreIdRawKey = 'discoverGenreId';
const _tvStudioIdRawKey = 'discoverStudioId';
const _tvCastIdRawKey = 'discoverCastId';
const _tvGenreHubId = 'discover-tv-genre';
const _tvStudioHubId = 'discover-tv-studio';
const _tvCastHubId = 'discover-tv-cast';
// BACKLOG-Y29 parity follow-up (2026-10-07): same trailing embedded-section
// hubs Library's detail screen already has (see that file's
// `_tvDetailFriendsActivityHubId`/`_tvDetailScrobRatingsHubId`/
// `_tvDetailCommentsHubId`) — empty `items`/`size: 0`, rendered through
// `embeddedSectionBuilderForHub` instead of `GenericHubRow`'s card list.
const _tvFriendsActivityHubId = 'discover-tv-friends-activity';
const _tvCommentsHubId = 'discover-tv-comments';

/// One action-row candidate — Watch/Request, Mark as Watched, or Trailer.
/// Built as a plain descriptor (not rendered directly) so the row can
/// decide, generically, which ones show as direct icon buttons versus fall
/// into the ⋮ overflow, rather than hardcoding that per-action (BACKLOG-U1
/// follow-up, 2026-09-01).
class _RowAction {
  const _RowAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    required this.focusNode,
    this.filled = false,
    this.loading = false,
    this.label,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final FocusNode focusNode;
  final bool filled;
  final bool loading;

  /// Visible text next to the icon — direct user request (2026-09-20) for
  /// Watch/Request specifically, on top of the existing icon-only
  /// convention (2026-09-01 follow-up) every other action row button here
  /// still uses. Null keeps the plain icon-only rendering.
  final String? label;
}

/// Full detail page for a [DiscoverMediaItem] — hero backdrop, tagline,
/// genre/studio chips, cast row, request button + status, and a "More Like
/// This" row. Opened by tapping a card in any Discover row, a unified
/// search result, or a My Requests entry.
///
/// Fetches the rich [SeerrMediaDetail] (cast, studios, tagline, runtime) on
/// open, but paints immediately with the lightweight [item] passed in —
/// poster, title, overview, current status — so there's no blank screen
/// while that request is in flight.
class RequestDetailScreen extends StatefulWidget {
  final DiscoverMediaItem item;

  const RequestDetailScreen({super.key, required this.item});

  @override
  State<RequestDetailScreen> createState() => _RequestDetailScreenState();
}

class _RequestDetailScreenState extends State<RequestDetailScreen> with AsyncFormStateMixin {
  late RequestStatus _status = widget.item.requestStatus;
  RequestApprovalStatus? _approvalStatus;
  String? _requestedByName;

  /// BACKLOG-D23 follow-up (2026-10-12, real-device ask): the user's own
  /// request for this title, if any - drives the "Cancel request" action.
  SeerrRequest? _ownRequest;
  DateTime? _requestedAt;
  SeerrMediaDetail? _detail;
  List<DiscoverMediaItem> _similar = const [];
  // BACKLOG-AA3 follow-up (2026-10-07): same keyed-by-genre-name cache as
  // media_detail_screen.dart's own `_genreBackdropPaths` — see
  // `_loadGenreBackdrop`'s own doc for why this needs an independent TMDB
  // lookup rather than reusing a Seerr-provided field.
  final Map<String, String?> _genreBackdropPaths = {};

  /// The matching item in an owned library, once found — see
  /// [_findLibraryMatch]. Only looked up when [_status] is available/
  /// partially available; null otherwise (nothing to jump to).
  MediaItem? _libraryMatch;

  // This screen previously had almost no D-pad support at all: genre pills,
  // studio logos and the cast row were plain InkWell/GestureDetector (touch
  // only), and the "Available to Watch"/trailer buttons were bare
  // FilledButtons — focusable via Flutter's own default Tab-order focus, but
  // without this app's TV focus decoration, which read as "hard to see what
  // has focus" next to the one button (Request) that *did* use the shared
  // FocusableButton wrapper. Every section below now gets real focus nodes,
  // chained top-to-bottom explicitly rather than relying on Flutter's
  // built-in geometric traversal — unreliable across this screen's mix of
  // a Wrap, horizontal ListViews, and a Positioned overlay (#29 follow-up).
  late final FocusNode _backButtonFocusNode;
  late final FocusNode _homeButtonFocusNode;
  late final FocusNode _watchButtonFocusNode;
  late final FocusNode _trailerButtonFocusNode;
  late final FocusNode _commentsButtonFocusNode;
  late final FocusNode _friendsButtonFocusNode;
  late final FocusNode _cancelRequestButtonFocusNode;
  late final FocusNode _notInterestedButtonFocusNode;
  late final FocusNode _requestButtonFocusNode;
  late final FocusNode _markWatchedButtonFocusNode;
  late final FocusNode _rateButtonFocusNode;
  late final FocusNode _overflowButtonFocusNode;

  /// Set once this screen marks/unmarks the title; before that the button
  /// follows what [DiscoverWatchedCache] knows (library copy + marks made
  /// anywhere in the app this session).
  bool? _markedWatchedOverride;
  // BACKLOG-AA5 (2026-10-10, real Android TV report): nothing ever claimed
  // initial D-pad focus for this screen's TV action row, so Flutter's
  // default traversal grabbed whichever focusable widget was built first —
  // the back button, since it sits earlier in the tree than the action
  // row. Checked every build (not just once in initState) until the
  // action row actually has a button to focus, since `rowActions` isn't
  // populated synchronously on first build.
  bool _tvInitialActionFocusRequested = false;
  // Phone/desktop's detail rows — Cast, More Like This, Genre, Studio, the
  // same rows (from _detailRowHubs) TV's rail shows (Feature 45 step 2).
  final _relatedHubListKey = GlobalKey<HubRowListState>();
  // BACKLOG-Y11: TV-only rail (Genre/Studio/Cast/More Like This), the same
  // shared HubRowList engine Library/Home's TV screens already use.
  final _tvRailKey = GlobalKey<HubRowListState>();
  // BACKLOG-Y29 parity follow-up (2026-10-07): follows the hero's own real,
  // live-measured height (`TvSpotlightBackground.onContentHeightChanged`),
  // same technique `discover_screen.dart`/`media_detail_screen.dart` already
  // use — starts at the old fixed estimate as a first-paint fallback only.
  double _tvHeroContentHeight = 230.0;
  final _friendsRailKey = GlobalKey<FriendsRailSectionState>();
  final _commentsKey = GlobalKey<TraktCommentsSectionState>();
  // media_detail_screen.dart's own leading back/home buttons have this same
  // fading scrim behind them; this screen's never did, so once scrolled far
  // enough a section header (Cast, in the 2026-09-20 real mobile report)
  // could land directly under the floating buttons with nothing to
  // separate them.
  late final ScrollController _pageScrollController;
  final ValueNotifier<double> _pageScrollOffset = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    _backButtonFocusNode = FocusNode(debugLabel: 'back_button');
    _homeButtonFocusNode = FocusNode(debugLabel: 'home_button');
    _watchButtonFocusNode = FocusNode(debugLabel: 'watch_button');
    _trailerButtonFocusNode = FocusNode(debugLabel: 'trailer_button');
    _commentsButtonFocusNode = FocusNode(debugLabel: 'comments_button');
    _friendsButtonFocusNode = FocusNode(debugLabel: 'friends_button');
    _cancelRequestButtonFocusNode = FocusNode(debugLabel: 'cancel_request_button');
    _notInterestedButtonFocusNode = FocusNode(debugLabel: 'not_interested_button');
    _requestButtonFocusNode = FocusNode(debugLabel: 'request_button');
    _markWatchedButtonFocusNode = FocusNode(debugLabel: 'mark_watched_button');
    _rateButtonFocusNode = FocusNode(debugLabel: 'rate_button');
    _overflowButtonFocusNode = FocusNode(debugLabel: 'overflow_button');
    _pageScrollController = ScrollController();
    _pageScrollController.addListener(_onPageScroll);
    _loadDetail();
    _maybeFindLibraryMatch();
  }

  void _onPageScroll() {
    final positions = _pageScrollController.positions;
    if (positions.length != 1) return;
    _pageScrollOffset.value = positions.first.pixels;
  }

  @override
  void dispose() {
    _backButtonFocusNode.dispose();
    _homeButtonFocusNode.dispose();
    _watchButtonFocusNode.dispose();
    _trailerButtonFocusNode.dispose();
    _commentsButtonFocusNode.dispose();
    _friendsButtonFocusNode.dispose();
    _cancelRequestButtonFocusNode.dispose();
    _notInterestedButtonFocusNode.dispose();
    _requestButtonFocusNode.dispose();
    _markWatchedButtonFocusNode.dispose();
    _rateButtonFocusNode.dispose();
    _overflowButtonFocusNode.dispose();
    _pageScrollController.dispose();
    _pageScrollOffset.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    final seerr = context.read<SeerrProvider>();
    final isMovie = widget.item.mediaType == DiscoverMediaKind.movie;

    bool sameTitle(SeerrRequest r) =>
        r.media.tmdbId == widget.item.tmdbId && r.media.mediaType == widget.item.mediaType;
    final matchingRequest = seerr.myRequests.firstWhereOrNull(sameTitle);
    // Someone else's request (opened from Server Requests): still say who asked for it and when.
    final anyRequest = matchingRequest ?? seerr.serverRequests.firstWhereOrNull(sameTitle);
    appLogger.d(
      'RequestDetail: item tmdbId=${widget.item.tmdbId} mediaType=${widget.item.mediaType} '
      'against ${seerr.myRequests.length} known request(s) '
      '(ids/tmdbIds: ${seerr.myRequests.map((r) => '${r.id}:${r.media.tmdbId}:${r.media.mediaType}').toList()}) '
      '-> matched=${matchingRequest != null} requestedByName=${matchingRequest?.requestedByName}',
    );

    // Detail and recommendations/similar are independent — start both before
    // awaiting either, so they run concurrently instead of one strictly
    // after the other (#29 follow-up: "could be faster").
    final detailFuture = isMovie ? seerr.getMovieDetail(widget.item.tmdbId) : seerr.getTvDetail(widget.item.tmdbId);
    final similarFuture = _fetchSimilarOrRecommended(seerr, isMovie);

    final detail = await detailFuture;
    final similar = await similarFuture;

    if (!mounted) return;
    setState(() {
      _detail = detail;
      if (detail != null) _status = detail.item.requestStatus;
      _approvalStatus = anyRequest?.approvalStatus;
      _requestedByName = anyRequest?.requestedByName;
      _ownRequest = matchingRequest;
      _requestedAt = anyRequest?.requestedAt;
      _similar = similar;
    });
    // BACKLOG-AA3 follow-up (2026-10-07, explicit user direction: "the
    // genre rail should be the same [as] we worked on in the library
    // view") — same per-genre TMDB backdrop lookup
    // media_detail_screen.dart's own genre rail uses (`_loadGenreBackdrop`),
    // not the single shared-image fallback the TV rail previously relied
    // on alone. `detail.genres` here are plain `SeerrGenre` (id+name only,
    // from the per-title detail endpoint) with no backdrop data of their
    // own — unlike `SeerrGenreTile` (Discovery's separate Movies/TV Genres
    // slider, which does carry real `backdropPaths` from Seerr) — so this
    // needs the same independent TMDB lookup Library's screen already
    // does, not a Seerr-side field that doesn't exist here.
    if (detail != null) {
      for (final genre in detail.genres) {
        unawaited(_loadGenreBackdrop(genre.name, isMovie));
      }
    }
    _maybeFindLibraryMatch();
    // BACKLOG-Y36: a separate, non-blocking follow-up — doesn't delay the
    // rest of this screen's initial paint for the sake of one row. Needs a
    // per-candidate detail fetch since the list/recommendations endpoint
    // this came from carries no certification/genres of its own (unlike
    // the native-library detail screen, where every related item already
    // has both) — accepted cost, explicit user direction (2026-10-07).
    unawaited(_filterSimilarByRating(seerr, detail));
  }

  /// Drops suggestions from [_similar] rated more restrictively than the
  /// currently-viewed item (or, when the viewed item has no rating at all,
  /// ones sharing no genre with it) — see `content_rating_filter.dart`.
  /// Fetches each candidate's own detail (for its certification/genres) in
  /// parallel; a single candidate's fetch failing just leaves that one
  /// candidate's rating "unknown" (never excluded on rating grounds alone),
  /// not a broken row.
  Future<void> _filterSimilarByRating(SeerrProvider seerr, SeerrMediaDetail? viewedDetail) async {
    if (_similar.isEmpty) return;
    final viewedRating = viewedDetail?.certification;
    final viewedGenres = viewedDetail?.genres.map((g) => g.name).toList() ?? const <String>[];

    final candidates = _similar;
    final details = await Future.wait(
      candidates.map((item) async {
        try {
          return item.mediaType == DiscoverMediaKind.movie
              ? await seerr.getMovieDetail(item.tmdbId)
              : await seerr.getTvDetail(item.tmdbId);
        } catch (_) {
          return null;
        }
      }),
    );

    if (!mounted || !identical(_similar, candidates)) return; // stale — a newer load has already replaced _similar
    final filtered = <DiscoverMediaItem>[
      for (var i = 0; i < candidates.length; i++)
        if (!shouldExcludeFromMoreLikeThis(
          viewedContentRating: viewedRating,
          viewedGenres: viewedGenres,
          candidateContentRating: details[i]?.certification,
          candidateGenres: details[i]?.genres.map((g) => g.name).toList() ?? const <String>[],
        ))
          candidates[i],
    ];
    setState(() => _similar = filtered);
  }

  /// Recommendations first, falling back to similar titles when Seerr has
  /// no recommendations for this title yet (a new/obscure release, say).
  Future<List<DiscoverMediaItem>> _fetchSimilarOrRecommended(SeerrProvider seerr, bool isMovie) async {
    var similar = isMovie
        ? await seerr.fetchMovieRecommendations(widget.item.tmdbId)
        : await seerr.fetchTvRecommendations(widget.item.tmdbId);
    if (similar.isEmpty) {
      similar = isMovie
          ? await seerr.fetchMovieSimilar(widget.item.tmdbId)
          : await seerr.fetchTvSimilar(widget.item.tmdbId);
    }
    return similar;
  }

  /// Only worth searching once [_status] is available/partially available —
  /// nothing to jump to otherwise. Best-effort: a lookup failure or miss
  /// just means no "available to watch" button, not a broken screen.
  void _maybeFindLibraryMatch() {
    if (_libraryMatch != null) return;
    if (_status != RequestStatus.available && _status != RequestStatus.partiallyAvailable) return;
    unawaited(_findLibraryMatch());
  }

  Future<void> _findLibraryMatch() async {
    final multiServer = context.read<MultiServerProvider>();
    final isShow = widget.item.mediaType == DiscoverMediaKind.tv;
    for (final id in multiServer.onlineServerIds) {
      final client = multiServer.getClientForServer(ServerId(id));
      if (client is TmdbLookupClient) {
        final match = await _tryFindByTmdbId(client as TmdbLookupClient, isShow);
        if (match == null) continue;
        if (!mounted) return;
        setState(() => _libraryMatch = match);
        return;
      }
    }
  }

  /// Isolated so a lookup failure on one server tries the next rather than
  /// failing the whole search.
  Future<MediaItem?> _tryFindByTmdbId(TmdbLookupClient client, bool isShow) async {
    try {
      return await client.findByTmdbId(widget.item.tmdbId, isShow: isShow);
    } catch (_) {
      return null;
    }
  }

  void _openLibraryMatch() {
    final match = _libraryMatch;
    if (match == null) return;
    Navigator.push(context, mediaDetailRoute(metadata: match));
  }

  Future<void> _launchTrailer(String youtubeKey) async {
    final uri = Uri.parse('https://www.youtube.com/watch?v=$youtubeKey');
    // See media_detail/action_buttons.dart's _launchYoutubeTrailer — the
    // in-app WebView attempt was reverted per user feedback.
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      appLogger.d('Failed to launch YouTube trailer', error: e);
    }
  }

  /// A request already exists but was declined — Seerr still allows
  /// resubmitting in that case, so the button stays active alongside the
  /// "Declined" badge (see [_showBadge]). `unknown` (an unrecognized
  /// `mediaInfo.status` code, e.g. seen on a fresh 2025 release surfaced via
  /// Trakt recommendations, BACKLOG-U1 follow-up) is treated the same as
  /// "not requested" — hiding the only way to act on a title just because
  /// its status is ambiguous is worse than letting the user try; Seerr's
  /// own API already handles a request against something it considers
  /// already available/in-progress gracefully.
  bool get _showButton =>
      _status == RequestStatus.notRequested ||
      _status == RequestStatus.unknown ||
      _approvalStatus == RequestApprovalStatus.declined;
  bool get _showBadge => !_showButton || _approvalStatus == RequestApprovalStatus.declined;

  /// Fallback shown when the title is tracked by Radarr/Sonarr but there's
  /// no matching Jellyseerr request — added directly via Radarr/Sonarr,
  /// bypassing Jellyseerr's request flow entirely (confirmed against a real
  /// instance, BACKLOG-D21: such items show only "Open in Radarr/Sonarr" in
  /// Jellyseerr's own UI, no requester, since no request record exists).
  /// Gated on `mediaInfo.serviceUrl` rather than just "status isn't
  /// notRequested" — a title can also be `available` from a plain library
  /// scan match with no Radarr/Sonarr involved at all, and `serviceUrl` is
  /// only ever populated once Radarr/Sonarr is actually tracking it.
  String? get _addedViaService {
    if (_requestedByName != null || _detail?.item.serviceUrl == null) return null;
    return widget.item.mediaType == DiscoverMediaKind.movie ? t.seerr.addedViaRadarr : t.seerr.addedViaSonarr;
  }

  /// Whole-series/standard-quality request, unchanged from before
  /// BACKLOG-Y3 phase 3 — the fallback [_request] uses whenever
  /// [_openRequestSheet] decides there's nothing to actually configure.
  Future<void> _submitRequest({
    List<int>? seasons,
    bool? is4k,
    SeerrRequestChoices choices = const SeerrRequestChoices(),
  }) async {
    await runAsync<void>(() async {
      final provider = context.read<SeerrProvider>();
      await provider.request(widget.item, seasons: seasons, is4k: is4k, choices: choices);
      if (!mounted) return;
      setState(() {
        _status = RequestStatus.pending;
        _approvalStatus = RequestApprovalStatus.pending;
      });
      // BACKLOG-AA90: say when the request waits for an admin (Seerr's auto-approve).
      if (!provider.isAutoApproved(widget.item.mediaType, is4k: is4k == true)) {
        showSuccessSnackBar(context, t.seerr.requestSentForApproval);
      }
    }, errorMapper: (e) => t.seerr.requestFailed(error: e.toString()));
  }

  /// BACKLOG-Y3 phase 3: only opens `SeerrRequestSheet` when there's
  /// genuinely something for the user to choose — a TV title with more than
  /// one requestable season, or 4K permission on this account for this kind.
  /// A movie request with no 4K access (the common case for a per-profile
  /// preset instance) has nothing to configure, so it skips the sheet
  /// entirely and keeps today's single-tap request — deliberately, per
  /// direct user feedback that season/4K pickers are only wanted when they
  /// apply, not as friction added everywhere.
  Future<void> _request() async {
    final seasons = _detail?.seasons ?? const [];
    final requestableSeasons = seasons.where((s) => isSeasonRequestable(s.status)).toList();
    final provider = context.read<SeerrProvider>();
    final canRequest4k = provider.canRequest4k(widget.item.mediaType);
    // BACKLOG-AA90: Seerr's own request permission, then its advanced options.
    if (!provider.canRequest(widget.item.mediaType) && !canRequest4k) {
      showErrorSnackBar(context, t.seerr.noRequestPermission);
      return;
    }
    final hasChoice = requestableSeasons.length > 1 || canRequest4k || provider.canUseAdvancedRequestOptions;
    if (!hasChoice) {
      // Real server report (2026-09-20): a TV show with only one
      // requestable season skips the picker sheet (nothing to choose), but
      // still submitted with no `seasons` key at all — Seerr's own request
      // handler assumes it's always present for a TV request and threw a
      // real 500 ("Cannot read properties of undefined (reading 'filter')")
      // rather than defaulting. Movies have no seasons at all
      // (requestableSeasons is empty), so this stays a no-op for them,
      // matching the existing single-tap movie flow exactly.
      await _submitRequest(
        seasons: requestableSeasons.isEmpty ? null : [for (final s in requestableSeasons) s.seasonNumber],
      );
      return;
    }
    final result = await showSeerrRequestSheet(context, item: widget.item, seasons: seasons);
    if (result == null) return;
    await _submitRequest(seasons: result.seasons, is4k: result.is4k, choices: result.choices);
  }

  /// Feature 41: through WatchStateService — the library copy (if any) and
  /// every tracker whose watch-state scope covers Discovery, not Trakt only.
  Future<void> _markWatched() => _setWatched(true);

  /// Reverses [_markWatched] — same toggle the native library detail screen
  /// offers for an owned item (2026-09-01 follow-up: "can we do the
  /// reverse").
  Future<void> _unmarkWatched() => _setWatched(false);

  Future<void> _setWatched(bool watched) async {
    final result = await WatchActions.setDiscoverWatched(context, widget.item, watched: watched);
    if (!mounted) return;
    if (!result.allFailed && !result.isEmpty) setState(() => _markedWatchedOverride = watched);
    showWatchStateResult(context, result, watched: watched);
  }

  /// Feature 46: the long-press menu's Not interested / Interested again,
  /// here too (2026-10-15 user request). Same cache call and Undo snackbar
  /// as `MediaContextMenu`; the page stays open and the button flips.
  Future<void> _setNotInterested(bool notInterested) async {
    final watchedCache = context.read<DiscoverWatchedCache>();
    final isShow = widget.item.mediaType == DiscoverMediaKind.tv;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final scrobOk = await watchedCache.setNotInterested(
      widget.item.tmdbId,
      isShow: isShow,
      notInterested: notInterested,
      title: widget.item.title,
    );
    if (!notInterested || messenger == null) return;
    showUndoSnackBar(
      messenger,
      scrobOk ? t.discover.hiddenNotInterested : t.discover.notInterestedScrobFailed,
      undoLabel: t.common.undo,
      // BACKLOG-AA28: no Undo when the way back is the admin's.
      onUndo: watchedCache.notInterestedLocked
          ? null
          : () => unawaited(watchedCache.setNotInterested(widget.item.tmdbId, isShow: isShow, notInterested: false)),
    );
  }

  /// Feature 41: the one rating sheet — the library copy's row when there is
  /// one, plus a row per tracker with Ratings on (rated by TMDB id).
  Future<void> _rate() async {
    final isShow = widget.item.mediaType == DiscoverMediaKind.tv;
    final match = await findLibraryMatch(context.read<MultiServerProvider>(), widget.item.tmdbId, isShow: isShow);
    if (!mounted) return;
    await OverlaySheetController.showAdaptive(
      context,
      showDragHandle: true,
      builder: (context) => RatingBottomSheet(
        item: match?.$1 ?? widget.item.toMediaItem(),
        serverClient: match?.$2,
        trackerContext: TrackerRatingContext(
          ids: TrackerIds(external: ExternalIds(tmdb: widget.item.tmdbId)),
          kind: isShow ? MediaKind.show : MediaKind.movie,
        ),
      ),
    );
  }

  /// Feature 76: only on a page that covers the navigation; inside a tab, Home is right there.
  bool get _showHomeButton => !isInsideTab(context);

  void _goHome() {
    profileNavigationRegistry.popToTabScreen();
    profileNavigationRegistry.selectHomeTab?.call();
  }

  /// Feature 44: genre / studio / network chips and cast open the landing
  /// page, for this title's kind.
  Future<void> _openGenre(SeerrGenre genre) => ContextLandingScreen.open(
    context,
    CatalogLanding(title: genre.name, kind: widget.item.mediaType, genreId: genre.id),
  );

  Future<void> _openCompany(SeerrCompany studio) {
    final isMovie = widget.item.mediaType == DiscoverMediaKind.movie;
    return ContextLandingScreen.open(
      context,
      CatalogLanding(
        title: studio.name,
        kind: widget.item.mediaType,
        studioId: isMovie ? studio.id : null,
        networkId: isMovie ? null : studio.id,
        logoPath: studio.logoPath,
      ),
    );
  }

  void _openPerson(SeerrCastMember actor) => unawaited(
    ContextLandingScreen.open(
      context,
      PersonLanding(title: actor.name, tmdbPersonId: actor.id, profilePath: actor.profilePath),
    ),
  );

  /// BACKLOG-Y11: the hero art/title/metadata/description [TvSpotlightBackground]
  /// renders internally (`showInfo: true`, its default) needs a [MediaItem] —
  /// built off the same [DiscoverMediaItem.toMediaItem] conversion Y8/Y3
  /// already use to feed Discovery content through Library's own native
  /// widgets, extended with the two extra fields only the full detail
  /// response carries (a real backdrop, not just a poster; certification;
  /// runtime) so the hero reads the same as Library's.
  MediaItem _tvSpotlightItem(DiscoverMediaItem item, SeerrMediaDetail? detail) {
    final backdrop = detail?.backdropPath;
    final runtimeMinutes = detail?.runtimeMinutes;
    final isMovie = item.mediaType == DiscoverMediaKind.movie;
    return item.toMediaItem().copyWith(
      artPath: backdrop == null ? null : '$_tmdbHeroBackdropBase$backdrop',
      contentRating: detail?.certification,
      durationMs: isMovie && runtimeMinutes != null ? runtimeMinutes * 60000 : null,
      // The spotlight line says how many seasons a show has.
      childCount: isMovie ? null : detail?.seasons.length,
    );
  }

  // thumbPath carries the TMDB-relative backdrop path resolved by
  // _loadGenreBackdrop (BACKLOG-AA3 follow-up), not a full URL — matches
  // media_detail_screen.dart's own _genreStudioHubs genre items exactly.
  // `null` while unresolved falls back to GenreTile's plain colour tint via
  // HubSection's own imagePath/imageBuilder fallback chain, same as there.
  MediaItem _genreHubItem(SeerrGenre genre) => MediaItem(
    id: 'discover-genre-item:${genre.id}',
    backend: MediaBackend.plex,
    kind: MediaKind.unknown,
    title: genre.name,
    thumbPath: _genreBackdropPaths[genre.name],
    raw: {_tvGenreIdRawKey: genre.id},
  );

  /// See [_genreBackdropPaths]. Same independent TMDB lookup
  /// media_detail_screen.dart's own `_loadGenreBackdrop` uses — a random
  /// backdrop from a popular title in that genre, not this item's own art.
  /// `detail.genres` here (plain `SeerrGenre`) carries no backdrop data of
  /// its own, unlike Discovery's separate Movies/TV Genres slider
  /// (`SeerrGenreTile.backdropPaths`, a real Seerr-provided field) — this
  /// screen has no access to that slider's data, so it needs its own
  /// lookup rather than reusing a field that doesn't exist here.
  Future<void> _loadGenreBackdrop(String genreName, bool isMovie) async {
    if (_genreBackdropPaths.containsKey(genreName)) return;
    final tmdb = TmdbClient.current();
    if (tmdb == null) return;
    try {
      final backdropPath = await tmdb.fetchGenreBackdropPath(genreName: genreName, isMovie: isMovie);
      if (!mounted) return;
      setState(() => _genreBackdropPaths[genreName] = backdropPath);
    } catch (e) {
      appLogger.d('Genre backdrop lookup failed for "$genreName"', error: e);
    }
  }

  // thumbPath carries the TMDB-relative logo path (not a full URL) — see
  // HubSection._isStudioHub's own doc for why: it reconstructs a
  // StudioOrNetwork off this field and StudioOrNetworkTile resolves the
  // full TMDB URL itself, same as every other StudioOrNetworkTile caller.
  MediaItem _studioHubItem(SeerrCompany studio) => MediaItem(
    id: 'discover-studio-item:${studio.id}',
    backend: MediaBackend.plex,
    kind: MediaKind.unknown,
    title: studio.name,
    thumbPath: studio.logoPath,
    raw: {_tvStudioIdRawKey: studio.id},
  );

  MediaItem _castHubItem(SeerrCastMember actor) => MediaItem(
    id: 'discover-cast-item:${actor.id}',
    backend: MediaBackend.plex,
    kind: MediaKind.unknown,
    title: actor.name,
    parentTitle: actor.character,
    thumbPath: actor.profilePath == null ? null : '$_tmdbProfileBase${actor.profilePath}',
    raw: {_tvCastIdRawKey: actor.id},
  );

  /// The detail rows every device shows, in one order: Cast, More Like
  /// This, Genre, Studio (Feature 45 step 2).
  List<MediaHub> _detailRowHubs(DiscoverMediaItem item, SeerrMediaDetail? detail, List<DiscoverMediaItem> similar) {
    final hubs = <MediaHub>[];
    if (detail != null && detail.cast.isNotEmpty) {
      hubs.add(
        MediaHub(
          id: _tvCastHubId,
          title: t.discover.cast,
          type: 'person',
          items: [for (final actor in detail.cast) _castHubItem(actor)],
          size: detail.cast.length,
        ),
      );
    }
    if (similar.isNotEmpty) {
      hubs.add(
        MediaHub(
          // Same id shape as the non-TV "More Like This" HubSection below —
          // tapping through relies on the default navigateToMediaItem path
          // (isDiscoverItem routing), not onActivateItem, so this hub is
          // deliberately NOT handled in _handleTvRailActivate.
          id: 'discover-related:${item.mediaType.id}:${item.tmdbId}',
          identifier: 'discover.related',
          title: t.discover.moreLikeThis,
          type: 'mixed',
          items: [for (final relatedItem in similar) relatedItem.toMediaItem()],
          size: similar.length,
        ),
      );
    }
    if (detail != null && detail.genres.isNotEmpty) {
      hubs.add(
        MediaHub(
          id: _tvGenreHubId,
          title: t.libraries.tabs.genres,
          type: 'genre',
          items: [for (final genre in detail.genres) _genreHubItem(genre)],
          size: detail.genres.length,
        ),
      );
    }
    if (detail != null && detail.studios.isNotEmpty) {
      hubs.add(
        MediaHub(
          id: _tvStudioHubId,
          title: t.discover.studio,
          type: 'studio',
          items: [for (final studio in detail.studios) _studioHubItem(studio)],
          size: detail.studios.length,
        ),
      );
    }
    return hubs;
  }

  /// BACKLOG-Y11 point 3: Genre/Studio as "chip hub" rows on the same rail
  /// as Cast/More Like This, not an inline text/pill block — see
  /// `HubSection._isChipHub`.
  ///
  /// BACKLOG-AA6 (2026-10-09, real Android TV report): order used to be
  /// Genre, Studio, Cast, More Like This — matching this screen's own
  /// non-TV order *at the time this was written*. BACKLOG-AA3 later
  /// reordered the non-TV layout to Cast, More Like This, Genre, Studio
  /// (matching Library), but this TV rail was never updated to follow —
  /// left it stale relative to both Library's TV order and this screen's
  /// own current non-TV order. Reordered to match both: Cast, More Like
  /// This, Genre, Studio.
  ///
  /// Feature 45 step 2: built once by [_detailRowHubs] — phone/desktop
  /// renders exactly those rows; TV adds the social rows after them.
  List<MediaHub> _tvRailHubs(
    DiscoverMediaItem item,
    SeerrMediaDetail? detail,
    List<DiscoverMediaItem> similar, {
    bool hasFriendsRail = false,
    bool hasComments = false,
  }) {
    final hubs = _detailRowHubs(item, detail, similar);

    // BACKLOG-Y29 parity follow-up (2026-10-07, explicit user direction —
    // Discovery's TV detail screen should share Library's hero/rail
    // treatment): same trailing order as Library's `_tvDetailHubs`
    // (Friends Activity, then Scrob Ratings, then Comments last).
    if (hasFriendsRail) {
      hubs.add(
        MediaHub(
          id: _tvFriendsActivityHubId,
          title: t.trakt.friendsActivitySectionTitle,
          type: 'friends_activity',
          items: const [],
          size: 0,
        ),
      );
    }
    if (hasComments) {
      hubs.add(
        MediaHub(id: _tvCommentsHubId, title: t.trakt.commentsSectionTitle, type: 'comments', items: const [], size: 0),
      );
    }
    return hubs;
  }

  IconData _tvRailHubIcon(MediaHub hub, int index) {
    if (hub.id == _tvGenreHubId) return Symbols.sell_rounded;
    if (hub.id == _tvStudioHubId) return Symbols.business_rounded;
    if (hub.id == _tvCastHubId) return Symbols.theater_comedy_rounded;
    if (hub.id == _tvCommentsHubId) return Symbols.comment_rounded;
    return Symbols.auto_awesome_rounded;
  }

  /// Genre/Studio/Cast hubs are intercepted here (return true = handled,
  /// don't fall through to the rail's default navigateToMediaItem) — More
  /// Like This deliberately isn't, so a related title still opens back into
  /// this same screen via the existing isDiscoverItem routing.
  bool _handleTvRailActivate(MediaHub hub, MediaItem item) {
    final genreId = item.raw?[_tvGenreIdRawKey];
    if (genreId is int) {
      final genre = _detail?.genres.firstWhereOrNull((g) => g.id == genreId);
      if (genre != null) unawaited(_openGenre(genre));
      return true;
    }
    final studioId = item.raw?[_tvStudioIdRawKey];
    if (studioId is int) {
      final studio = _detail?.studios.firstWhereOrNull((s) => s.id == studioId);
      if (studio != null) unawaited(_openCompany(studio));
      return true;
    }
    final castId = item.raw?[_tvCastIdRawKey];
    if (castId is int) {
      final actor = _detail?.cast.firstWhereOrNull((c) => c.id == castId);
      if (actor != null) _openPerson(actor);
      return true;
    }
    return false;
  }

  /// BACKLOG-Y11: Discovery's own TV screen — dropped entirely by
  /// BACKLOG-Y9 phase 2 (2026-09-20) in favor of rendering the exact same
  /// layout as mobile/desktop, which was the right call at the time (no
  /// shared rail engine existed yet to build a real one on without
  /// duplicating `TvBrowseRail`). Reinstated now that one does —
  /// structurally identical to Library/Home's own TV screens
  /// (`TvSpotlightBackground` + `FocusableActionBar` + `HubRowList`), not a
  /// second bespoke implementation. Originally mirrored
  /// `library_recommended_tab.dart`'s simpler `_buildTvContent` rather than
  /// `media_detail_screen.dart`'s own hero, on the premise that no shared
  /// rail engine existed yet to build a real one on without duplicating
  /// logic. BACKLOG-Y29 parity follow-up (2026-10-07, explicit user
  /// direction — Discovery's detail screen should share the same hero/rail
  /// treatment as Library's) ported over the pieces that premise left
  /// behind: live-measured hero height (instead of a fixed estimate),
  /// bottom-right genre badge, the trailing Comments/Ratings rail row, and
  /// density-aware rail card sizing — the action area stays this screen's
  /// own (request-status/requested-by instead of play/download), which is
  /// the one deliberate, permanent difference.
  Widget _buildTvDetailScreen(
    BuildContext context,
    DiscoverMediaItem item,
    SeerrMediaDetail? detail,
    List<DiscoverMediaItem> similar,
    List<_RowAction> rowActions, {
    required TraktIds commentsIds,
    required bool hasComments,
    required bool hasFriendsRail,
  }) {
    final size = MediaQuery.sizeOf(context);
    final scale = TvLayoutConstants.scaleForSize(size);
    final spotlightItem = _tvSpotlightItem(item, detail);
    final hubs = _tvRailHubs(item, detail, similar, hasFriendsRail: hasFriendsRail, hasComments: hasComments);
    final inlineActions = rowActions.take(2).toList();
    final overflowActions = rowActions.skip(2).toList();
    final hasButtonRow = rowActions.isNotEmpty;
    final isShow = item.mediaType == DiscoverMediaKind.tv;

    if (!_tvInitialActionFocusRequested && inlineActions.isNotEmpty) {
      _tvInitialActionFocusRequested = true;
      final target = inlineActions.first.focusNode;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) target.requestFocus();
      });
    }

    final spotlightTop = 64.0 * scale;
    // BACKLOG-Y29 parity follow-up (2026-10-07): was a fixed estimate
    // (`hasButtonRow ? 300.0 : 230.0`) — now follows the hero's own real,
    // live-measured height (see `onContentHeightChanged` below), same
    // technique `discover_screen.dart`/`media_detail_screen.dart` already
    // use, so the rail sits right after the real content instead of a
    // guessed box that leaves dead space (or clips) whenever a title's
    // real description/metadata turns out shorter or taller than the guess.
    final gapAfterContent = TvLayoutConstants.railGap(scale);
    final railTop = spotlightTop + _tvHeroContentHeight + gapAfterContent;
    final spotlightLeft = (24 * scale).clamp(18.0, 40.0).toDouble();

    // BACKLOG-Y29 parity follow-up: genre, moved to a bottom-right overlay
    // inside the hero box, matching Library's `_buildTvDetailInfoBadges` —
    // `TvSpotlightBackground`'s own generic metadata line has no genre at
    // all (see that widget's `_buildMetadataLine`), so this was previously
    // just missing from Discovery's TV hero entirely, not mis-placed.
    final genres = detail?.genres.map((g) => g.name).toList() ?? const <String>[];

    final actionBar = hasButtonRow
        ? FocusableActionBar(
            spacing: 12,
            onNavigateUp: _backButtonFocusNode.requestFocus,
            onNavigateDown: hubs.isNotEmpty ? () => _tvRailKey.currentState?.requestFocus() : null,
            onBack: () => Navigator.maybePop(context),
            actions: [
              for (final action in inlineActions)
                FocusableAction(
                  focusNode: action.focusNode,
                  onPressed: action.onPressed,
                  builder: (context, state) => _iconActionButtonVisual(
                    icon: action.icon,
                    tooltip: action.tooltip,
                    onPressed: action.onPressed,
                    filled: action.filled,
                    loading: action.loading,
                    label: action.label,
                    showFocus: state.showFocus,
                    actionSize: 46.0 * scale,
                    scale: scale,
                  ),
                ),
              // Comments shortcut (BACKLOG-AA64, user 2026-10-22): an icon in the
              // row, like Library's TV detail; it jumps the rail to Comments.
              if (hasComments)
                FocusableAction(
                  focusNode: _commentsButtonFocusNode,
                  onPressed: () => _tvRailKey.currentState?.jumpToHub(_tvCommentsHubId),
                  builder: (context, state) => _iconActionButtonVisual(
                    icon: Symbols.comment_rounded,
                    tooltip: t.settings.comments,
                    onPressed: () => _tvRailKey.currentState?.jumpToHub(_tvCommentsHubId),
                    filled: false,
                    showFocus: state.showFocus,
                    actionSize: 46.0 * scale,
                    scale: scale,
                  ),
                ),
              // Friends shortcut, as on Library's TV detail: a star that jumps the rail to the
              // Friends row (TV feedback, 2026-11-07).
              if (hasFriendsRail)
                FocusableAction(
                  debugLabel: 'discover_friends',
                  onPressed: () => _tvRailKey.currentState?.jumpToHub(_tvFriendsActivityHubId),
                  builder: (context, state) => _iconActionButtonVisual(
                    icon: Symbols.star_rounded,
                    tooltip: t.trakt.friendsActivitySectionTitle,
                    onPressed: () => _tvRailKey.currentState?.jumpToHub(_tvFriendsActivityHubId),
                    filled: false,
                    showFocus: state.showFocus,
                    actionSize: 46.0 * scale,
                    scale: scale,
                  ),
                ),
              if (overflowActions.isNotEmpty)
                FocusableAction(
                  focusNode: _overflowButtonFocusNode,
                  onPressed: () => _overflowMenuKey.currentState?.showButtonMenu(
                    focusFirstItem: InputModeTracker.isKeyboardMode(context),
                  ),
                  builder: (context, state) => _buildOverflowMenuButton(
                    actions: overflowActions,
                    showFocus: state.showFocus,
                    actionSize: 46.0 * scale,
                    scale: scale,
                  ),
                ),
            ],
          )
        : null;

    final leadingButtonsDown = hasButtonRow
        ? inlineActions.first.focusNode.requestFocus
        : hubs.isNotEmpty
        ? () => _tvRailKey.currentState?.requestFocus()
        : null;

    return Scaffold(
      body: Stack(
        // The backdrop reaches under the sidebar on a page inside a tab (Feature 76).
        clipBehavior: Clip.none,
        children: [
          TvSpotlightBackground(
            item: spotlightItem,
            client: null,
            contentTop: spotlightTop,
            contentBottom: (size.height - railTop).clamp(0.0, double.infinity).toDouble(),
            contentLeft: spotlightLeft,
            contentAlignment: Alignment.topLeft,
            compact: true,
            showPrimaryAction: false,
            actions: actionBar,
            onContentHeightChanged: (height) {
              if (height == _tvHeroContentHeight) return;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                setState(() => _tvHeroContentHeight = height);
              });
            },
          ),
          // Feature 46: "Watched by" sits above the genre chip (display-only
          // on TV — not in the D-pad order yet).
          Positioned(
            left: size.width * 0.57,
            right: spotlightLeft,
            top: spotlightTop,
            height: _tvHeroContentHeight,
            child: Align(
              alignment: Alignment.bottomRight,
              child: Column(
                mainAxisSize: .min,
                crossAxisAlignment: .end,
                children: [
                  // Same pill as the genre chip below — bare white text
                  // vanished over bright artwork (2026-10-15).
                  ScrobWatchersRow(
                    tmdbId: widget.item.tmdbId,
                    isShow: widget.item.mediaType == DiscoverMediaKind.tv,
                    interactive: false,
                    asChip: true,
                    scale: scale,
                    padding: const EdgeInsets.only(bottom: 8),
                  ),
                  // The request's status and who asked when, as on phone and desktop (the TV
                  // page had neither).
                  if (_showBadge)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SeerrStatusBadge(mediaStatus: _status, approvalStatus: _approvalStatus),
                    ),
                  if (_showBadge && (_requestedByName != null || _requestedAt != null))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _buildTvInfoBadgeChip(
                        _requestedByName != null && _requestedAt != null
                            ? t.seerr.requestedByName(
                                name: _requestedByName!,
                                date: formatAbbreviatedDate(_requestedAt!.toIso8601String()),
                              )
                            : _requestedAt != null
                            ? t.seerr.requestedOn(date: formatAbbreviatedDate(_requestedAt!.toIso8601String()))
                            : _requestedByName!,
                        scale,
                      ),
                    ),
                  // One chip per genre, as Library's TV hero (UI-09, UI-03).
                  if (genres.isNotEmpty)
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 6 * scale,
                      runSpacing: 6 * scale,
                      children: [for (final genre in genres) _buildTvInfoBadgeChip(genre, scale)],
                    ),
                ],
              ),
            ),
          ),
          Positioned(top: 0, left: 0, right: 0, child: _cornerButtons(leadingButtonsDown)),
          if (hubs.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              top: railTop,
              // BACKLOG-Y16-follow-up (2026-09-24): was unbounded (no
              // `bottom`) — see `HubRowList`'s own `LayoutBuilder` doc
              // comment for why that let the tallest hub ("More Like
              // This," always last) get silently clipped by the Stack's
              // default hard-edge clip instead of fitting/scrolling.
              bottom: TvLayoutConstants.railBottomSafeMargin(scale),
              // BACKLOG-Y24 (2026-09-25, live debug trace): `Positioned`
              // with both `top` and `bottom` set gives its child a TIGHT
              // height constraint, defeating `HubRowList`'s own internal
              // `SizedBox(height: clampedHeight)` clamp entirely. `Align`
              // loosens that back to a max-only constraint. See
              // discover_screen.dart's identical fix for the full writeup.
              child: Align(
                alignment: Alignment.topLeft,
                child: HubRowList(
                  key: _tvRailKey,
                  spotlight: true,
                  hubs: hubs,
                  iconForHub: _tvRailHubIcon,
                  genreBackdropBuilder: detail?.backdropPath == null
                      ? null
                      : (context) => TmdbImage(
                          url: '$_tmdbBackdropBase${detail!.backdropPath}',
                          decodeWidth: MediaQuery.sizeOf(context).width,
                          fit: BoxFit.cover,
                        ),
                  onActivateItem: _handleTvRailActivate,
                  onNavigateUp: hasButtonRow
                      ? inlineActions.first.focusNode.requestFocus
                      : _backButtonFocusNode.requestFocus,
                  // Back leaves the page from any row, as on Library's detail page.
                  onBack: () => Navigator.maybePop(context),
                  tvCardScale: 0.625,
                  // BACKLOG-Y29 parity follow-up (2026-10-07): same
                  // Friends Activity/Scrob Ratings/Comments embedded
                  // sections Library's detail screen renders inline in its
                  // own rail — see `media_detail_screen.dart`'s
                  // `_tvDetailEmbeddedSectionBuilder` for the shared
                  // mechanism this reuses.
                  embeddedSectionBuilderForHub: (hub) {
                    const embeddedTopPadding = 4.0;
                    if (hub.id == _tvFriendsActivityHubId) {
                      return (context, onNavigateUp, onNavigateDown) => FriendsRailSection(
                        key: _friendsRailKey,
                        ids: commentsIds,
                        isShow: isShow,
                        onNavigateUp: onNavigateUp,
                        onNavigateDown: onNavigateDown,
                        tvCardScale: 0.625,
                        topPadding: embeddedTopPadding,
                        applyHorizontalPadding: false,
                      );
                    }
                    if (hub.id == _tvCommentsHubId) {
                      return (context, onNavigateUp, onNavigateDown) => TraktCommentsSection(
                        key: _commentsKey,
                        ids: commentsIds,
                        isShow: isShow,
                        title: item.title,
                        onNavigateUp: onNavigateUp,
                        onNavigateDown: onNavigateDown,
                        topPadding: embeddedTopPadding,
                        applyHorizontalPadding: false,
                        tvCardScale: 0.625,
                      );
                    }
                    return null;
                  },
                  embeddedFocusFirstForHub: (hub) {
                    if (hub.id == _tvFriendsActivityHubId) return () => _friendsRailKey.currentState?.focusFirst();
                    if (hub.id == _tvCommentsHubId) return () => _commentsKey.currentState?.focusFirst();
                    return null;
                  },
                  // No comments on TV: step over the section (UI-08).
                  hubSkipsFocus: (hub) =>
                      hub.id == _tvCommentsHubId && (_commentsKey.currentState?.hasNothingToFocus ?? false),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = widget.item;
    final detail = _detail;
    final backdropPath = detail?.backdropPath ?? item.posterPath;
    // Feature 41: More Like This drops marked-watched titles like every
    // other Discovery row.
    final preparedSimilar = context.watch<SeerrProvider>().prepareForDiscovery(_similar);
    final watchedCache = context.watch<DiscoverWatchedCache?>();
    final similar = watchedCache == null ? preparedSimilar : filterWatchedDiscoverItems(preparedSimilar, watchedCache);
    // Was a flat 0.5 on every platform, reading as noticeably smaller/not
    // full-screen next to the native library detail page. A first attempt
    // matched that page's full-height (1.0) TV hero exactly, but that page
    // fills that space with an elaborate overlaid title/logo/chips/action
    // row this page doesn't build — left as a full screen of backdrop with
    // the title and everything else pushed a whole screen down (#29
    // follow-up). This settles on a bigger-but-not-full-screen hero with
    // title/tagline/metadata overlaid at the bottom instead (see
    // _buildHero), matching the spirit without porting that whole layout.
    // Capped (2026-09-21 real-device report): the flat 0.6 multiplier looks
    // right on a typical phone/1080p window, but balloons on a large/4K
    // desktop or TV, pushing the bottom-anchored title block a similarly
    // massive distance down — same cap as media_detail_screen.dart's
    // matching non-TV hero, which this page deliberately mirrors.
    final headerHeight = (MediaQuery.sizeOf(context).height * 0.6).clamp(0.0, 780.0).toDouble();
    // BACKLOG-Y11: TV now has its own real screen, _buildTvDetailScreen,
    // built on the same shared TvSpotlightBackground/HubRowList engine
    // Library/Home use — see that method's own doc for the history.
    final isTv = PlatformDetector.isTV();

    // BACKLOG-Y9 phase 2 (2026-09-20): this screen used to fork here into a
    // wholly separate TvBrowseRail-based TV layout (BACKLOG-Y4 phase 1).
    // Dropped entirely, matching Plezy's real architecture (their own
    // Discovery-equivalent has zero TV-hero code) and BACKLOG-Y5's
    // independent finding — TV now renders this exact same layout every
    // other platform does. See BACKLOG-Y9 for the full reasoning.

    // Explicit UP/DOWN chain across whichever sections are actually visible
    // this build. Every item within a given section shares that section's
    // up/down target — left/right chaining within a section is handled
    // separately (genre pills, studio logos, cast tiles each chain among
    // themselves) — see class doc for why this can't just rely on Flutter's
    // built-in geometric traversal (#29 follow-up).
    final showWatchButton = _libraryMatch != null;
    final showTrailerButton =
        detail?.youtubeTrailerKey != null && SettingsService.instance.read(SettingsService.showTrailers);
    // Feature 41: every Discovery title (was Trakt recommendations only),
    // whenever there's somewhere to send the mark — a tracker whose watch
    // state covers Discovery, or a library server to find the copy on.
    final multiServer = context.read<MultiServerProvider?>();
    final showMarkWatchedButton = WatchStateService.instance.hasDiscoverDestination(multiServer);
    final showRateButton =
        TrackerRegistry.all.any((t) => t is TrackerBase && t is RateableTracker && t.canRate) ||
        canFindLibraryMatches(multiServer);
    final markedWatched =
        _markedWatchedOverride ??
        (context.watch<DiscoverWatchedCache?>()?.isWatched(
              widget.item.tmdbId,
              isShow: widget.item.mediaType == DiscoverMediaKind.tv,
            ) ==
            true);

    final turnedDown =
        watchedCache?.isNotInterested(widget.item.tmdbId, isShow: widget.item.mediaType == DiscoverMediaKind.tv) ??
        false;

    // BACKLOG-U1 follow-up: at most 2 actions show as direct icon buttons —
    // anything beyond that goes into the ⋮ overflow instead of growing the
    // row further, per direct user request. Priority order: Watch/Request
    // first (the primary call to action), then Mark as Watched, then
    // Trailer — with today's 3 possible actions that means Trailer is the
    // only one that can ever land in the overflow, but this is built to
    // stay correct if a 4th action is added later rather than relying on
    // there only ever being 3.
    // Moved above the action row: the ⋮ menu offers a Comments shortcut too.
    final commentsAvailable = context.select<CommentsProvider?, bool>((p) => p?.isAvailable ?? false);
    final commentsIds = TraktIds(tmdb: item.tmdbId);
    final hasComments = commentsAvailable && commentsIds.hasAny;
    final rowActions = <_RowAction>[
      if (showWatchButton)
        _RowAction(
          icon: Symbols.play_circle_rounded,
          tooltip: t.seerr.availableToWatch,
          onPressed: _openLibraryMatch,
          focusNode: _watchButtonFocusNode,
          label: t.seerr.watchNow,
        )
      else if (_showButton)
        _RowAction(
          icon: Symbols.add_rounded,
          tooltip: t.seerr.request,
          onPressed: busy ? null : _request,
          focusNode: _requestButtonFocusNode,
          filled: true,
          loading: busy,
          label: t.seerr.request,
        ),
      if (showMarkWatchedButton)
        _RowAction(
          // Same toggle, same two icons/tooltips as the native library
          // detail screen's own watched checkmark (2026-09-01 follow-up:
          // "can we do the reverse" — yes, mirrors WatchActions.setWatched's
          // reversibility, just against Trakt history instead of local
          // watch state).
          icon: markedWatched ? Symbols.remove_done_rounded : Symbols.check_rounded,
          tooltip: markedWatched ? t.tooltips.markAsUnwatched : t.tooltips.markAsWatched,
          onPressed: busy ? null : (markedWatched ? _unmarkWatched : _markWatched),
          focusNode: _markWatchedButtonFocusNode,
          loading: busy,
        ),
      // UI-03: off TV, Rate is the chip at the end of the fact pills, as on Library.
      if (showRateButton && PlatformDetector.isTV())
        _RowAction(
          icon: Symbols.star_rounded,
          tooltip: t.mediaMenu.rate,
          onPressed: () => unawaited(_rate()),
          focusNode: _rateButtonFocusNode,
        ),
      if (_ownRequest != null)
        _RowAction(
          icon: Symbols.cancel_rounded,
          tooltip: t.seerr.cancelRequest,
          onPressed: busy ? null : _cancelOwnRequest,
          focusNode: _cancelRequestButtonFocusNode,
        ),
      if (showTrailerButton)
        _RowAction(
          icon: Symbols.theaters_rounded,
          tooltip: t.tooltips.playTrailer,
          onPressed: () => unawaited(_launchTrailer(detail!.youtubeTrailerKey!)),
          focusNode: _trailerButtonFocusNode,
        ),
      // Feature 46: same choice as the long-press menu. A profile whose
      // Not interested is admin-locked can turn titles down but not back.
      if (watchedCache != null && !(turnedDown && watchedCache.notInterestedLocked))
        _RowAction(
          icon: turnedDown ? Symbols.visibility_rounded : Symbols.visibility_off_rounded,
          tooltip: turnedDown ? t.mediaMenu.interestedAgain : t.mediaMenu.notInterested,
          onPressed: () => unawaited(_setNotInterested(!turnedDown)),
          focusNode: _notInterestedButtonFocusNode,
        ),
    ];
    // Comments shortcut (BACKLOG-AA64, user 2026-10-22): scrolls to the
    // comments. An icon in the row on desktop, an entry in the ⋮ menu on phones
    // (where the row has no room); never one of the two inline slots.
    final commentsAction = hasComments
        ? _RowAction(
            icon: Symbols.comment_rounded,
            tooltip: t.settings.comments,
            onPressed: () => scrollContextToCenter(_commentsKey.currentContext),
            focusNode: _commentsButtonFocusNode,
          )
        : null;
    // BACKLOG-U5: merged Trakt/TMDB/scrob availability, not Trakt-only —
    // see media_detail_screen.dart's _showCommentsSection for the same fix.
    // Moved above the `isTv` early-return (BACKLOG-Y29 parity follow-up,
    // 2026-10-07) so the TV branch can also gate its own Comments/Ratings
    // rail row on the same real availability, matching Library's detail
    // screen — these were previously only computed on the non-TV path.
    final traktFriendsActivityAvailable = context.select<TraktFriendsActivityProvider?, bool>(
      (p) => p?.isAvailable ?? false,
    );
    final hasFriendsActivity = traktFriendsActivityAvailable && commentsIds.hasAny;
    // BACKLOG-U6: separate, additive row alongside Friends Activity above —
    // not gated on commentsIds since it keys off item.tmdbId directly, not
    // a resolved TraktIds.
    final scrobRatings = context.watch<ScrobRatingsProvider?>();
    final hasScrobRatings = scrobRatings?.isAvailable ?? false;
    // Feature 55 / BACKLOG-AA32: both sources feed one Friends rail. With Scrob connected it always
    // shows, for your own Rate tile, even with friends' ratings hidden (TV feedback, 2026-11-07:
    // rate before marking watched).
    final hasFriendsRail = hasFriendsActivity || hasScrobRatings || (scrobRatings?.isConnected ?? false);
    // Friends shortcut, as on TV (user, 2026-11-07: a change asked for on one device goes on
    // all of them): a star after Comments that scrolls to the Friends rail. Placed like
    // Comments: in the row on desktop, in the ⋮ menu on phones.
    final friendsAction = hasFriendsRail
        ? _RowAction(
            icon: Symbols.star_rounded,
            tooltip: t.trakt.friendsActivitySectionTitle,
            onPressed: () => scrollContextToCenter(_friendsRailKey.currentContext),
            focusNode: _friendsButtonFocusNode,
          )
        : null;
    final inlineActions = rowActions.take(2).toList();
    final isMobileRow = PlatformDetector.isMobile(context);
    final commentsInRow = commentsAction != null && !isMobileRow;
    final friendsInRow = friendsAction != null && !isMobileRow;
    final overflowActions = [
      ...rowActions.skip(2),
      if (!commentsInRow) ?commentsAction,
      if (!friendsInRow) ?friendsAction,
    ];
    final hasButtonRow = rowActions.isNotEmpty;
    // BACKLOG-Y11: TV gets its own real spotlight-hero+rail screen, built on
    // the shared engine — see _buildTvDetailScreen's own doc comment for why
    // this reinstates what BACKLOG-Y9 phase 2 deliberately dropped.
    // Everything below this point only ever runs for non-TV now.
    if (isTv) {
      return _buildTvDetailScreen(
        context,
        item,
        detail,
        similar,
        rowActions,
        commentsIds: commentsIds,
        hasComments: hasComments,
        hasFriendsRail: hasFriendsRail,
      );
    }
    // Cast, More Like This, Genre and Studio are one HubRowList (Feature 45
    // step 2, was Cast as its own section) — one `requestFocus()` hands off
    // to whichever row the list itself is "at."
    final detailRowHubs = _detailRowHubs(item, detail, similar);
    final hasRelatedHubs = detailRowHubs.isNotEmpty;

    final sectionFocusers = <VoidCallback>[
      // inlineActions is always non-empty when hasButtonRow is true (it's
      // the first up-to-2 entries of a non-empty rowActions).
      if (hasButtonRow) () => inlineActions.first.focusNode.requestFocus(),
      if (hasRelatedHubs) () => _relatedHubListKey.currentState?.requestFocus(),
      // The one Friends rail (Feature 55 / BACKLOG-AA32) sits right before
      // Comments — "who watched" reads naturally ahead of "what they said."
      if (hasFriendsRail) () => _friendsRailKey.currentState?.focusFirst(),
      // Comments is deliberately the last section (2026-09-02 follow-up).
      if (hasComments) () => _commentsKey.currentState?.focusFirst(),
    ];
    var sectionIndex = 0;
    (VoidCallback, VoidCallback?) sectionNav() {
      final i = sectionIndex++;
      final up = i == 0 ? _backButtonFocusNode.requestFocus : sectionFocusers[i - 1];
      final down = i == sectionFocusers.length - 1 ? null : sectionFocusers[i + 1];
      return (up, down);
    }

    final buttonRowNav = hasButtonRow ? sectionNav() : null;
    final relatedHubsNav = hasRelatedHubs ? sectionNav() : null;
    final friendsRailNav = hasFriendsRail ? sectionNav() : null;
    final commentsNav = hasComments ? sectionNav() : null;
    final leadingButtonsDown = sectionFocusers.isEmpty ? null : sectionFocusers.first;

    // BACKLOG-AA52: desktop scrolls but wears the TV hero — a fixed backdrop
    // with title, overview, pills and controls left-aligned over it.
    final desktopHero = backdropPath != null && !PlatformDetector.isMobile(context);
    final showHeroOverlay = backdropPath != null && !desktopHero;
    final clusterAlign = desktopHero ? Alignment.centerLeft : Alignment.center;
    final isMobile = PlatformDetector.isMobile(context);
    final actionCluster = <Widget>[
      // BACKLOG-AA3 follow-up (2026-10-07, explicit user
      // direction): "centre the request, trailer and
      // status row as we do in library" —
      // media_detail_screen.dart's own non-TV hero centers
      // its badge/chip/action-row cluster (see
      // _buildHeroHeaderContent's own `crossAxisAlignment:
      // .center` doc comment); title/overview text above
      // stays left-aligned as normal body content, only
      // this cluster centers.
      if (_showBadge)
        Align(
          alignment: clusterAlign,
          child: SeerrStatusBadge(mediaStatus: _status, approvalStatus: _approvalStatus),
        ),
      if (_showBadge && (_requestedByName != null || _requestedAt != null || _addedViaService != null)) ...[
        const SizedBox(height: 4),
        // Same faded-pill treatment as the genre chips and
        // SeerrStatusBadge above it, rather than plain text
        // (2026-09-01 follow-up) — neutral onSurfaceVariant
        // tint, since this is attribution, not a status with
        // its own semantic color.
        Align(
          alignment: clusterAlign,
          child: _buildAccentPill(
            theme,
            _requestedByName != null && _requestedAt != null
                ? t.seerr.requestedByName(
                    name: _requestedByName!,
                    date: formatAbbreviatedDate(_requestedAt!.toIso8601String()),
                  )
                : _requestedAt != null
                ? t.seerr.requestedOn(date: formatAbbreviatedDate(_requestedAt!.toIso8601String()))
                : _requestedByName ?? _addedViaService!,
            accent: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
      if (_showBadge && hasButtonRow) const SizedBox(height: 12),
      // Watch/Request and Trailer used to be two stacked
      // full-width buttons; the user asked for them inline
      // instead (#29 follow-up). At most 2 render as direct
      // icon buttons (see rowActions/inlineActions/
      // overflowActions above) with the rest behind a ⋮ —
      // icon-only, matching the native library detail
      // screen's own action-row convention, rather than the
      // text-labelled pills this used to be — per direct
      // user feedback (2026-09-01 follow-up). Wrapped in a
      // horizontal scroll view as a safety net for very
      // narrow screens/large text scale.
      // BACKLOG-Y4 phase 4: was a manually-chained Row of
      // FocusableButtons (each wiring its own left/right
      // neighbor by hand). FocusableActionBar is the same
      // shared row widget media_detail_screen.dart's own
      // action row already uses (its download-state-machine
      // button included) — it owns left/right/up/down
      // chaining between its own actions itself, so this
      // only needs to supply the row-level up/down target,
      // the same "the gap was just never calling it" pattern
      // as phase 1's TvBrowseRail adoption.
      if (hasButtonRow)
        // BACKLOG-AA3 follow-up: LayoutBuilder +
        // ConstrainedBox(minWidth) + Center is the standard
        // "center when it fits, scroll normally when it
        // doesn't" pattern — SingleChildScrollView alone
        // always fills the available width and never
        // centers a shorter child itself, so a bare Center
        // here would have no visible effect.
        LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: Align(
                alignment: clusterAlign,
                child: FocusableActionBar(
                  spacing: 12,
                  // UI-23: Request and Watch get their own line on a phone, as
                  // Play does on Library's title page.
                  firstOnOwnLine: inlineActions.first.label != null && PlatformDetector.isPortraitPhone(context),
                  onNavigateUp: buttonRowNav?.$1,
                  onNavigateDown: buttonRowNav?.$2,
                  onBack: () => Navigator.maybePop(context),
                  actions: [
                    for (final action in inlineActions)
                      FocusableAction(
                        focusNode: action.focusNode,
                        onPressed: action.onPressed,
                        builder: (context, state) => _iconActionButtonVisual(
                          icon: action.icon,
                          tooltip: action.tooltip,
                          onPressed: action.onPressed,
                          filled: action.filled,
                          loading: action.loading,
                          label: action.label,
                          showFocus: state.showFocus,
                        ),
                      ),
                    if (commentsInRow)
                      FocusableAction(
                        focusNode: commentsAction.focusNode,
                        onPressed: commentsAction.onPressed,
                        builder: (context, state) => _iconActionButtonVisual(
                          icon: commentsAction.icon,
                          tooltip: commentsAction.tooltip,
                          onPressed: commentsAction.onPressed,
                          filled: false,
                          showFocus: state.showFocus,
                        ),
                      ),
                    if (friendsInRow)
                      FocusableAction(
                        focusNode: friendsAction.focusNode,
                        onPressed: friendsAction.onPressed,
                        builder: (context, state) => _iconActionButtonVisual(
                          icon: friendsAction.icon,
                          tooltip: friendsAction.tooltip,
                          onPressed: friendsAction.onPressed,
                          filled: false,
                          showFocus: state.showFocus,
                        ),
                      ),
                    if (overflowActions.isNotEmpty)
                      FocusableAction(
                        focusNode: _overflowButtonFocusNode,
                        onPressed: () => _overflowMenuKey.currentState?.showButtonMenu(
                          focusFirstItem: InputModeTracker.isKeyboardMode(context),
                        ),
                        builder: (context, state) =>
                            _buildOverflowMenuButton(actions: overflowActions, showFocus: state.showFocus),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      if (errorText != null) ...[
        const SizedBox(height: 12),
        Text(errorText!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
      ],
    ];
    // The genre/rating chips, shared by the page body and (on a phone) the hero's footer.
    // UI-03: the same fact pills as Library's hero, in its order: year, age
    // rating, runtime ("2h 12min"), genres, rating, then Rate (was a grey
    // "1946 • 131 min • Released" line under the title).
    final factPills = <Widget>[
      if (item.year != null) _buildInfoPill(theme, '${item.year}'),
      if (detail?.certification != null) _buildInfoPill(theme, detail!.certification!),
      if (detail?.runtimeMinutes case final minutes? when minutes > 0)
        _buildInfoPill(theme, formatDurationTextual(minutes * 60 * 1000)),
      // Kept from the old line (user, 2026-10-23): what a show request covers.
      if (_seasonCountLabel(detail) case final seasons?) _buildInfoPill(theme, seasons),
      for (final genre in detail?.genres ?? const <SeerrGenre>[]) _buildInfoPill(theme, genre.name),
      if ((detail?.voteAverage ?? item.voteAverage) case final vote? when vote > 0) _buildVoteChip(theme, vote),
      if (showRateButton) _buildRateChip(theme),
      if (hasScrobRatings)
        ScrobWatchersRow(tmdbId: item.tmdbId, isShow: item.mediaType == DiscoverMediaKind.tv, asChip: true),
    ];
    final chipsRow = factPills.isEmpty
        ? null
        : SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: isMobile ? WrapAlignment.center : WrapAlignment.start,
              spacing: 8,
              runSpacing: 8,
              children: factPills,
            ),
          );
    // Like Library's phone hero: the chips and the action row sit inside the hero, so the sections
    // below start at the same height on both pages.
    final heroFooterOn = isMobile && showHeroOverlay;
    final heroFooter = heroFooterOn
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (chipsRow != null) ...[chipsRow, const SizedBox(height: 16)],
              ...actionCluster,
            ],
          )
        : null;
    return Scaffold(
      body: Stack(
        // The backdrop reaches under the sidebar on a page inside a tab (Feature 76).
        clipBehavior: Clip.none,
        children: [
          if (desktopHero)
            Positioned.fill(
              child: TvSpotlightBackground(
                item: _tvSpotlightItem(item, detail),
                client: null,
                showInfo: false,
                rasterizeGradients: false,
                fadeRampStart: 0.25,
                fadeRampEnd: 0.6,
              ),
            ),
          // BACKLOG-Y11: TV now returns from _buildTvDetailScreen above,
          // well before this point — this Scaffold only ever renders for
          // mobile/desktop now, so the hero is always the non-TV treatment.
          CustomScrollView(
            controller: _pageScrollController,
            slivers: [
              if (showHeroOverlay)
                SliverToBoxAdapter(
                  child: _buildHero(theme, backdropPath, headerHeight, item: item, detail: detail, footer: heroFooter),
                ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(16, desktopHero ? 72 : (showHeroOverlay ? 0 : 16), 16, 16),
                sliver: SliverToBoxAdapter(
                  child: Builder(
                    builder: (context) {
                      // BACKLOG-AA3 follow-up (2026-10-08, real-device
                      // report): "the request etc button should be before
                      // the overview on mobile and after on desktop and
                      // TV" — Library's own hero puts its action row ahead
                      // of Overview everywhere; Discovery only matched that
                      // on TV (`_buildTvDetailForeground`'s own fixed
                      // order). Built once as a list, not a second copy —
                      // only one of the two `isMobile`/`!isMobile` spreads
                      // below is ever true for a given build, so this never
                      // actually inserts the same widgets twice.
                      return Column(
                        crossAxisAlignment: .start,
                        children: [
                          // Title/tagline/year-runtime-status now overlay the
                          // hero itself (see _buildHero) — was a separate block
                          // here, which with the hero's now-bigger height read
                          // as "pushed to the bottom of the page" (#29
                          // follow-up). Only shown here as a fallback for the
                          // no-backdrop case, where there's no hero to overlay.
                          if (!showHeroOverlay) ...[
                            // BACKLOG-Y3/Y4: matches media_detail_screen.dart's
                            // own title treatment via the shared DetailTitleText
                            // — this row previously used plain headlineSmall
                            // text, a real size gap from Library's hero title
                            // found via real device testing. No forced
                            // white/shadow here (unlike the hero-overlay title
                            // below): this fallback renders on the plain page
                            // background, not over a backdrop image.
                            DetailTitleText(
                              item.title,
                              textAlign: isMobile ? TextAlign.center : null,
                              alignment: isMobile ? Alignment.center : Alignment.centerLeft,
                            ),
                            // No tagline: Library's hero has none (UI-03).
                          ],
                          // BACKLOG-AA3 (2026-10-07, explicit user direction —
                          // "strange[n] the discovery details in the correct
                          // order"): genre pills and studio logos used to render
                          // inline here, ahead of the action row and Cast. Moved
                          // out entirely into the combined Genre/Studio/More
                          // Like This rail below Cast, matching
                          // media_detail_screen.dart's own section order exactly
                          // (Cast, then More Like This, then Genre, then
                          // Studio). The certification pill stays inline here —
                          // it's a fact about this title, not a tappable
                          // browse-by category like genre/studio are.
                          //
                          // BACKLOG-AA3 follow-up (2026-10-08, real-device
                          // report): Library's own hero kept genre as plain,
                          // non-tappable informational text alongside its
                          // content-rating chip (`_buildMetadataChip`,
                          // `media_detail_screen.dart`) even after its rail chip
                          // also exists — Discovery lost that entirely when the
                          // tappable inline genre pills were removed above. Genre
                          // names restored here as non-tappable pills —
                          // information, not navigation; the rail chip below
                          // Cast remains the only tappable genre entry point.
                          // Styled via `_buildInfoPill` (neutral, matching
                          // Library exactly), not `_buildAccentPill` — a second
                          // real-device report the same day found the initial
                          // accent-pink pill treatment didn't match Library's
                          // neutral chips either.
                          //
                          // Feature 46: "Watched by" joins the end of this row
                          // as a chip (2026-10-15 user request — it looked out
                          // of place as a lone line between rails), same as
                          // Library's hero. Draws nothing until someone has.
                          if (desktopHero && item.overview != null && item.overview!.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: TvLayoutConstants.heroContentMaxWidth),
                              // UI-03: folded to 4 lines with "More", as on Library.
                              child: CollapsibleText(
                                text: item.overview!,
                                maxLines: 4,
                                style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
                              ),
                            ),
                          ],
                          if (chipsRow != null && !heroFooterOn) ...[const SizedBox(height: 12), chipsRow],

                          // BACKLOG-AA3 follow-up (2026-10-08, real-device
                          // report): "the request etc button should be before
                          // the overview on mobile and after on desktop and
                          // TV" — see the `isMobile`/`actionCluster` set up
                          // above this Column.
                          if (isMobile && !heroFooterOn) ...[const SizedBox(height: 16), ...actionCluster],
                          if (!desktopHero && item.overview != null && item.overview!.isNotEmpty) ...[
                            // UI-03: Library's heading (no icon) and folded text.
                            const SizedBox(height: 16),
                            Text(t.discover.overview, style: _sectionTitleStyle(context)),
                            const SizedBox(height: 12),
                            CollapsibleText(
                              text: item.overview!,
                              maxLines: isMobile ? 6 : 4,
                              style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
                            ),
                          ],
                          if (!isMobile) ...[const SizedBox(height: 24), ...actionCluster],
                        ],
                      );
                    },
                  ),
                ),
              ),
              if (hasRelatedHubs)
                SliverToBoxAdapter(
                  // BACKLOG-AA3 (2026-10-07, explicit user direction): was a
                  // single HubSection holding only More Like This, with
                  // Genre/Studio rendered separately as inline pills/logos
                  // further up the page, ahead of the action row and Cast.
                  // Now one combined HubRowList — More Like This, then
                  // Genre, then Studio — positioned after Cast, matching
                  // media_detail_screen.dart's own `[..._relatedHubs,
                  // ..._genreStudioHubs(metadata)]` order exactly. Genre/
                  // Studio taps route through `_handleTvRailActivate`, the
                  // same handler this screen's TV rail already uses for
                  // the identical hubs (see `_tvRailHubs`) — More Like This
                  // items carry no genre/studio raw key, so that handler
                  // falls through to the default navigateToMediaItem path
                  // for them, same as the old HubSection's default tap
                  // behavior.
                  //
                  // 2026-09-20 correction (carried over): this
                  // SliverToBoxAdapter is a sibling of the screen's
                  // SliverPadding(16)-wrapped Column, not a child of it —
                  // `inset: true` needs that 16px provided explicitly here
                  // instead, same amount _buildCastSection's own title
                  // Padding already uses.
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: HubRowList(
                      key: _relatedHubListKey,
                      hubs: detailRowHubs,
                      inset: true,
                      iconForHub: _tvRailHubIcon,
                      // BACKLOG-AA3 follow-up: no genreBackdropBuilder here
                      // (unlike the TV rail above) — matches
                      // media_detail_screen.dart's own non-TV HubRowList
                      // call exactly, which relies solely on each genre
                      // item's own resolved thumbPath (_genreHubItem /
                      // _loadGenreBackdrop) with no shared-image fallback.
                      onActivateItem: _handleTvRailActivate,
                      onNavigateUp: relatedHubsNav?.$1,
                    ),
                  ),
                ),
              if (hasFriendsRail)
                SliverToBoxAdapter(
                  // Same 16px provided here, and rows told not to add their own, as
                  // the related-hubs list above, so Friends and Comments line up with
                  // Genres, Studio, More Like This and Cast (Windows test, 2026-10-23).
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: FriendsRailSection(
                      applyHorizontalPadding: false,
                      key: _friendsRailKey,
                      ids: commentsIds,
                      isShow: item.mediaType == DiscoverMediaKind.tv,
                      titleStyle: _sectionTitleStyle(context),
                      onNavigateUp: friendsRailNav?.$1,
                      onNavigateDown: friendsRailNav?.$2,
                    ),
                  ),
                ),
              // Comments is deliberately the last section (2026-09-02
              // follow-up).
              if (hasComments)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TraktCommentsSection(
                      applyHorizontalPadding: false,
                      key: _commentsKey,
                      ids: commentsIds,
                      isShow: item.mediaType == DiscoverMediaKind.tv,
                      title: item.title,
                      titleStyle: _sectionTitleStyle(context),
                      onNavigateUp: commentsNav?.$1,
                      onNavigateDown: commentsNav?.$2,
                    ),
                  ),
                ),
            ],
          ),
          // The shared corner buttons, with the scrim behind them once the page
          // scrolls (UI-26). It was a light fade here, and a section heading
          // (Cast, in the 2026-09-20 real mobile report) still showed through.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _cornerButtons(leadingButtonsDown, scrollOffset: _pageScrollOffset),
          ),
        ],
      ),
    );
  }

  /// The round back and home buttons in the corner, through the shared
  /// [TitlePageCornerButtons]; with [scrollOffset] (the scrolling layout) a
  /// scrim comes in behind them once the page scrolls (UI-26).
  Widget _cornerButtons(VoidCallback? leadingButtonsDown, {ValueListenable<double>? scrollOffset}) =>
      TitlePageCornerButtons(
        scrollOffset: scrollOffset,
        buttons: [
          AppBarBackButton(
            style: BackButtonStyle.circular,
            focusNode: _backButtonFocusNode,
            onNavigateRight: _showHomeButton ? _homeButtonFocusNode.requestFocus : null,
            onNavigateDown: leadingButtonsDown,
          ),
          if (_showHomeButton)
            CircularIconActionButton(
              icon: Symbols.home_rounded,
              semanticLabel: t.common.home,
              onPressed: _goHome,
              focusNode: _homeButtonFocusNode,
              onNavigateLeft: _backButtonFocusNode.requestFocus,
              onNavigateDown: leadingButtonsDown,
            ),
        ],
      );

  /// Accent pill using the scheme slot that actually carries the active
  /// theme preset's colour (Plum/Netflix/Plex/etc.) — `colorScheme.primary`.
  /// `primaryContainer`/`secondaryContainer` are deliberately neutral
  /// (`= surface`) across every preset in `mono_theme.dart`, so a pill
  /// built from those renders grey regardless of preset — confirmed via
  /// real-device feedback (2026-07-13) on the Plum preset specifically. A
  /// tinted (not solid) fill keeps it readable as a pill rather than a
  /// solid accent button. Used for both the certification badge (not
  /// tappable) and genre chips (tappable through to a genre-filtered grid,
  /// [_openGenre]).
  Widget _buildAccentPill(ThemeData theme, String label, {VoidCallback? onTap, Color? accent}) {
    accent ??= theme.colorScheme.primary;
    return DetailPillChip(
      label: label,
      backgroundColor: accent.withValues(alpha: 0.18),
      foregroundColor: accent,
      onTap: onTap,
    );
  }

  /// BACKLOG-AA3 follow-up (2026-10-08, real-device report): certification/
  /// genre pills here were using [_buildAccentPill]'s theme-accent (pink)
  /// style — a real side-by-side comparison against Library's own hero
  /// showed this as an obvious mismatch, not a deliberate difference worth
  /// keeping. Matches `media_detail_screen.dart`'s `_buildMetadataChip`
  /// exactly instead: neutral `secondaryContainer` tint, same default
  /// padding/font size (this screen has no TV-scaling need, `_buildHero`'s
  /// TV branch uses its own `_buildTvInfoBadgeChip` already).
  Widget _buildInfoPill(ThemeData theme, String label) {
    return DetailPillChip(
      label: label,
      backgroundColor: theme.colorScheme.secondaryContainer.withValues(alpha: 0.8),
      foregroundColor: theme.colorScheme.onSecondaryContainer,
    );
  }

  /// The title's rating, Library's ★ chip (`_buildRatingChip`) exactly (UI-03).
  Widget _buildVoteChip(ThemeData theme, double vote) {
    final colorScheme = theme.colorScheme;
    return MediaRatingBadge.chip(
      imageUri: null,
      value: vote,
      fallbackIcon: Symbols.star_rounded,
      foregroundColor: colorScheme.onSecondaryContainer,
      backgroundColor: colorScheme.secondaryContainer.withValues(alpha: 0.8),
      iconSize: 16,
      spacing: 4,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      textStyle: TextStyle(color: colorScheme.onSecondaryContainer, fontSize: 13, fontWeight: FontWeight.w600),
    );
  }

  /// Rate, as Library's user-rating chip (UI-03): one Rate control on both
  /// pages, at the end of the fact pills. Down goes to the main action.
  Widget _buildRateChip(ThemeData theme) {
    return ListenableBuilder(
      listenable: _rateButtonFocusNode,
      builder: (context, _) {
        final colorScheme = Theme.of(context).colorScheme;
        final fgColor = colorScheme.onSecondaryContainer;
        void activate() => unawaited(_rate());
        return FocusableWrapper(
          focusNode: _rateButtonFocusNode,
          onSelect: activate,
          borderRadius: 100,
          disableScale: true,
          useBackgroundFocus: true,
          onKeyEvent: (_, event) {
            if (!event.isActionable || !event.logicalKey.isDownKey) return KeyEventResult.ignored;
            final main = _watchButtonFocusNode.context != null ? _watchButtonFocusNode : _requestButtonFocusNode;
            if (main.context == null) return KeyEventResult.ignored;
            main.requestFocus();
            return KeyEventResult.handled;
          },
          child: GestureDetector(
            onTap: activate,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: colorScheme.secondaryContainer.withValues(alpha: 0.8),
                borderRadius: const BorderRadius.all(Radius.circular(100)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon(Symbols.star_rounded, fill: 0, color: fgColor, size: 16),
                  const SizedBox(width: 4),
                  Text(
                    t.mediaMenu.rate,
                    style: TextStyle(color: fgColor, fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// BACKLOG-Y29 parity follow-up (2026-10-07): same small bottom-right pill
  /// style as Library's `_buildTvInfoBadgeChip` (`media_detail_screen.dart`)
  /// — deliberately smaller than `_buildAccentPill` above, matching how
  /// small Plex's own equivalent bottom-right badges render.
  Widget _buildTvInfoBadgeChip(String text, double scale) {
    final colorScheme = Theme.of(context).colorScheme;
    return DetailPillChip(
      label: text,
      backgroundColor: colorScheme.secondaryContainer.withValues(alpha: 0.8),
      foregroundColor: colorScheme.onSecondaryContainer,
      horizontalPadding: 10 * scale,
      verticalPadding: 5 * scale,
      fontSize: 12 * scale,
    );
  }

  /// "3 seasons" for a show, so it is clear what is being requested (user,
  /// 2026-10-23). Null for a movie or while the detail is still loading.
  String? _seasonCountLabel(SeerrMediaDetail? detail) {
    final count = detail?.seasons.length ?? 0;
    if (count == 0) return null;
    return count == 1 ? t.seerr.seasonCountOne : t.seerr.seasonCountMany(count: count);
  }

  /// Shared Watch/Request/Trailer button — was a bare `FilledButton`
  /// (Watch/Trailer) with only Flutter's subtle default keyboard focus, next
  /// to the one button (Request) that already used the app's TV-style
  /// [FocusableButton] wrapper. That mismatch is what read as "hard to see
  /// what has focus" on this screen (#29 follow-up) — all three now share
  /// the same clear focus decoration.
  /// Icon-only circular action button — matches the native library detail
  /// screen's own action-row convention (Play/Download/mark-watched/⋮, no
  /// text on any of them), swapped in from an earlier text-labelled-pill
  /// design per direct user feedback (2026-09-01 follow-up) after three
  /// pills overflowed on narrow phone screens. [tooltip] carries the label
  /// long-press/hover still reveals, so it's not lost, just not always-on.
  /// The bare visual only — no focus/navigation wiring. BACKLOG-Y9 phase 2
  /// (2026-09-20): used to also be shared by a TV-only standalone action
  /// button (`_buildIconActionButton`, its own `FocusableButton` wrapper,
  /// since it wasn't part of a row) — removed along with the rest of this
  /// screen's separate TV hero. Every platform now goes through the one
  /// caller below (BACKLOG-Y4 phase 4), which wires focus via
  /// [FocusableActionBar] instead — that widget already owns left/right/
  /// up/down chaining between its own actions, so double-wrapping each
  /// button in its own [FocusableButton] on top of that would fight it for
  /// D-pad key handling.
  Widget _iconActionButtonVisual({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
    required bool filled,
    bool loading = false,
    String? label,
    bool showFocus = false,
    double actionSize = 48.0,
    double scale = 1.0,
  }) {
    final iconWidget = loading ? const LoadingIndicatorBox() : AppIcon(icon, fill: 1);
    // BACKLOG-AA5 (2026-10-10, real Android TV report): this branch used to
    // be a static, always-labelled `FilledButton` regardless of platform —
    // correct for mobile/desktop (no focus-driven collapse concept, the
    // label should always be visible for a touch target), but on TV it
    // meant Request/Watch never collapsed to icon-only like every other
    // action button, and `filled`'s permanent pink fill read as a focus
    // highlight that wasn't actually tied to real `FocusNode.hasFocus` —
    // the exact same "static business-state flag masquerading as a focus
    // highlight" bug already found and fixed twice elsewhere this session
    // (`profile_switch_screen.dart`, `dialog_action_button.dart`), in a
    // third location. TV now routes through the same `ExpandingIconActionButton`
    // every other button on this row uses, keeping the label text but
    // deriving both the fill color and the icon-only/expanded state from
    // real focus, same as everywhere else.
    // Desktop gets the same button as TV, not a smaller static one (Windows test,
    // 2026-10-23).
    if (label != null && !PlatformDetector.isTV() && !PlatformDetector.isDesktopOS()) {
      return Tooltip(
        message: tooltip,
        child: filled
            ? FilledButton.icon(onPressed: onPressed, icon: iconWidget, label: Text(label))
            : FilledButton.tonalIcon(onPressed: onPressed, icon: iconWidget, label: Text(label)),
      );
    }
    // The same button as Library's action row: a labelled pill under keyboard or
    // remote focus, a label below it under the mouse (UI-13).
    return ExpandingIconActionButton(
      icon: iconWidget,
      onPressed: onPressed,
      label: label ?? tooltip,
      showFocus: showFocus,
      actionSize: actionSize,
      scale: scale,
      filled: filled,
      longPressLabel: true,
    );
  }

  final _overflowMenuKey = GlobalKey<AppMenuButtonState<int>>();

  /// ⋮ overflow — holds whatever [_RowAction]s didn't fit as direct icons
  /// (just Trailer today, but built to hold more if a future action pushes
  /// the row past 2 again). Like every menu (BACKLOG-AA40) it slides up as a
  /// bottom sheet on mobile — the same presentation the native library
  /// detail screen's own ⋮ menu uses (`MediaContextMenu`, via the same
  /// underlying `OverlaySheetController.showAdaptive`), rather than a small
  /// anchored popup that read as inconsistent next to it (2026-09-01
  /// follow-up) — this doesn't reuse `MediaContextMenu` itself, since that
  /// widget's actions (Rate, Play Version, File Info, Play in External
  /// Player, Download) are all owned-library concepts that don't apply to
  /// a Discovery item that may not even be on the server yet.
  ///
  /// `AppMenuButton` normally renders its own trigger (via `icon:`/
  /// `child:`), but that only wraps a plain visual in a bare `IconButton`
  /// internally — to keep the same `IconButton.filledTonal` circle styling
  /// the other row buttons use, the visible tap target here is a sibling
  /// `IconButton.filledTonal` that calls `showButtonMenu()` directly;
  /// `AppMenuButton` itself renders zero-size (`SizedBox.shrink`), purely
  /// holding the entries/key so this screen's own `FocusableButton` (for
  /// keyboard/D-pad SELECT) can drive the exact same menu.
  ///
  /// `showButtonMenu()` needs `focusFirstItem: InputModeTracker.isKeyboardMode(context)`
  /// passed explicitly at both call sites — its default is `true`
  /// unconditionally, which is correct for `AppMenuButton`'s own internal
  /// tap handler (which does the same input-mode check before calling it),
  /// but calling it externally via the key without that check auto-focused
  /// the sole "Play trailer" entry even on a plain touch tap, showing it
  /// permanently focus-highlighted (2026-09-01 follow-up, real-device
  /// report).
  /// BACKLOG-Y4 phase 4: no longer wraps itself in a [FocusableButton] —
  /// the row's [FocusableActionBar] owns focus/D-pad chaining now, this
  /// just needs to be a plain widget its `builder` can return.
  Future<void> _cancelOwnRequest() async {
    final request = _ownRequest;
    if (request == null) return;
    final cancelled = await showSeerrRequestCancelSheet(context, request);
    if (!cancelled || !mounted) return;
    setState(() {
      _ownRequest = null;
      _approvalStatus = null;
      _requestedByName = null;
      _requestedAt = null;
    });
    // Seerr's own status for the title changed too (e.g. back to requestable).
    unawaited(_loadDetail());
  }

  Widget _buildOverflowMenuButton({
    required List<_RowAction> actions,
    bool showFocus = false,
    double actionSize = 48.0,
    double scale = 1.0,
  }) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // The same expanding button as the rest of the row, so ⋮ fills on focus too (TV
        // feedback, 2026-11-07: it was a plain tonal circle with no focus look).
        _iconActionButtonVisual(
          icon: Symbols.more_vert_rounded,
          tooltip: t.tooltips.moreOptions,
          onPressed: () =>
              _overflowMenuKey.currentState?.showButtonMenu(focusFirstItem: InputModeTracker.isKeyboardMode(context)),
          filled: false,
          showFocus: showFocus,
          actionSize: actionSize,
          scale: scale,
        ),
        AppMenuButton<int>(
          key: _overflowMenuKey,
          sheetTitle: widget.item.title,
          onSelected: (index) => actions[index].onPressed?.call(),
          entriesBuilder: (context) => [
            for (var i = 0; i < actions.length; i++)
              AppMenuItem(
                value: i,
                label: actions[i].tooltip,
                icon: actions[i].icon,
                enabled: actions[i].onPressed != null,
              ),
          ],
          child: const SizedBox.shrink(),
        ),
      ],
    );
  }

  /// Mirrors the native library detail screen's hero: the image starts at
  /// the very top of the screen (no app bar above it — the back button
  /// floats over it instead, see [build]) and fades into the scaffold
  /// background at the bottom rather than cutting off sharply.
  ///
  /// Title/tagline/year-runtime-status overlay the bottom of the image
  /// (within the gradient's solid-ish zone) instead of sitting in a
  /// separate block below — with the bigger hero height this page now
  /// uses, a separate block read as "pushed to the bottom of the page"
  /// (#29 follow-up).
  ///
  /// Non-TV only — see [_buildTvDetailScreen] for TV's own, structurally
  /// different treatment (a real spotlight hero + rail, not a scrolling
  /// page with an overlaid image).
  Widget _buildHero(
    ThemeData theme,
    String backdropPath,
    double headerHeight, {
    required DiscoverMediaItem item,
    required SeerrMediaDetail? detail,
    Widget? footer,
  }) {
    return SizedBox(
      height: headerHeight,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          TmdbImage(
            url: '$_tmdbBackdropBase$backdropPath',
            decodeWidth: MediaQuery.sizeOf(context).width,
            fit: BoxFit.cover,
            placeholder: (context, url) => ColoredBox(color: theme.colorScheme.surfaceContainerHighest),
            errorWidget: (context, url, error) => ColoredBox(color: theme.colorScheme.surfaceContainerHighest),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, theme.scaffoldBackgroundColor],
                stops: const [0.5, 1.0],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                // Centred, like Library's phone hero (Feature 53 test feedback,
                // 2026-10-19); desktop's left-aligned hero is separate.
                child: Column(
                  crossAxisAlignment: .center,
                  mainAxisSize: .min,
                  children: [
                    // BACKLOG-Y3/Y4: same size fix as the no-backdrop
                    // fallback above, via the shared DetailTitleText — this
                    // was the more commonly-hit path (most Discovery titles
                    // have a backdrop), so the size gap from Library's hero
                    // title was the main contributor to the reported bug.
                    // Deliberately not forcing white text + shadow the way
                    // media_detail_screen.dart's raw-hero-overlay title
                    // does: this hero's gradient already fades fully to
                    // theme.scaffoldBackgroundColor by the text's position
                    // (stops: [0.5, 1.0]) rather than staying over visible
                    // backdrop pixels, so forcing white risked a new
                    // low-contrast bug in Light theme instead of fixing one.
                    DetailTitleText(item.title, textAlign: TextAlign.center, alignment: Alignment.center),
                    // No tagline: Library's hero has none (UI-03).
                    if (footer != null) ...[const SizedBox(height: 12), footer],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The one section-title style every header on this screen shares — Cast,
  /// "More Like This" (via GenericHubRow's own matching default), Studio,
  /// Overview, Friends Activity, scrob Ratings, and Comments. Extracted
  /// (2026-09-19) after a real mobile screenshot report showed
  /// Friends/Ratings/Comments still silently using each widget's own
  /// smaller default instead of this, reading as cramped/under-padded next
  /// to Cast and More Like This right above them despite being on the same
  /// screen.
  ///
  /// Matches media_detail_screen.dart's own sectionTitleStyle exactly
  /// (unconditional bold, TV size 28) — a second real mobile screenshot
  /// report the same day found the first cut of this still read as
  /// visibly lighter-weight than Library's headers side-by-side, because it
  /// only bolded on TV. There is no reason for this screen's own weight
  /// convention to differ from Library's; matching it outright avoids
  /// re-derivating a "close enough" version that then needs a third pass.
  TextStyle? _sectionTitleStyle(BuildContext context) {
    final isTv = PlatformDetector.isTV();
    return Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold, fontSize: isTv ? 28 : null);
  }
}
