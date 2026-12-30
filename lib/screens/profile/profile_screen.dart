import 'dart:async';

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show KeyDownEvent, KeyEvent, KeyRepeatEvent, LogicalKeyboardKey;
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../focus/locked_focus_row_controller.dart';
import '../../focus/focusable_action_bar.dart';
import '../../focus/input_mode_tracker.dart';
import '../../focus/key_event_utils.dart';
import '../../navigation/main_screen_scope.dart';
import '../../navigation/profile_navigation_scope.dart';
import '../../profiles/active_profile_provider.dart';
import '../../i18n/strings.g.dart';
import '../../media/discover_media_item.dart';
import '../../models/scrob/scrob_profile.dart';
import '../../models/scrob/scrob_profile_stats.dart';
import '../../providers/scrob_profile_provider.dart';
import '../../theme/mono_tokens.dart';
import '../../utils/formatters.dart';
import '../../providers/multi_server_provider.dart';
import '../../utils/library_copies.dart';
import '../../widgets/comment_card.dart';
import '../../widgets/friend_comment_sheet.dart';
import '../../utils/media_navigation_helper.dart';
import '../discovery/request_detail_screen.dart';
import '../../widgets/app_icon.dart';
import '../../media/media_item.dart';
import '../../widgets/tv_spotlight_background.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/focusable_tab_chip.dart';
import 'insight_charts.dart';
import 'profile_detail_screen.dart';
import '../../media/media_hub.dart';
import '../../widgets/hub_row_list.dart';
import '../../widgets/focus_builders.dart';
import '../../widgets/loading_indicator_box.dart';
import 'package:scrunchee/widgets/tmdb_image.dart';
import '../../widgets/swipe_tab_switcher.dart';
import '../../providers/scrob_pictures_provider.dart';
import '../../navigation/tab_navigator.dart';

/// TMDB's own image CDN — matches the small-thumbnail size search's own
/// People/Discover rows use ([_tmdbPosterThumbBase] in search_screen.dart).
const _tmdbCommentPosterBase = 'https://image.tmdb.org/t/p/w185';

/// A Plex-style bio/stats/activity page for one scrob account — the
/// signed-in profile's own, or any followed friend's (BACKLOG-X2). Same
/// screen either way: scrob's `GET /profile/{id}` already gates what's
/// visible server-side (public / friends-only-and-mutual / owner-only), so
/// this just renders whatever comes back rather than branching on "is this
/// me."
///
/// [initialDisplayName]/[initialAvatarUrl] paint immediately from whatever
/// opened this screen (a friend row, a comment author) — same
/// paint-immediately pattern a cast member's landing page uses for its header,
/// no blank screen while the real fetch is in flight.
///
/// Inside a tab (Feature 76), Left from the left edge goes to the sidebar.
class ProfileScreen extends StatefulWidget {
  final int userId;
  final String? initialDisplayName;
  final String? initialAvatarUrl;

  /// Your own profile, opened from Social: the title bar links to My profile.
  final bool showMyProfileLink;

  const ProfileScreen({
    super.key,
    required this.userId,
    this.initialDisplayName,
    this.initialAvatarUrl,
    this.showMyProfileLink = false,
  });

  @override
  State<ProfileScreen> createState() => ProfileScreenState();
}

class ProfileScreenState extends State<ProfileScreen> {
  ScrobProfileEntry? _entry;
  bool _loading = true;

  /// Which of the profile's titles a server has, found once when the page
  /// loads so each card already points at its library page or Discovery's.
  LibraryCopyIndex _libraryCopies = const {};

  /// Feature 55 / BACKLOG-AA12: Activity (titles and comments) or Insights
  /// (charts), as two chips under the stats row.
  bool _showInsights = false;
  final _activityChipNode = FocusNode(debugLabel: 'profile_tab_activity');
  final _insightsChipNode = FocusNode(debugLabel: 'profile_tab_insights');

