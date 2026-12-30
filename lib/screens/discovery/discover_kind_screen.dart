import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../focus/input_mode_tracker.dart';
import '../../i18n/strings.g.dart';
import '../../media/discover_media_item.dart';
import '../../media/genre_blurbs.dart';
import '../../media/landing_context.dart';
import '../../media/platform_blurbs.dart';
import '../../media/media_backend.dart';
import '../../media/media_hub.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../media/seerr_curated_catalog.dart';
import '../../media/seerr_media_detail.dart';
import '../../media/studio_or_network.dart';
import '../../navigation/main_screen_scope.dart';
import '../../profiles/active_profile_provider.dart';
import '../../providers/discover_watched_cache.dart';
import '../../providers/scrob_recommendations_provider.dart';
import '../../providers/seerr_provider.dart';
import '../../providers/trakt_recommendations_provider.dart';
import '../../services/seasonal/season_labels.dart';
import '../../services/seasonal/seasonal_content_provider.dart';
import '../../services/seasonal/seasons.dart';
import '../../services/settings_service.dart';
import '../../services/tmdb_client.dart';
import '../../utils/debouncer.dart';
import '../../utils/layout_constants.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/discovery_hero_banner.dart';
import '../../widgets/generic_hub_row.dart';
import '../../widgets/hub_row_list.dart';
import '../../widgets/sidebar_bleed.dart';
import '../../widgets/loading_indicator_box.dart';
import '../../widgets/tv_spotlight_background.dart';
import '../../widgets/genre_tile.dart';
import '../category_browse_screen.dart';
import '../context_landing_screen.dart';
import 'request_detail_screen.dart';

// BACKLOG-AA9 follow-up: same raw-key/hub-id convention as
// request_detail_screen.dart's own TV genre/studio chip hubs — see
// _genreHubItem/_studioHubItem and _handleTvRailActivate below.
const _tvGenreIdRawKey = 'discoverKindGenreId';
const _tvStudioIdRawKey = 'discoverKindStudioId';
const _tvPlatformIdRawKey = 'discoverKindPlatformId';
const _tvGenreHubId = 'discover-kind-tv-genre';
const _tvStudioHubId = 'discover-kind-tv-studio';
const _tvPlatformHubId = 'discover-kind-tv-platform';

/// What a [_KindRow] holds, which decides how each layout draws it.
enum _KindRowType { titles, genres, companies, platforms }

/// One row of Discover Movies/TV, declared once for both layouts (Feature
/// 44 / BACKLOG-AA21, Y40's first screen).
class _KindRow {
  /// Also the TV rail's hub id.
  final String id;
  final String title;

  /// The TV rail's shorter title, when it differs.
  final String? tvTitle;
  final IconData icon;
  final _KindRowType type;

  /// [_KindRowType.titles] rows only.
  final List<DiscoverMediaItem> items;
  final VoidCallback? onViewAll;

  const _KindRow({
    required this.id,
    required this.title,
    this.tvTitle,
    required this.icon,
    required this.type,
    this.items = const [],
    this.onViewAll,
  });
}

/// Shared row content for a Discover Movies/TV section — parameterized by
/// [kind] rather than duplicated, since the two are identical apart from
/// which Seerr endpoints/labels they use.
///
/// Rows: Trakt Recommendations (BACKLOG-U1, first — only when Trakt's
/// connected, its toggle is on, and it resolved anything), scrob
/// Recommendations (BACKLOG-U8, second — same gating shape, a separate
/// signal), Trending, Popular (the same list the Home page row used to
/// show before it switched to Trending), Genres (tile row), Studios/
/// Networks (tile row) — recreating the "Seerr-like" browse experience the
/// user asked for.
///
/// Returns a single sliver (`SliverToBoxAdapter`) rather than owning its
/// own `Scaffold`/app bar — `SeerrDiscoveryScreen` (the single
/// `NavigationTabId.discovery` tab, mirroring how `LibrariesScreen` is the
/// one screen behind `NavigationTabId.libraries`) supplies the shared
/// `Scaffold`/`CustomScrollView`/app bar and picks which section to embed.
class DiscoverKindScreen extends StatefulWidget {
  final DiscoverMediaKind kind;

  /// Focuses whatever should receive focus when the user presses UP from
  /// this screen's first visible row — the Movies/TV/My Requests tab chips
  /// one level up, owned by the parent `SeerrDiscoveryScreen` (#29 follow-up).
  final VoidCallback? onNavigateUpFromContent;