  // 2026-09-12 feedback ("d pad navigation on discovery, scrob profile and
  // comment settings are hard to use") — this screen had zero explicit
  // D-pad wiring at all: every DiscoveryHubSection rail and comment row
  // relied purely on Flutter's default focus traversal, which can't reach
  // rows whose cards haven't been scrolled into view yet (same reasoning
  // discover_kind_screen.dart's own rowNav() exists for). Wired the same
  // way: each section (rails + the comments list) exposes focusFirst() via
  // a GlobalKey, and rowFocusers (built fresh every build from whichever
  // sections are actually present) chains them all UP/DOWN. BACKLOG-Y2
  // (2026-09-13): the comments list itself moved from a per-row FocusNode
  // chain onto LockedFocusRowController's vertical axis, same engine the
  // rails already use — see _ProfileCommentsSection below.
  final _hubRowListKey = GlobalKey<HubRowListState>();
  final _commentsKey = GlobalKey<_ProfileCommentsSectionState>();
  final _actionsKey = GlobalKey<FocusableActionBarState>();

  @override
  void dispose() {
    _activityChipNode.dispose();
    _scrollController.dispose();
    _insightsBodyNode.dispose();
    _insightsChipNode.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _activityChipNode.addListener(_scrollToTopOnPills);
    _insightsChipNode.addListener(_scrollToTopOnPills);
    _load();
  }

  /// Left from the left edge, when the page is inside a tab (Feature 76).
  VoidCallback? get _toSidebar =>
      isInsideTab(context) ? () => MainScreenFocusScope.of(context, listen: false)?.focusSidebar() : null;

  /// Back on the pills, the page scrolls to the top so the picture and bio show again (TV
  /// feedback, 2026-11-07: Up from the rows reached the pills but left the header scrolled away).
  void _scrollToTopOnPills() {
    if (!(_activityChipNode.hasFocus || _insightsChipNode.hasFocus)) return;
    if (!_scrollController.hasClients || _scrollController.offset <= 0) return;
    _scrollController.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
  }

  Future<void> _load() async {
    final provider = context.read<ScrobProfileProvider>();
    final entry = await provider.profileFor(widget.userId);
    if (!mounted) return;
    final copies = await indexLibraryCopies(context.read<MultiServerProvider?>(), _titlesOf(entry.profile));
    if (!mounted) return;
    setState(() {
      _entry = entry;
      _libraryCopies = copies;
      _loading = false;
    });
  }

  DiscoverMediaItem _entryItem(ScrobProfileMediaEntry e, {required bool show}) => DiscoverMediaItem(
    tmdbId: show ? e.openTmdbId : e.tmdbId,
    title: e.displayTitle,
    posterPath: e.posterPath,
    backdropPath: e.backdropPath,
    mediaType: show ? DiscoverMediaKind.tv : DiscoverMediaKind.movie,
    source: DiscoverSource.scrobProfile,
  );

  /// TV and desktop, Activity: the backdrop of the most recently watched title, as Home, Discovery
  /// and Library show one behind their rows (TV feedback, 2026-11-07; desktop too, phones keep the
  /// plain page, user 2026-11-07). Null when nothing was watched.
  MediaItem? _backgroundItem(ScrobProfile profile) {
    final movie = profile.recentlyWatchedMovies.firstOrNull;
    final show = profile.recentlyWatchedShows.firstOrNull;
    final showIsNewer =
        show != null && (movie == null || (show.watchedAt ?? DateTime(0)).isAfter(movie.watchedAt ?? DateTime(0)));
    final entry = showIsNewer ? show : movie;
    if (entry == null) return null;
    return _entryItem(entry, show: showIsNewer).toMediaItem();
  }

  DiscoverMediaItem _commentItem(ScrobProfileComment comment) {
    final isShow = comment.mediaType == 'series' || comment.mediaType == 'season' || comment.mediaType == 'episode';
    return DiscoverMediaItem(
      tmdbId: comment.tmdbId,
      title: comment.title ?? '',
      posterPath: comment.posterPath,
      mediaType: isShow ? DiscoverMediaKind.tv : DiscoverMediaKind.movie,
      source: DiscoverSource.scrobProfile,
    );
  }

  List<DiscoverMediaItem> _titlesOf(ScrobProfile? profile) => profile == null
      ? const []
      : [
          for (final e in [...profile.recentlyWatchedMovies, ...profile.topRatedMovies]) _entryItem(e, show: false),
          for (final e in [...profile.recentlyWatchedShows, ...profile.topRatedShows]) _entryItem(e, show: true),
          for (final c in profile.recentComments) _commentItem(c),
        ];

  /// A comment opens in full (a sheet on phones, a popup on TV and desktop);
  /// "Open title" from there goes to the library page or Discovery's.
  void _openComment(ScrobProfileComment comment) {
    final profile = _entry?.profile;
    final item = _commentItem(comment);
    final copy = _libraryCopies.copyOf(item);
    unawaited(
      showFriendCommentSheet(
        context,
        author: profile?.displayName ?? widget.initialDisplayName ?? '',
        avatarUrl: scrobAvatarUrl(context, widget.userId, profile?.avatarUrl ?? widget.initialAvatarUrl, listen: false),
        title: comment.title ?? '',
        content: comment.content,
        createdAt: comment.createdAt,
        rating: comment.userRating,
        onOpenTitle: () {
          if (copy != null) {
            unawaited(navigateToMediaItemDetails(context, copy));
          } else {
            Navigator.push(context, MaterialPageRoute(builder: (_) => RequestDetailScreen(item: item)));
          }
        },
      ),
    );
  }

  void _openMyProfile() {
    final active = context.read<ActiveProfileProvider?>()?.active;
    if (active == null) return;
    unawaited(
      (profileNavigationRegistry.navigator ?? Navigator.of(context)).push(
        MaterialPageRoute(builder: (_) => ProfileDetailScreen(profile: active, showSocialLink: false)),
      ),
    );
  }

  VoidCallback? get _upFromPills =>
      widget.showMyProfileLink ? () => _actionsKey.currentState?.requestFocusOnFirst() : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entry = _entry;
    final profile = entry?.profile;