  /// Focuses the left-hand sidebar when the user presses LEFT from the
  /// first column of any row — every other library/browse screen supports
  /// this, Discovery's rows never had it wired (#29 follow-up: "stuck on
  /// discovery unless I go up to the top").
  final VoidCallback? onNavigateToSidebar;

  /// When true, focuses the first row's first item the moment it has
  /// something to focus — set only for the section this screen initially
  /// opens on, by the parent `SeerrDiscoveryScreen` (#29 follow-up).
  final bool autofocusOnLoad;

  const DiscoverKindScreen({
    super.key,
    required this.kind,
    this.onNavigateUpFromContent,
    this.onNavigateToSidebar,
    this.autofocusOnLoad = false,
  });

  @override
  State<DiscoverKindScreen> createState() => DiscoverKindScreenState();
}

class DiscoverKindScreenState extends State<DiscoverKindScreen> {
  bool get _isMovie => widget.kind == DiscoverMediaKind.movie;
  List<SeerrCatalogEntry> get _catalog => _isMovie ? curatedStudios : curatedNetworks;

  List<SeerrGenreTile> _genres = const [];
  Map<int, SeerrCompanyPage> _companyPages = const {};
  // BACKLOG-AA11: studio/network id -> TMDB-sourced body text, filled in
  // after the catalog loads; absent = no usable data, title-only layout.
  final Map<int, String> _companySummaries = {};
  bool _loadingCatalog = true;

  List<StudioOrNetwork> _platforms = const [];
  VoidCallback? _focusFirstRow;

  // BACKLOG-AA9 follow-up (2026-10-10, real Android TV report, two rounds):
  // first attempt was a static hero banner that collided with the Trending
  // row header on scroll; second attempt kept Genre/Studio outside the
  // spotlight rail so the background would "disappear" past them, but the
  // shared `HubRowList` has no way to hand focus down past its last row
  // (every existing caller treats it as the screen's last content), making
  // Genre/Studio unreachable, and embedding the box in the outer page
  // scroll broke the "pinned" background (it shifted on every focus
  // change). Per the user's explicit direction after seeing that fail live:
  // full parity with `library_recommended_tab.dart` instead — see
  // `_buildTvContent`'s own doc comment.
  final _hubRowListKey = GlobalKey<HubRowListState>();
  final ValueNotifier<MediaItem?> _tvSpotlightItem = ValueNotifier(null);
  final Debouncer _tvSpotlightDebouncer = Debouncer(const Duration(milliseconds: 150));

  // Live-measured TV hero height, same technique as Home's own
  // `_tvHeroContentHeight` (discover_screen.dart). 230 is only the
  // pre-measurement fallback (the old fixed estimate).
  double _tvHeroContentHeight = 230.0;

  MediaItem? _tvDefaultSpotlightItem(List<MediaHub> hubs) {
    for (final hub in hubs) {
      if (hub.items.isNotEmpty) return hub.items.first;
    }
    return null;
  }

  MediaItem? _tvEffectiveSpotlightItem(List<MediaHub> hubs) {
    final current = _tvSpotlightItem.value;
    if (current == null) return _tvDefaultSpotlightItem(hubs);
    for (final hub in hubs) {
      // Return the hub's own instance, not the stored one — it may carry
      // a summary (BACKLOG-AA11) that loaded after the item was stored.
      final match = hub.items.firstWhereOrNull((item) => item.globalKey == current.globalKey);
      if (match != null) return match;
    }
    return _tvDefaultSpotlightItem(hubs);
  }

  void _setTvSpotlightItem(MediaItem item) {
    _tvSpotlightDebouncer.run(() {
      if (!mounted) return;
      if (_tvSpotlightItem.value?.globalKey == item.globalKey) return;
      _tvSpotlightItem.value = item;
    });
  }