    // Back leaves the page from anywhere on it (pills, Insights, rows), as FocusedScrollScaffold
    // pages do; nothing below handles it on its own.
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) => handleBackKeyNavigation(context, event),
      child: _withTvBackground(
        profile,
        Scaffold(
          backgroundColor: _showsTvBackground(profile) ? Colors.transparent : null,
          appBar: AppBar(
            backgroundColor: _showsTvBackground(profile) ? Colors.transparent : null,
            title: Text(profile?.displayName ?? widget.initialDisplayName ?? ''),
            actions: [
              if (widget.showMyProfileLink)
                FocusableActionBar(
                  key: _actionsKey,
                  onNavigateLeft: _toSidebar,
                  onNavigateDown: (_showInsights ? _insightsChipNode : _activityChipNode).requestFocus,
                  actions: [
                    FocusableAction(
                      icon: Symbols.manage_accounts_rounded,
                      tooltip: t.profiles.myProfile,
                      onPressed: _openMyProfile,
                    ),
                  ],
                ),
            ],
          ),
          body: _loading
              ? const Center(child: LoadingIndicatorBox())
              : profile == null
              ? _buildUnavailable(theme)
              // Phones: swipe sideways between Activity and Insights.
              : SwipeTabSwitcher(
                  onPrevious: _showInsights ? () => setState(() => _showInsights = false) : null,
                  onNext: _showInsights ? null : () => setState(() => _showInsights = true),
                  child: _buildProfile(theme, profile, entry!.stats),
                ),
        ),
      ),
    );
  }

  bool _showsTvBackground(ScrobProfile? profile) =>
      (PlatformDetector.isTV() || PlatformDetector.isDesktopOS()) &&
      !_showInsights &&
      profile != null &&
      _backgroundItem(profile) != null;

  Widget _withTvBackground(ScrobProfile? profile, Widget page) {
    if (profile == null || !_showsTvBackground(profile)) return page;
    return Stack(
      // The backdrop reaches under the sidebar on a page inside a tab (Feature 76).
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        Positioned.fill(child: TvSpotlightBackground(item: _backgroundItem(profile), client: null, showInfo: false)),
        page,
      ],
    );
  }

  Widget _buildUnavailable(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: .min,
          children: [
            const AppIcon(Symbols.lock_rounded, fill: 1, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            Text(t.scrobProfile.private, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  Widget _buildProfile(ThemeData theme, ScrobProfile profile, ScrobProfileStats? stats) {
    // BACKLOG-AA54: the four title rows are shared hubs in one `HubRowList`,
    // like every other row on every device. Tapping a title opens its
    // Discovery detail page through the rail's own discover-item routing.
    // A title a server has opens its library page, one it doesn't the
    // Discovery page — decided here, when the rows are built.
    MediaHub hub(String id, String title, String type, List<DiscoverMediaItem> items) => MediaHub(
      id: id,
      title: title,
      type: type,
      items: [for (final item in items) _libraryCopies.copyOf(item) ?? item.toMediaItem()],
    );
    final hubs = <MediaHub>[
      if (profile.recentlyWatchedMovies.isNotEmpty)
        hub('profile-recent-movies', t.scrobProfile.recentlyWatchedMovies, 'movie', [
          for (final e in profile.recentlyWatchedMovies) _entryItem(e, show: false),
        ]),
      if (profile.recentlyWatchedShows.isNotEmpty)
        hub('profile-recent-shows', t.scrobProfile.recentlyWatchedShows, 'show', [
          for (final e in profile.recentlyWatchedShows) _entryItem(e, show: true),
        ]),
      if (profile.topRatedMovies.isNotEmpty)
        hub('profile-top-movies', t.scrobProfile.topRatedMovies, 'movie', [
          for (final e in profile.topRatedMovies) _entryItem(e, show: false),
        ]),
      if (profile.topRatedShows.isNotEmpty)
        hub('profile-top-shows', t.scrobProfile.topRatedShows, 'show', [
          for (final e in profile.topRatedShows) _entryItem(e, show: true),
        ]),
    ];
    const iconByHub = {
      'profile-recent-movies': Symbols.movie_rounded,
      'profile-recent-shows': Symbols.tv_rounded,
      'profile-top-movies': Symbols.star_rounded,
      'profile-top-shows': Symbols.star_rounded,
    };

    // The Activity / Insights pills stay at the top, like
    // Library's and Discovery's, outside the scrolling part: scrolled away they were dropped, and Up
    // from the rows had nowhere to go.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTabChips(hubs.isNotEmpty, profile),
        Expanded(child: _buildScrollingPart(theme, profile, stats, hubs, iconByHub)),
      ],
    );
  }

  Widget _buildScrollingPart(
    ThemeData theme,
    ScrobProfile profile,
    ScrobProfileStats? stats,
    List<MediaHub> hubs,
    Map<String, IconData> iconByHub,
  ) {
    return CustomScrollView(
      controller: _scrollController,
      slivers: [
        SliverToBoxAdapter(child: _buildHeader(theme, profile)),
        SliverToBoxAdapter(child: _buildStatsRow(theme, profile)),
        if (_showInsights)
          // With a remote, Down from the pills lands here and Up/Down scroll the charts.
          SliverToBoxAdapter(
            child: Focus(
              focusNode: _insightsBodyNode,
              onKeyEvent: _handleInsightsKey,
              child: _buildInsights(theme, stats),
            ),
          )
        else ...[
          if (hubs.isNotEmpty)
            SliverToBoxAdapter(
              child: HubRowList(
                key: _hubRowListKey,
                hubs: hubs,
                // Rows sit flush, like Home's, and are Home's size on TV.
                rowGap: 0,
                tvCardScale: 0.625,
                iconForHub: (hub, _) => iconByHub[hub.id] ?? Symbols.movie_rounded,
                // Up from the first row goes back to the pills.
                onNavigateUp: _activityChipNode.requestFocus,
                onNavigateToSidebar: _toSidebar,
              ),
            ),
          if (profile.recentComments.isNotEmpty)
            SliverToBoxAdapter(
              // Up from the first comment goes back to wherever the rows were.
              child: _ProfileCommentsSection(
                key: _commentsKey,
                comments: profile.recentComments,
                onOpenComment: _openComment,
                onNavigateUp: hubs.isEmpty ? null : () => _hubRowListKey.currentState?.requestFocus(),
              ),
            ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }

  bool _initialFocusDone = false;

  /// With a remote or keyboard, start on the selected pill so the first press moves from there
  /// (with nothing focused, the first press only woke focus up).
  void _focusPillsOnce() {
    if (_initialFocusDone) return;
    _initialFocusDone = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !InputModeTracker.isKeyboardMode(context)) return;
      (_showInsights ? _insightsChipNode : _activityChipNode).requestFocus();
    });
  }

  final _scrollController = ScrollController();
  final _insightsBodyNode = FocusNode(debugLabel: 'profile_insights_body');

  KeyEventResult _handleInsightsKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final position = _scrollController.position;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _scrollController.animateTo(
        (position.pixels + 240).clamp(0.0, position.maxScrollExtent),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (position.pixels <= 0) {
        _insightsChipNode.requestFocus();
      } else {
        _scrollController.animateTo(
          (position.pixels - 240).clamp(0.0, position.maxScrollExtent),
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _buildTabChips(bool hasRows, ScrobProfile profile) {
    _focusPillsOnce();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FocusableTabChip(
              label: t.scrobProfile.tabActivity,
              isSelected: !_showInsights,
              focusNode: _activityChipNode,
              onSelect: () => setState(() => _showInsights = false),
              onNavigateLeft: _toSidebar,
              onNavigateUp: _upFromPills,
              // Moving onto a tab chooses it, as on Library, Discovery and Search.
              onNavigateRight: () {
                _insightsChipNode.requestFocus();
                setState(() => _showInsights = true);
              },
              onNavigateDown: hasRows ? () => _hubRowListKey.currentState?.requestFocus() : null,
            ),
          ),
          FocusableTabChip(
            label: t.scrobProfile.tabInsights,
            isSelected: _showInsights,
            focusNode: _insightsChipNode,
            onSelect: () => setState(() => _showInsights = true),
            onNavigateUp: _upFromPills,
            onNavigateLeft: () {
              _activityChipNode.requestFocus();
              setState(() => _showInsights = false);
            },
            onNavigateDown: _showInsights
                ? _insightsBodyNode.requestFocus
                : (hasRows ? () => _hubRowListKey.currentState?.requestFocus() : null),
          ),
        ],
      ),
    );
  }

  /// Charts only, read-only: watch time split, activity over time, average
  /// per weekday, ratings given and the genre breakdowns.
  Widget _buildInsights(ThemeData theme, ScrobProfileStats? stats) {
    if (stats == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(child: Text(t.scrobProfile.insightsEmpty)),
      );
    }
    final hasWatchTime = stats.movieWatchMinutes > 0 || stats.showWatchMinutes > 0;
    final hasActivity = stats.watchActivity.any((p) => p.movies + p.episodes > 0);
    final hasWeekday = stats.weekdayActivity.any((p) => p.avg > 0);
    final hasRatings = stats.ratingDistribution.any((b) => b.count > 0);
    final hasGenres = stats.topMovieGenres.isNotEmpty || stats.topShowGenres.isNotEmpty;
    if (!hasWatchTime && !hasActivity && !hasWeekday && !hasRatings && !hasGenres) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(child: Text(t.scrobProfile.insightsEmpty)),
      );
    }

    Widget section(String title, Widget chart) => Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          chart,
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          if (hasWatchTime)
            section(
              t.scrobProfile.watchTimeTitle,
              _WatchTimeChart(movieMinutes: stats.movieWatchMinutes, showMinutes: stats.showWatchMinutes),
            ),
          if (hasActivity)
            section(t.scrobProfile.insightActivityTitle, WatchActivityChart(points: stats.watchActivity)),
          if (hasWeekday) section(t.scrobProfile.insightWeekdayTitle, WeekdayChart(points: stats.weekdayActivity)),
          if (hasRatings)
            section(
              t.scrobProfile.insightRatingsTitle,
              Column(
                crossAxisAlignment: .start,
                children: [
                  RatingDistributionChart(
                    buckets: stats.ratingDistribution,
                    movies: stats.ratingDistributionMovies,
                    shows: stats.ratingDistributionShows,
                  ),
                  if (stats.avgMovieRating != null)
                    Text(
                      t.scrobProfile.insightAvgMovie(rating: formatRating(stats.avgMovieRating!)),
                      style: theme.textTheme.bodySmall,
                    ),
                  if (stats.avgShowRating != null)
                    Text(
                      t.scrobProfile.insightAvgShow(rating: formatRating(stats.avgShowRating!)),
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
            ),
          if (stats.topMovieGenres.isNotEmpty)
            section(
              t.scrobProfile.genreBreakdownMovies,
              HorizontalBarList(items: stats.topMovieGenres, color: InsightColors.movies),
            ),
          if (stats.topShowGenres.isNotEmpty)
            section(
              t.scrobProfile.genreBreakdownShows,
              HorizontalBarList(items: stats.topShowGenres, color: InsightColors.shows),
            ),
        ],
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, ScrobProfile profile) {
    final avatarUrl = scrobAvatarUrl(context, widget.userId, profile.avatarUrl ?? widget.initialAvatarUrl);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        crossAxisAlignment: .start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(50),
            child: avatarUrl != null
                ? TmdbImage(
                    url: avatarUrl,
                    width: 84,
                    height: 84,
                    fit: BoxFit.cover,
                    placeholder: (context, url) =>
                        Container(width: 84, height: 84, color: theme.colorScheme.surfaceContainerHighest),
                    errorWidget: (context, url, error) =>
                        Container(width: 84, height: 84, color: theme.colorScheme.surfaceContainerHighest),
                  )
                : Container(
                    width: 84,
                    height: 84,
                    color: theme.colorScheme.surfaceContainerHighest,
                    child: const AppIcon(Symbols.person_rounded, size: 40),
                  ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: .start,
              children: [
                Text(profile.displayName, style: theme.textTheme.headlineSmall),
                if (profile.bio != null && profile.bio!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(profile.bio!, style: theme.textTheme.bodyMedium),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      t.scrobProfile.followerCount(count: profile.followerCount),
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      t.scrobProfile.followingCount(count: profile.followingCount),
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow(ThemeData theme, ScrobProfile profile) {
    Widget tile(String label, int value) => Expanded(
      child: Column(
        children: [
          Text('$value', style: theme.textTheme.titleLarge),
          Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          tile(t.scrobProfile.statsWatched, profile.totalWatched),
          tile(t.scrobProfile.statsMovies, profile.moviesWatched),
          tile(t.scrobProfile.statsShows, profile.showsWatched),
          tile(t.scrobProfile.statsRated, profile.totalRated),
        ],
      ),
    );
  }
}

/// The "Recent Comments" section — a vertical list, unlike every other
/// section on this screen (the DiscoveryHubSection rails are horizontal
/// rows). BACKLOG-Y2 (2026-09-13): moved off a per-`_CommentRow` `FocusNode`
/// chain (each row wired to its neighbors by `ProfileScreenState` itself)
/// onto `LockedFocusRowController`'s vertical axis — one row-level `Focus`
/// widget owns all the arrow keys, same "locked" robustness the horizontal
/// rails get from the same controller, just Up/Down-for-index instead of
/// Left/Right. Public `focusFirst()` matches every other section's own
/// GlobalKey convention on this screen.
class _ProfileCommentsSection extends StatefulWidget {
  final List<ScrobProfileComment> comments;
  final void Function(ScrobProfileComment comment) onOpenComment;
  final VoidCallback? onNavigateUp;

  const _ProfileCommentsSection({super.key, required this.comments, required this.onOpenComment, this.onNavigateUp});

  @override
  State<_ProfileCommentsSection> createState() => _ProfileCommentsSectionState();
}

class _ProfileCommentsSectionState extends State<_ProfileCommentsSection> {
  late final LockedFocusRowController _rowController;
  final Map<int, GlobalKey> _itemKeys = {};

  @override
  void initState() {
    super.initState();
    _rowController = LockedFocusRowController(hubKey: 'profile_comments', debugLabel: 'profile_comments');
  }

  @override
  void didUpdateWidget(_ProfileCommentsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.comments.length != oldWidget.comments.length) {
      _rowController.clampToItemCount(widget.comments.length);
      _itemKeys.removeWhere((index, _) => index >= widget.comments.length);
    }
  }

  @override
  void dispose() {
    _rowController.dispose();
    super.dispose();
  }

  GlobalKey _keyFor(int index) => _itemKeys.putIfAbsent(index, () => GlobalKey());

  void _onRowChanged() {
    setState(() {});
    final itemContext = _itemKeys[_rowController.focusedIndex]?.currentContext;
    if (itemContext != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Scrollable.ensureVisible(itemContext, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      });
    }
  }

  void focusFirst() {
    if (widget.comments.isEmpty) return;
    _rowController.requestFocusAt(0, itemCount: widget.comments.length, onChanged: _onRowChanged);
  }

  KeyEventResult _handleKeyEvent(FocusNode _, KeyEvent event) {
    return _rowController.handleKeyEvent(
      event,
      itemCount: widget.comments.length,
      onChanged: _onRowChanged,
      onActivate: () {
        final index = _rowController.focusedIndex;
        if (index < 0 || index >= widget.comments.length) return;
        widget.onOpenComment(widget.comments[index]);
      },
      onNavigateUp: widget.onNavigateUp,
      axis: LockedFocusRowAxis.vertical,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasFocus = _rowController.hasFocusedItem;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Focus(
        focusNode: _rowController.focusNode,
        onKeyEvent: _handleKeyEvent,
        child: Column(
          crossAxisAlignment: .start,
          children: [
            Text(t.scrobProfile.recentComments, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (var i = 0; i < widget.comments.length; i++)
              _CommentRow(
                key: _keyFor(i),
                comment: widget.comments[i],
                isFocused: hasFocus && i == _rowController.focusedIndex,
                onTap: () => widget.onOpenComment(widget.comments[i]),
              ),
          ],
        ),
      ),
    );
  }
}

/// One row in [_ProfileCommentsSection] — poster thumbnail, title + this
/// user's rating (when one exists), and the comment text, on the same
/// faded theme-color card background `_SearchResultCard` in
/// search_screen.dart uses, so a profile's activity reads consistently
/// with search rather than as a plain unstyled list.
class _CommentRow extends StatelessWidget {
  final ScrobProfileComment comment;
  final bool isFocused;
  final VoidCallback onTap;

  const _CommentRow({super.key, required this.comment, required this.isFocused, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = tokens(context).radiusSm;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.primary.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          // BACKLOG-Y2 (2026-09-13): was a per-row FocusableWrapper (its own
          // FocusNode, D-pad UP/DOWN chained externally) — now a plain
          // locked-card wrapper driven by the parent section's own
          // LockedFocusRowController index, same split every other migrated
          // row/rail in this app now has.
          child: FocusBuilders.buildLockedFocusWrapper(
            context: context,
            isFocused: isFocused,
            onTap: onTap,
            borderRadius: radius,
            useFocusGlow: true,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: CommentCard.row(
                CommentView(
                  heading: comment.title ?? '',
                  content: comment.content,
                  ratingLabel: comment.userRating == null ? null : formatRating(comment.userRating!),
                  createdAt: comment.createdAt,
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(radius),
                    child: comment.posterPath != null
                        ? TmdbImage(
                            url: '$_tmdbCommentPosterBase${comment.posterPath}',
                            width: 44,
                            height: 66,
                            fit: BoxFit.cover,
                            placeholder: (context, url) =>
                                Container(width: 44, height: 66, color: theme.colorScheme.surfaceContainerHighest),
                            errorWidget: (context, url, error) =>
                                Container(width: 44, height: 66, color: theme.colorScheme.surfaceContainerHighest),
                          )
                        : Container(
                            width: 44,
                            height: 66,
                            color: theme.colorScheme.surfaceContainerHighest,
                            child: const AppIcon(Symbols.movie_rounded),
                          ),
                  ),
                ),
                // Only the 5 most recent comments show here, so the date says how old they are.
                maxLines: 2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Simple movies-vs-shows watch-time split (BACKLOG-X2's chart ask) — a pie
/// rather than a bar since it's a two-way proportion, not a ranked list.
class _WatchTimeChart extends StatelessWidget {
  final int movieMinutes;
  final int showMinutes;

  const _WatchTimeChart({required this.movieMinutes, required this.showMinutes});

  @override
  Widget build(BuildContext context) {
    final total = movieMinutes + showMinutes;
    if (total <= 0) return const SizedBox.shrink();

    String fmt(int minutes) => t.scrobProfile.watchTimeHoursMinutes(hours: minutes ~/ 60, minutes: minutes % 60);

    return Row(
      children: [
        SizedBox(
          width: 96,
          height: 96,
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 24,
              sections: [
                PieChartSectionData(
                  value: movieMinutes.toDouble(),
                  color: InsightColors.movies,
                  showTitle: false,
                  radius: 20,
                ),
                PieChartSectionData(
                  value: showMinutes.toDouble(),
                  color: InsightColors.shows,
                  showTitle: false,
                  radius: 20,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: .start,
            mainAxisSize: .min,
            children: [
              _LegendRow(color: InsightColors.movies, label: t.scrobProfile.watchTimeMovies, value: fmt(movieMinutes)),
              const SizedBox(height: 4),
              _LegendRow(color: InsightColors.shows, label: t.scrobProfile.watchTimeShows, value: fmt(showMinutes)),
            ],
          ),
        ),
      ],
    );
  }
}

class _LegendRow extends StatelessWidget {
  final Color color;
  final String label;
  final String value;

  const _LegendRow({required this.color, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text('$label · $value', style: theme.textTheme.bodyMedium),
      ],
    );
  }
}