  /// Tracks the conceptual slot index (0=Trakt Recommended .. 5=Studios,
  /// fixed render order) of whichever row autofocus last landed on.
  /// Checked on every build rather than just once in initState:
  /// trending/popular usually haven't loaded yet on the very first frame
  /// (SeerrProvider's own async refresh, plus this screen's own async
  /// catalog fetch for genres/studios), so a single post-first-frame
  /// attempt almost always found nothing to focus and never got a second
  /// chance (#29 follow-up: focus on arrival "still doesn't seem to"
  /// happen).
  ///
  /// BACKLOG-AA5 (2026-10-10, real Android TV report): a plain `bool`
  /// guard (fire once, on whichever row is non-empty first) isn't enough
  /// — if a later-ranked row's data (e.g. Popular) resolves before an
  /// earlier-ranked one (e.g. Trending), the one-shot guard locked in the
  /// wrong row permanently, since it only re-checked "has anything fired
  /// yet," not "is this still the earliest-ranked candidate." Tracking
  /// the actual slot index lets a later build re-focus when a strictly
  /// earlier-ranked slot newly becomes available.
  int? _autoFocusedSlot;

  /// Called externally (`SeerrDiscoveryScreen._focusContent`) so DOWN from
  /// the tab chips lands directly on this screen's first visible row,
  /// instead of relying on default focus traversal — which previously
  /// walked through the remaining chips first since chips sit earlier in
  /// traversal order than any row below them (#29 follow-up).
  void focusFirst() => _focusFirstRow?.call();

  /// Discovery's refresh (AA33): re-fetches the genre/studio/network catalog
  /// and the watch-provider tiles; the trending/popular rows come from
  /// `SeerrProvider.refresh()`, which the caller runs.
  Future<void> reload() async {
    context.read<SeerrProvider>().clearDiscoverCatalogCache();
    await Future.wait([_loadCatalog(), _loadPlatforms()]);
  }

  /// Seerr couldn't be reached (UI-31): Trending shows empty with a retry
  /// card, under its own id, so its row and focus carry over once it loads.
  static const _failedRowId = 'trending';

  HubRowTrailing? _trailingForHub(MediaHub hub) =>
      hub.id == _failedRowId && hub.items.isEmpty ? HubRowTrailing.error : null;

  /// Retry on the failed row: sign in again or reload the lists, and the
  /// genre, studio and platform rows with them.
  Future<void> _retrySeerr() async {
    final seerr = context.read<SeerrProvider>();
    await Future.wait([seerr.retry(), reload()]);
  }

  @override
  void initState() {
    super.initState();
    context.read<SeasonalContentProvider?>()?.ensureFresh();
    _loadCatalog();
    _loadPlatforms();
  }

  @override
  void dispose() {
    _tvSpotlightDebouncer.dispose();
    _tvSpotlightItem.dispose();
    super.dispose();
  }

  /// Cached in `SeerrProvider` per kind — repeat visits to a kind already
  /// fetched this session resolve instantly instead of re-showing the
  /// loading spinner on every Movies/TV pill switch (#29 follow-up).
  Future<void> _loadCatalog() async {
    final seerr = context.read<SeerrProvider>();
    final (genres, pages) = await seerr.fetchDiscoverCatalog(widget.kind, _catalog);
    if (!mounted) return;
    setState(() {
      _genres = genres;
      _companyPages = pages;
      _loadingCatalog = false;
    });
    unawaited(_loadCompanySummaries());
  }

  Future<void> _loadCompanySummaries() async {
    final client = TmdbClient.current();
    if (client == null) return;
    final kind = widget.kind;
    final results = await Future.wait([
      for (final entry in _catalog)
        client.fetchCompanySummary(id: entry.id, isNetwork: !_isMovie).then((s) => MapEntry(entry.id, s)),
    ]);
    if (!mounted || kind != widget.kind) return;
    setState(() {
      for (final r in results) {
        if (r.value != null) _companySummaries[r.key] = r.value!;
      }
    });
  }

  Future<void> _loadPlatforms() async {
    final seerr = context.read<SeerrProvider>();
    final kind = widget.kind;
    final platforms = await seerr.fetchWatchProviders(kind);
    if (!mounted || kind != widget.kind) return;
    setState(() => _platforms = platforms.take(24).toList());
  }

  /// Feature 44: genre / studio / network / platform tiles open the
  /// landing page for this tab's kind.
  void _openLanding(LandingContext landing) => unawaited(ContextLandingScreen.open(context, landing));

  Future<void> _openPlatform(StudioOrNetwork platform) async => _openLanding(
    CatalogLanding(
      title: platform.name,
      kind: widget.kind,
      watchProviderId: platform.tmdbCompanyId,
      logoPath: platform.logoPath,
    ),
  );

  void _openItem(DiscoverMediaItem item) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => RequestDetailScreen(item: item)));
  }

  void _openCategory(
    String title,
    List<DiscoverMediaItem> initialItems,
    Future<List<DiscoverMediaItem>> Function(int)? fetchPage,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CategoryBrowseScreen(
          title: title,
          source: DiscoveryCategorySource(initialItems: initialItems, fetchPage: fetchPage),
        ),
      ),
    );
  }

  Future<void> _openGenre(SeerrGenreTile genre) async =>
      _openLanding(CatalogLanding(title: genre.name, kind: widget.kind, genreId: genre.id));

  void _openCompany(SeerrCatalogEntry entry, SeerrCompanyPage page) => _openLanding(
    CatalogLanding(
      title: page.company.name,
      kind: widget.kind,
      studioId: _isMovie ? entry.id : null,
      networkId: _isMovie ? null : entry.id,
      logoPath: page.company.logoPath,
    ),
  );

  /// Feature 48 / BACKLOG-AA31: the first active season's titles of this
  /// tab's kind, as the "`<Season>` movies/shows" rail at the top — Home's
  /// to-request titles, through the same Discovery filtering as Trending.
  /// Null while Seasonal rows is off, no season is on, or nothing's left.
  ({Season season, List<DiscoverMediaItem> items})? _seasonalRail(
    SeerrProvider seerr,
    DiscoverWatchedCache watchedCache,
  ) {
    final provider = context.watch<SeasonalContentProvider?>();
    if (provider == null || !seasonalRowsOn()) return null;
    for (final titles in provider.titles) {
      final items = filterWatchedDiscoverItems(
        seerr.prepareForDiscovery(titles.toRequest.where((i) => i.mediaType == widget.kind).toList()),
        watchedCache,
      );
      if (items.isNotEmpty) return (season: titles.season, items: items);
    }
    return null;
  }

  String _seasonalTitle(Season season) =>
      _isMovie ? t.seasons.movies(season: season.label) : t.seasons.shows(season: season.label);

  /// Fixed render order of every row this screen can show; a row's index
  /// here is its autofocus "slot" (see [_autoFocusedSlot]).
  static const _rowOrder = [
    'seasonal',
    'trakt',
    'scrob',
    'trending',
    'popular',
    _tvGenreHubId,
    _tvStudioHubId,
    _tvPlatformHubId,
  ];

  /// The ids of the rows the last build showed, in order — the same list on
  /// TV and phone/desktop by construction (tests assert it).
  @visibleForTesting
  List<String> lastBuiltRowIds = const [];

  /// Feature 44 / BACKLOG-AA21 (Y40's first screen): every row this screen
  /// shows, in order, declared ONCE — the TV rail ([_buildTvContent]) and
  /// the phone/desktop column ([build]) are both built from this list, so a
  /// row can't reach one layout and miss the other (AA2's Streaming
  /// Platforms row did exactly that on +290). Empty rows are left out.
  List<_KindRow> _buildRows(SeerrProvider seerr, DiscoverWatchedCache watchedCache) {
    final traktRec = context.watch<TraktRecommendationsProvider>();
    final scrobRec = context.watch<ScrobRecommendationsProvider>();
    // BACKLOG-U1: first row in each tab, ahead of Trending — same resolved
    // data the Home row uses, just split by kind instead of combined.
    final traktRecommended = traktRec.isAvailable
        ? filterWatchedDiscoverItems(seerr.prepareForDiscovery(_isMovie ? traktRec.movies : traktRec.tv), watchedCache)
        : const <DiscoverMediaItem>[];
    // BACKLOG-U8: second row, right after Trakt's — same split-by-kind
    // shape, a separate (not merged) signal.
    final scrobRecommended = scrobRec.isAvailable
        ? filterWatchedDiscoverItems(seerr.prepareForDiscovery(_isMovie ? scrobRec.movies : scrobRec.tv), watchedCache)
        : const <DiscoverMediaItem>[];
    final trending = filterWatchedDiscoverItems(
      seerr.prepareForDiscovery(_isMovie ? seerr.trendingMovies : seerr.trendingTv),
      watchedCache,
    );
    final popular = filterWatchedDiscoverItems(
      seerr.prepareForDiscovery(_isMovie ? seerr.discoverMovies : seerr.discoverTv),
      watchedCache,
    );
    final seasonal = _seasonalRail(seerr, watchedCache);
    final popularTitle = _isMovie ? t.seerr.popularMovies : t.seerr.popularTv;
    final kindIcon = _isMovie ? Symbols.movie_rounded : Symbols.tv_rounded;

    return [
      if (seasonal case (:final season, :final items))
        _KindRow(
          id: 'seasonal',
          title: _seasonalTitle(season),
          icon: Symbols.celebration_rounded,
          type: _KindRowType.titles,
          items: items,
          onViewAll: () => _openCategory(_seasonalTitle(season), items, null),
        ),
      if (traktRecommended.isNotEmpty)
        _KindRow(
          id: 'trakt',
          title: t.trakt.recommendationsRowTitle(name: context.read<ActiveProfileProvider>().active?.displayName ?? ''),
          tvTitle: t.discoveryHero.recommended,
          icon: Symbols.recommend_rounded,
          type: _KindRowType.titles,
          items: traktRecommended,
        ),
      if (scrobRecommended.isNotEmpty)
        _KindRow(
          id: 'scrob',
          // The same name everywhere ("Picked for you"), TV included: as "Recommended" on TV it
          // looked missing next to Home's row.
          title: t.trakt.scrobRecommendationsRowTitle,
          icon: Symbols.recommend_rounded,
          type: _KindRowType.titles,
          items: scrobRecommended,
        ),
      // UI-31: Seerr couldn't be reached and there's nothing to show - the
      // same empty Trending row with a retry card as on Home.
      if (trending.isEmpty && popular.isEmpty && seerr.errorMessage != null)
        _KindRow(
          id: _failedRowId,
          title: t.seerr.trending,
          icon: Symbols.trending_up_rounded,
          type: _KindRowType.titles,
          items: const [],
        ),
      if (trending.isNotEmpty)
        _KindRow(
          id: 'trending',
          title: t.seerr.trending,
          icon: Symbols.trending_up_rounded,
          type: _KindRowType.titles,
          items: trending,
          onViewAll: () => _openCategory(t.seerr.trending, trending, (page) async {
            final next = await seerr.fetchTrendingPage(page);
            return next.where((i) => i.mediaType == widget.kind).toList();
          }),
        ),
      if (popular.isNotEmpty)
        _KindRow(
          id: 'popular',
          title: popularTitle,
          icon: kindIcon,
          type: _KindRowType.titles,
          items: popular,
          onViewAll: () => _openCategory(popularTitle, popular, _isMovie ? seerr.fetchMoviesPage : seerr.fetchTvPage),
        ),
      if (_genres.isNotEmpty)
        _KindRow(id: _tvGenreHubId, title: t.seerr.genres, icon: Symbols.category_rounded, type: _KindRowType.genres),
      if (_companyPages.isNotEmpty)
        _KindRow(
          id: _tvStudioHubId,
          title: _isMovie ? t.seerr.studios : t.seerr.networks,
          icon: _isMovie ? Symbols.theaters_rounded : Symbols.satellite_alt_rounded,
          type: _KindRowType.companies,
        ),
      if (_platforms.isNotEmpty)
        _KindRow(
          id: _tvPlatformHubId,
          title: t.seerr.streamingPlatforms,
          icon: Symbols.live_tv_rounded,
          type: _KindRowType.platforms,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final seerr = context.watch<SeerrProvider>();
    // BACKLOG-Y35: see discover_screen.dart's own doc on this cache.
    final watchedCache = context.watch<DiscoverWatchedCache>();
    final rows = _buildRows(seerr, watchedCache);
    lastBuiltRowIds = [for (final row in rows) row.id];

    if (PlatformDetector.isTV()) return _buildTvContent(rows);

    // BACKLOG-AA9: hero banner at the top of the screen, matching Home's own
    // hero treatment — backed by whichever titles row comes first (rows are
    // already in priority order). Purely decorative/non-focusable — doesn't
    // touch the row focus chain below it.
    final contentTypeLabel = _isMovie ? t.discover.movie : t.discover.tvShow;
    final heroRow = rows.firstWhereOrNull((r) => r.type == _KindRowType.titles && r.id != 'seasonal');
    final heroItem = heroRow?.items.firstOrNull;
    final heroLabel = heroRow == null
        ? ''
        : '${heroRow.id == 'trakt' || heroRow.id == 'scrob' ? t.discoveryHero.recommended : heroRow.title} · $contentTypeLabel';
    final heroIcon = heroRow?.icon ?? Symbols.movie_rounded;

    // BACKLOG-AA54: the same shared hubs and `HubRowList` as TV, the detail
    // pages and Home — titles rows, genre/studio/platform chip rows — so
    // there is one implementation of these rows on every device.
    final hubs = _kindHubs(rows, tv: false);
    final iconByHub = {for (final row in rows) row.id: row.icon};
    final viewAllByHub = {for (final row in rows) row.id: row.onViewAll};
    _focusFirstRow = hubs.isEmpty ? null : () => _hubRowListKey.currentState?.requestFocusAtStart();
    if (hubs.isNotEmpty && widget.autofocusOnLoad) {
      final firstSlot = _rowOrder.indexOf(rows.first.id);
      if (_autoFocusedSlot == null || firstSlot < _autoFocusedSlot!) {
        _autoFocusedSlot = firstSlot;
        final target = _focusFirstRow!;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && InputModeTracker.isKeyboardMode(context)) target();
        });
      }
    }

    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: .start,
        mainAxisSize: .min,
        children: [
          // BACKLOG-AA9 follow-up (2026-10-10, explicit user direction after
          // checking a real mobile build): the hero only on desktop — on
          // mobile it ate a large chunk of the screen above the fold. TV's
          // own hero lives entirely in `_buildTvContent`.
          if (heroItem case final heroItemNotNull? when PlatformDetector.shouldUseSideNavigation(context))
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: DiscoveryHeroBanner(
                item: heroItemNotNull,
                categoryLabel: heroLabel,
                categoryIcon: heroIcon,
                onTap: () => _openItem(heroItemNotNull),
              ),
            ),
          if (hubs.isNotEmpty)
            SidebarBleedInset(
              child: HubRowList(
                key: _hubRowListKey,
                hubs: hubs,
                // Phone/desktop rows sit flush, like Home's.
                rowGap: 0,
                iconForHub: (hub, _) => iconByHub[hub.id] ?? Symbols.movie_rounded,
                onViewAllForHub: (hub) => viewAllByHub[hub.id],
                trailingForHub: _trailingForHub,
                onRetryHub: (_) => unawaited(_retrySeerr()),
                onActivateItem: _handleTvRailActivate,
                onNavigateUp: widget.onNavigateUpFromContent,
                onNavigateToSidebar: widget.onNavigateToSidebar,
              ),
            ),
          if (_loadingCatalog)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: LoadingIndicatorBox()),
            ),
        ],
      ),
    );
  }

  // thumbPath carries the TMDB-relative backdrop path — matches
  // request_detail_screen.dart's own _genreHubItem exactly, except
  // SeerrGenreTile (this screen's Genres slider data) already carries real
  // backdrops itself, unlike that screen's per-title detail response, so no
  // separate async lookup is needed here.
  MediaItem _genreHubItem(SeerrGenreTile genre) => MediaItem(
    id: 'discover-kind-genre-item:${genre.id}',
    backend: MediaBackend.plex,
    kind: MediaKind.unknown,
    title: genre.name,
    summary: genreBlurbs[genre.id],
    thumbPath: genre.backdropPaths.isNotEmpty ? genre.backdropPaths.first : null,
    raw: {_tvGenreIdRawKey: genre.id},
  );

  // thumbPath carries the TMDB-relative logo path — see
  // request_detail_screen.dart's own _studioHubItem doc for why
  // HubSection._isStudioHub resolves the full URL itself from this.
  MediaItem _studioHubItem(SeerrCatalogEntry entry, SeerrCompanyPage page) => MediaItem(
    id: 'discover-kind-studio-item:${entry.id}',
    backend: MediaBackend.plex,
    kind: MediaKind.unknown,
    title: page.company.name,
    summary: _companySummaries[entry.id],
    thumbPath: page.company.logoPath,
    raw: {_tvStudioIdRawKey: entry.id},
  );

  // BACKLOG-AA2 follow-up (2026-10-12, real Android TV report: "there is no
  // streaming platform rail"): AA9's TV rail rebuild predates AA2, so the
  // platforms only ever reached the non-TV layout. Same logo-chip treatment
  // as Studios (thumbPath = TMDB-relative logo).
  MediaItem _platformHubItem(StudioOrNetwork platform) => MediaItem(
    id: 'discover-kind-platform-item:${platform.tmdbCompanyId}',
    backend: MediaBackend.plex,
    kind: MediaKind.unknown,
    title: platform.name,
    summary: platformBlurbs[platform.tmdbCompanyId],
    thumbPath: platform.logoPath,
    raw: {_tvPlatformIdRawKey: platform.tmdbCompanyId, fullColourLogoRawKey: true},
  );

  /// The rows as shared hubs — the one list every device renders through
  /// `HubRowList` (BACKLOG-AA54), the same chip-hub convention the detail
  /// pages use, so a change to a tile or row applies on phone, desktop and TV.
  /// [tv] only picks the rail's shorter titles.
  List<MediaHub> _kindHubs(List<_KindRow> rows, {required bool tv}) {
    final companyEntries = _catalog.where((e) => _companyPages.containsKey(e.id)).toList();
    return <MediaHub>[
      for (final row in rows)
        switch (row.type) {
          _KindRowType.titles => MediaHub(
            id: row.id,
            title: tv ? (row.tvTitle ?? row.title) : row.title,
            type: _isMovie ? 'movie' : 'show',
            items: row.items.map((i) => i.toMediaItem()).toList(),
          ),
          _KindRowType.genres => MediaHub(
            id: row.id,
            title: row.title,
            type: 'genre',
            items: _genres.map(_genreHubItem).toList(),
          ),
          _KindRowType.companies => MediaHub(
            id: row.id,
            title: row.title,
            type: 'studio',
            items: [for (final entry in companyEntries) _studioHubItem(entry, _companyPages[entry.id]!)],
          ),
          _KindRowType.platforms => MediaHub(
            id: row.id,
            title: row.title,
            type: 'studio',
            items: _platforms.map(_platformHubItem).toList(),
          ),
        },
    ];
  }

  /// Genre/Studio hubs are intercepted here (return true = handled, don't
  /// fall through to the rail's default navigateToMediaItem) — every other
  /// hub (Trakt/scrob recommended, Trending, Popular) deliberately isn't, so
  /// tapping a poster still opens `RequestDetailScreen` via the existing
  /// isDiscoverItem routing, same precedent as request_detail_screen.dart's
  /// own _handleTvRailActivate.
  bool _handleTvRailActivate(MediaHub hub, MediaItem item) {
    final genreId = item.raw?[_tvGenreIdRawKey];
    if (genreId is int) {
      final genre = _genres.firstWhereOrNull((g) => g.id == genreId);
      if (genre != null) unawaited(_openGenre(genre));
      return true;
    }
    final studioId = item.raw?[_tvStudioIdRawKey];
    if (studioId is int) {
      final entry = _catalog.firstWhereOrNull((e) => e.id == studioId);
      final page = _companyPages[studioId];
      if (entry != null && page != null) _openCompany(entry, page);
      return true;
    }
    final platformId = item.raw?[_tvPlatformIdRawKey];
    if (platformId is int) {
      final platform = _platforms.firstWhereOrNull((p) => p.tmdbCompanyId == platformId);
      if (platform != null) unawaited(_openPlatform(platform));
      return true;
    }
    return false;
  }

  bool _isTvChipTile(MediaItem? item) =>
      item?.raw?[_tvGenreIdRawKey] != null ||
      item?.raw?[_tvStudioIdRawKey] != null ||
      item?.raw?[_tvPlatformIdRawKey] != null;

  /// BACKLOG-AA9 follow-up (2026-10-10, real Android TV report, second
  /// round): the first TV pass kept Genre/Studio as separate widgets below a
  /// bounded-height spotlight box, so the background would "disappear" once
  /// scrolled past it — broke in practice (the shared `HubRowList` has no
  /// way to hand focus *down* past its last row, since every existing
  /// caller treats it as the last thing on screen; the outer scroll needed
  /// to reach Genre/Studio also fought the rail's own internal scroll,
  /// shifting the "pinned" background on every focus change). Per the
  /// user's explicit direction after seeing this fail live: full parity
  /// with `library_recommended_tab.dart`'s actual behavior instead — Genre/
  /// Studio become real hubs (`type: 'genre'`/`'studio'`, same "chip hub"
  /// convention request_detail_screen.dart's TV rail already uses) inside
  /// the SAME spotlight `HubRowList` as every poster row, so the background
  /// stays pinned the entire way down and D-pad DOWN reaches everything
  /// through the rail's own internal scroll — exactly how Library/Home work,
  /// not a bespoke variant.
  Widget _buildTvContent(List<_KindRow> rows) {
    final tvHubs = _kindHubs(rows, tv: true);
    final iconByHub = {for (final row in rows) row.id: row.icon};

    _focusFirstRow = tvHubs.isNotEmpty ? () => _hubRowListKey.currentState?.requestFocusAtStart() : null;

    if (widget.autofocusOnLoad && _autoFocusedSlot == null && _focusFirstRow != null) {
      _autoFocusedSlot = 0;
      final target = _focusFirstRow!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && InputModeTracker.isKeyboardMode(context)) target();
      });
    }

    final size = MediaQuery.sizeOf(context);
    final theme = Theme.of(context);
    final svc = SettingsService.instance;
    final scale = TvLayoutConstants.scaleForSize(size);
    final fullBleedWidth = MainScreenFocusScope.fullBleedWidthOf(context);
    // Same constants `library_recommended_tab.dart`'s `_buildTvContent` uses
    // — visual parity with the screen the user pointed at, not an
    // independently-tuned estimate.
    final spotlightTop = 64.0 * scale;
    // Feature 40 (2026-10-13, real-device TV report): the first rail sat
    // noticeably lower than on Home — this used a fixed 230 x scale hero
    // estimate plus an 18 x scale gap, while Home places its rail at the
    // hero's live-measured height plus `railGap`. Now the same as Home. The
    // hero still reserves its full three description lines
    // (TvSpotlightBackground), so the rail doesn't move with description
    // length.
    final railTop = spotlightTop + _tvHeroContentHeight + TvLayoutConstants.railGap(scale);
    final spotlightLeft = (24 * scale).clamp(18.0, 40.0).toDouble();

    return Material(
      color: theme.scaffoldBackgroundColor,
      child: SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            Builder(
              builder: (context) {
                final foregroundLeft = MainScreenFocusScope.foregroundLeftOf(context);
                return SideNavigationBleedBuilder(
                  targetBleed: foregroundLeft,
                  child: ValueListenableBuilder<MediaItem?>(
                    valueListenable: _tvSpotlightItem,
                    builder: (context, _, _) {
                      final spotlight = _tvEffectiveSpotlightItem(tvHubs);
                      final reserveSummarySpace =
                          !_isTvChipTile(spotlight) || (spotlight?.summary?.isNotEmpty ?? false);
                      return TvSpotlightBackground(
                        item: spotlight,
                        client: null,
                        hideSpoilers: svc.read(SettingsService.hideSpoilers),
                        contentTop: spotlightTop,
                        contentBottom: (size.height - railTop).clamp(0.0, double.infinity).toDouble(),
                        contentLeft: spotlightLeft + foregroundLeft,
                        contentAlignment: Alignment.topLeft,
                        compact: true,
                        showPrimaryAction: false,
                        // BACKLOG-AA9 follow-up: genre/studio chip tiles have
                        // no description (Seerr's genre data has none at
                        // all; studio data is too sparse to rely on) — don't
                        // reserve dead space under the title for them. See
                        // TvSpotlightBackground.reserveSummarySpace's own doc.
                        reserveSummarySpace: reserveSummarySpace,
                        // Only titles that reserve the description space
                        // are measured — a genre/studio tile's hero is
                        // shorter (no description), and taking that height
                        // would make the rails jump up whenever one is
                        // focused.
                        onContentHeightChanged: reserveSummarySpace
                            ? (height) {
                                if (height == _tvHeroContentHeight) return;
                                WidgetsBinding.instance.addPostFrameCallback((_) {
                                  if (!mounted) return;
                                  setState(() => _tvHeroContentHeight = height);
                                });
                              }
                            : null,
                      );
                    },
                  ),
                  builder: (context, animatedBleed, child) =>
                      Positioned(top: 0, bottom: 0, left: -animatedBleed, width: fullBleedWidth, child: child!),
                );
              },
            ),
            if (tvHubs.isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                top: railTop,
                bottom: TvLayoutConstants.railBottomSafeMargin(scale),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: HubRowList(
                    key: _hubRowListKey,
                    spotlight: true,
                    hubs: tvHubs,
                    iconForHub: (hub, _) => iconByHub[hub.id] ?? Symbols.movie_rounded,
                    onFocusedItemChanged: _setTvSpotlightItem,
                    trailingForHub: _trailingForHub,
                    onRetryHub: (_) => unawaited(_retrySeerr()),
                    onActivateItem: _handleTvRailActivate,
                    onNavigateUp: widget.onNavigateUpFromContent,
                    onNavigateToSidebar: widget.onNavigateToSidebar,
                    tvCardScale: 0.625,
                    showsCaption: false,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
