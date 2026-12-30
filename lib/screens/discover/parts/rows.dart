part of '../../discover_screen.dart';

/// The rows below the hero: which ones show, their titles, icons and View all.
extension _DiscoverRows on _DiscoverScreenState {
  List<SeasonalTitles> get _seasonalTitles => _seasonal?.titles ?? const [];

  List<MediaHub> get _hubs {
    final rowsOn = seasonalRowsOn(profileId: _activeProfileId);
    final key = (_discover.hubs, _seasonalTitles, rowsOn);
    if (_hubsCache != null && key == _hubsCacheKey) return _hubsCache!;
    _hubsCacheKey = key;
    return _hubsCache = [
      if (rowsOn)
        for (final titles in _seasonalTitles)
          if (titles.library.isNotEmpty)
            MediaHub(
              id: seasonalLibraryHubIdentifier(titles.season.key),
              title: t.seasons.inLibrary(season: titles.season.label),
              type: 'mixed',
              identifier: seasonalLibraryHubIdentifier(titles.season.key),
              size: titles.library.length,
              more: false,
              items: titles.library,
            ),
      ..._discover.hubs,
    ];
  }

  IconData _hubIcon(MediaHub hub) =>
      isSeasonalRowId(hub.homeRowId) || isSeasonalRowId(hub.id) ? Symbols.celebration_rounded : _getHubIcon(hub.title);

  bool _showSeerrRowsOnHome(SettingsService svc) {
    final profileId = _activeProfileId;
    return profileId == null
        ? svc.read(SettingsService.showSeerrRowsOnHome)
        : svc.read(SettingsService.showSeerrRowsOnHomeForProfile(profileId));
  }

  bool get _areHubsLoading => _discover.areHubsLoading;

  /// Backend-neutral hero client lookup. Returns the actual
  /// [MediaServerClient] for the item's server (Plex or Jellyfin) so
  /// [MediaImageHelper] uses the right transcoder for sized URLs.
  MediaServerClient? _getMediaClientForItem(MediaItem? item) {
    final serverId = item?.serverId;
    if (serverId == null) {
      return context.tryGetMediaClientForServer(null);
    }
    return context.tryGetMediaClientForServer(ServerId(serverId));
  }

  /// BACKLOG-D20 / BACKLOG-Z6: the single source of truth for Home's row
  /// order — Continue Watching, the library/tagged/seasonal hubs, seasonal
  /// "to request" rows and the Discovery rows (Trending, My Requests, Trakt/
  /// scrob recommendations), all in one resolved Home Row Order. [_homeHubs]
  /// (what every device renders) derives from this exact list. Discovery
  /// rows used to be a fixed block after the rest, only orderable among
  /// themselves (Feature 45 step 3).
  List<String> _resolvedHomeRowIds() {
    final svc = SettingsService.instance;
    final profileId = _activeProfileId;
    final storedOrder = stripStaleServerPrefixes(
      profileId == null
          ? svc.read(SettingsService.homeRowOrder)
          : svc.read(SettingsService.homeRowOrderForProfile(profileId)),
    );
    final hidden = stripStaleServerPrefixes(
      profileId == null
          ? svc.read(SettingsService.homeHiddenRows)
          : svc.read(SettingsService.homeHiddenRowsForProfile(profileId)),
    ).toSet();
    final liveIds = [
      if (_onDeck.isNotEmpty) continueWatchingRowId,
      // Feature 48: off TV, each season's "to request" row sits with the
      // Home rows, straight after its "in your library" row — the Seerr
      // block below is at the very bottom of Home, where nobody saw it.
      ..._seasonalRequestIdsInHomeGroup.where(
        (id) => !_hubs.any((h) => h.homeRowId == _DiscoverScreenState._libraryIdFor(id)),
      ),
      for (final hub in _hubs) ...[
        hub.homeRowId,
        if (_DiscoverScreenState._requestIdFor(hub.homeRowId) case final id?
            when _seasonalRequestIdsInHomeGroup.contains(id))
          id,
      ],
      // Discovery rows default to after every Home row, as before.
      ..._discoveryRowItems().keys,
      if (_showSeerrError) seerrTrendingMoviesRowId,
    ];
    final resolved = resolveHomeRowOrder(liveRowIds: liveIds, storedOrder: storedOrder, hiddenIds: hidden);
    appLogger.d(
      'HomeRowOrder resolve (profileId=$profileId): '
      'orderPref="${profileId == null ? SettingsService.homeRowOrder.key : SettingsService.homeRowOrderForProfile(profileId).key}" '
      'storedOrder=$storedOrder hidden=$hidden liveIds=$liveIds -> resolved=$resolved',
    );
    return resolved;
  }

  /// Home's rows — built once, rendered by the same [HubRowList] on TV
  /// (spotlight rail) and phone/desktop (Feature 45 step 3), in Home Row
  /// Order with hidden rows left out. Seasonal "to request" and Discovery
  /// rows ride along as hubs of Discover titles (`toMediaItem`, which opens
  /// the request page). Memoized so unchanged rebuilds hand [HubRowList]
  /// the same list instance.
  List<MediaHub> get _homeHubs {
    final order = _resolvedHomeRowIds();
    final requestRows = {..._seasonalRequestRailItems(), ..._discoveryRowItems()};
    final key = (
      _onDeck,
      _hubs,
      _hasMoreContinueWatching,
      t.discover.continueWatching,
      order.join(','),
      [
        for (final MapEntry(:key, :value) in requestRows.entries) '$key:${value.map((i) => i.tmdbId).join('.')}',
      ].join(','),
      _showSeerrError,
    );
    if (_homeHubsCache != null && key == _homeHubsCacheKey) return _homeHubsCache!;
    final byRowId = <String, List<MediaHub>>{};
    for (final hub in _hubs) {
      if (hub.items.isNotEmpty) byRowId.putIfAbsent(hub.homeRowId, () => []).add(hub);
    }
    final hubs = <MediaHub>[];
    for (final id in order.toSet()) {
      if (id == continueWatchingRowId) {
        hubs.add(
          MediaHub(
            id: 'continue_watching',
            title: t.discover.continueWatching,
            type: 'mixed',
            identifier: '_continue_watching_',
            size: _onDeck.length + (_hasMoreContinueWatching ? 1 : 0),
            more: _hasMoreContinueWatching,
            items: _onDeck,
          ),
        );
      } else if (requestRows[id] case final items?) {
        hubs.add(
          MediaHub(
            id: id,
            title: _discoveryRowTitle(id),
            type: 'mixed',
            identifier: id,
            size: items.length,
            more: false,
            items: [for (final item in items) item.toMediaItem()],
          ),
        );
      } else if (id == seerrTrendingMoviesRowId) {
        // Seerr is set up but its fetch failed with nothing to show: an
        // empty Trending row whose trailing card offers a retry.
        hubs.add(MediaHub(id: id, title: t.seerr.homeTrendingMovies, type: 'mixed', identifier: id, items: const []));
      } else {
        hubs.addAll(byRowId[id] ?? const []);
      }
    }
    _homeHubsCache = hubs;
    _homeHubsCacheKey = key;
    return hubs;
  }

  /// The Discovery rows' titles, by row id, each filtered the way Discovery
  /// filters (owned/requested, X4, Feature 46 watched / Not interested);
  /// rows left with nothing are left out. Empty while Seerr isn't set up or
  /// "Seerr rows on Home" is off. My Requests is the user's own list, so it
  /// isn't filtered.
  Map<String, List<DiscoverMediaItem>> _discoveryRowItems() {
    final seerr = context.read<SeerrProvider>();
    if (!seerr.isConfigured || !_showSeerrRowsOnHome(SettingsService.instance)) return const {};
    final traktRec = context.read<TraktRecommendationsProvider>();
    final scrobRec = context.read<ScrobRecommendationsProvider>();
    final watchedCache = context.read<DiscoverWatchedCache>();
    List<DiscoverMediaItem> filtered(List<DiscoverMediaItem> items) =>
        filterWatchedDiscoverItems(seerr.prepareForDiscovery(items), watchedCache);
    return {
      // BACKLOG-U1/U8: one combined Movies+TV row each.
      if (traktRec.isAvailable) traktRecommendationsRowId: filtered([...traktRec.movies, ...traktRec.tv]),
      if (scrobRec.isAvailable) scrobRecommendationsRowId: filtered([...scrobRec.movies, ...scrobRec.tv]),
      seerrTrendingMoviesRowId: filtered(seerr.trendingMovies),
      seerrTrendingTvRowId: filtered(seerr.trendingTv),
      seerrMyRequestsRowId: [for (final r in seerr.myRequests) r.media],
    }..removeWhere((_, items) => items.isEmpty);
  }

  String _discoveryRowTitle(String id) => switch (id) {
    traktRecommendationsRowId => t.trakt.recommendationsRowTitle(name: _activeProfileDisplayName ?? ''),
    scrobRecommendationsRowId => t.trakt.scrobRecommendationsRowTitle,
    seerrTrendingMoviesRowId => t.seerr.homeTrendingMovies,
    seerrTrendingTvRowId => t.seerr.homeTrendingTv,
    seerrMyRequestsRowId => t.seerr.myRequests,
    _ => t.seasons.toRequest(
      season: _seasonalRequestTitles.firstWhere((s) => seasonalRequestRowId(s.season.key) == id).season.label,
    ),
  };

  IconData _homeRowIcon(MediaHub hub) => switch (hub.id) {
    'continue_watching' => Symbols.play_circle_rounded,
    traktRecommendationsRowId || scrobRecommendationsRowId => Symbols.recommend_rounded,
    seerrTrendingMoviesRowId || seerrTrendingTvRowId => Symbols.trending_up_rounded,
    seerrMyRequestsRowId => Symbols.bookmark_rounded,
    _ when isSeasonalRowId(hub.id) => Symbols.celebration_rounded,
    _ => _hubIcon(hub),
  };

  /// View All for the Discovery and seasonal "to request" rows: the full
  /// list in the Discovery grid (Trending pages in more as you scroll).
  /// Library rows keep their own View All (`hub.more`); the Trakt/scrob rows
  /// have none.
  VoidCallback? _homeRowViewAll(MediaHub hub) {
    final items = {..._seasonalRequestRailItems(), ..._discoveryRowItems()}[hub.id];
    if (items == null) return null;
    final seerr = context.read<SeerrProvider>();
    Future<List<DiscoverMediaItem>> Function(int)? fetchPage;
    switch (hub.id) {
      case traktRecommendationsRowId || scrobRecommendationsRowId:
        return null;
      case seerrTrendingMoviesRowId:
        fetchPage = (page) async =>
            (await seerr.fetchTrendingPage(page)).where((i) => i.mediaType == DiscoverMediaKind.movie).toList();
      case seerrTrendingTvRowId:
        fetchPage = (page) async =>
            (await seerr.fetchTrendingPage(page)).where((i) => i.mediaType == DiscoverMediaKind.tv).toList();
    }
    return () => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CategoryBrowseScreen(
          title: hub.title,
          source: DiscoveryCategorySource(
            initialItems: items,
            fetchPage: fetchPage,
            hideOwnedOrRequested: hub.id != seerrMyRequestsRowId,
          ),
        ),
      ),
    );
  }

  /// Each active season's "to request" titles with Discovery's filtering
  /// (owned/requested, X4, Feature 46 watched / Not interested), by row id;
  /// seasons left with nothing are left out.
  Map<String, List<DiscoverMediaItem>> _seasonalRequestRailItems() {
    final seerr = context.read<SeerrProvider>();
    if (!seerr.isConfigured) return const {};
    final watchedCache = context.read<DiscoverWatchedCache>();
    return {
      for (final titles in _seasonalRequestTitles)
        if (filterWatchedDiscoverItems(seerr.prepareForDiscovery(titles.toRequest), watchedCache) case final items
            when items.isNotEmpty)
          seasonalRequestRowId(titles.season.key): items,
    };
  }

  /// Home's refresh button: the library rows, plus the Trakt and scrob
  /// recommendation rows, which are otherwise fetched once at startup.
  void _reloadHome() => unawaited(_reloadHomeAsync());

  /// Pull-to-refresh and the refresh button: the same reload, awaitable.
  Future<void> _reloadHomeAsync() => Future.wait<void>([
    _discover.load(),
    context.read<TraktRecommendationsProvider>().refresh(),
    context.read<ScrobRecommendationsProvider>().refresh(),
  ]);

  /// Get icon for hub based on its title
  // BACKLOG-Y9 phase 3.1 follow-up: was a hand-rolled copy of this same
  // matching logic — library_recommended_tab.dart had its own, separately
  // hand-rolled version, and a real device report caught them disagreeing
  // on the exact same hub ("Recently Added in Movies"). One shared
  // function now, see hubIconFor's own doc.
  IconData _getHubIcon(String title) => hubIconFor(title);

  /// Whether the loaded hubs span more than one connected server.
  bool _hubsSpanMultipleServers() {
    final serverIds = _hubs.where((hub) => hub.serverId != null).map((hub) => hub.serverId).toSet();
    return serverIds.length > 1;
  }

  Widget _buildContent(BuildContext context) {
    final svc = SettingsService.instance;
    final showHeroSection = svc.read(SettingsService.showHeroSection);

    if (PlatformDetector.isTV()) {
      return _buildTvContent(context);
    }

    final showServerNameOnHubs = svc.read(SettingsService.showServerNameOnHubs);
    final hubsSpanMultipleServers = _hubsSpanMultipleServers();
    _watchHomeRowSources(context);
    final homeHubs = _homeHubs;

    final bottomPadding = MediaQuery.paddingOf(context).bottom;
    final theme = Theme.of(context);
    return SidebarBleed(
      child: Material(
        color: theme.scaffoldBackgroundColor,
        child: Stack(
          children: [
            PullToRefresh(
              onRefresh: _reloadHomeAsync,
              child: CustomScrollView(
                controller: _scrollController,
                slivers: [
                  // Hero Section (Continue Watching, plus any Seerr trending
                  // extras — BACKLOG-D16) - at top of screen
                  Builder(
                    builder: (context) {
                      // Establishes a rebuild dependency on Seerr trending data
                      // loading/changing — `_heroSlideCount`/`_seerrHeroExtras`
                      // themselves read the provider fresh each call rather than
                      // watching it, since they're also used from non-widget
                      // code (auto-scroll timer, keyboard nav). Only what Home
                      // shows, not every Seerr notification (SP-07).
                      context.select<SeerrProvider, Object>((seerr) => seerr.homeRowsKey);
                      if (_heroSlideCount > 0 && showHeroSection) {
                        return _buildHeroSection();
                      }
                      // Add top padding when hero is not shown
                      return SliverToBoxAdapter(
                        child: SizedBox(height: kToolbarHeight + MediaQuery.paddingOf(context).top + 16),
                      );
                    },
                  ),
                  if (_isLoading) LoadingIndicatorBox.sliver,
                  if (_errorMessage != null) SliverErrorState(message: _errorMessage!, onRetry: _discover.load),
                  if (!_isLoading && _errorMessage == null) ...[
                    // Every Home row — Continue Watching, library/tagged/seasonal
                    // hubs and the Discovery rows — in one Home Row Order, the
                    // same list and the same HubRowList TV renders (Feature 45
                    // step 3, BACKLOG-Z6).
                    if (homeHubs.isNotEmpty)
                      SliverToBoxAdapter(
                        child: SidebarBleedInset(
                          child: _buildHomeRowList(
                            homeHubs,
                            showServerName: showServerNameOnHubs || hubsSpanMultipleServers,
                          ),
                        ),
                      ),

                    // Show loading skeleton for hubs while they're loading
                    if (_areHubsLoading && _hubs.isEmpty)
                      for (int i = 0; i < 3; i++)
                        SliverToBoxAdapter(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: .start,
                              children: [
                                Container(
                                  width: 200,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.surfaceContainerHighest,
                                    borderRadius: const BorderRadius.all(Radius.circular(4)),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                // Feature 75: placeholder cards the size the real row's cards will
                                // be (the shared grid sizing), not a fixed 140 x 200.
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    final cardWidth = GridSizeCalculator.getCellWidth(
                                      constraints.maxWidth,
                                      context,
                                      SettingsService.instance.read(SettingsService.libraryDensity),
                                    );
                                    return SizedBox(
                                      height: cardWidth * 1.5,
                                      child: ListView.builder(
                                        scrollDirection: Axis.horizontal,
                                        itemCount: 5,
                                        itemBuilder: (context, index) {
                                          return Container(
                                            margin: const EdgeInsets.only(right: 12),
                                            width: cardWidth,
                                            decoration: BoxDecoration(
                                              color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                              borderRadius: BorderRadius.circular(tokens(context).radiusSm),
                                            ),
                                          );
                                        },
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),

                    if (homeHubs.isEmpty && !_areHubsLoading)
                      SliverFillRemaining(
                        child: Center(
                          child: Column(
                            mainAxisAlignment: .center,
                            children: [
                              const AppIcon(Symbols.movie_rounded, fill: 1, size: 64, color: Colors.grey),
                              const SizedBox(height: 16),
                              Text(t.discover.noContentAvailable),
                              const SizedBox(height: 8),
                              Text(t.discover.addMediaToLibraries, style: const TextStyle(color: Colors.grey)),
                            ],
                          ),
                        ),
                      ),

                    SliverToBoxAdapter(child: SizedBox(height: 24 + bottomPadding)),
                  ],
                ],
              ),
            ),
            // Overlaid app bar — excluded from default focus traversal so that
            // initial/tab-switch focus lands on content (hero/hubs), not the toolbar.
            // Toolbar buttons are still reachable via explicit UP from hero section.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ExcludeFocusTraversal(child: SidebarBleedInset(child: _buildOverlaidAppBar())),
            ),
            if (_switchingProfile) const ProfileSwitchingOverlay(),
          ],
        ),
      ),
    );
  }

  /// Rebuild when anything the Discovery rows read changes — what used to
  /// be the Seerr block's own Consumer3 (BACKLOG-Z6 finding 5: the screen
  /// watches the providers directly, simpler than a listener per row).
  /// SP-07: only the lists Home shows, so a Seerr poll or a loading flag
  /// doesn't rebuild the whole of Home.
  void _watchHomeRowSources(BuildContext context) {
    context.select<SeerrProvider, Object>((seerr) => seerr.homeRowsKey);
    context.select<TraktRecommendationsProvider, Object>((rec) => (rec.isAvailable, rec.movies, rec.tv));
    context.select<ScrobRecommendationsProvider, Object>((rec) => (rec.isAvailable, rec.movies, rec.tv));
    context.watch<DiscoverWatchedCache>();
  }

  // BACKLOG-Y9 phase 3.3: replaces TvBrowseRail. Feature 45 step 3: the one
  // row list on every device — TV adds the spotlight viewport, poster-only
  // cards and its compact card scale. No manual widget-instance caching:
  // Flutter's own reconciliation skips unchanged subtrees.
  Widget _buildHomeRowList(List<MediaHub> hubs, {required bool showServerName}) {
    final isTv = PlatformDetector.isTV();
    return HubRowList(
      key: _homeRowListKey,
      spotlight: isTv,
      hubs: hubs,
      // Phone/desktop rows sit flush, as they did as separate sections.
      rowGap: 0,
      showServerName: showServerName,
      iconForHub: (hub, _) => _homeRowIcon(hub),
      onFocusedItemChanged: isTv ? _setSpotlightItem : null,
      onViewAllForHub: _homeRowViewAll,
      trailingForHub: (hub) => hub.id == seerrTrendingMoviesRowId && hub.items.isEmpty ? HubRowTrailing.error : null,
      onRetryHub: (_) => unawaited(context.read<SeerrProvider>().refresh()),
      onRefresh: _discover.updateItem,
      onRemoveFromContinueWatching: _discover.refreshContinueWatching,
      isContinueWatchingHub: (hub) => hub.isContinueWatchingHub,
      usesContinueWatchingAction: (hub) => hub.usesContinueWatchingAction,
      // Only Continue Watching has its own loader; a library row's View All
      // pages it in from the server (was handed just its preview items,
      // so the grid stopped at ~20).
      loadMoreItemsForHub: (hub) => hub.id == 'continue_watching' ? _discover.loadAllContinueWatching : null,
      // BACKLOG-Y28 follow-up (2026-09-26, explicit user direction): Home
      // should always show posters — episode thumbnails belong once you're
      // actually inside a show/episode (media_detail_screen.dart's own
      // Episodes hub already forces `episodeThumbnail` there via the same
      // override mechanism). Without this, every hub here fell back to the
      // global `episodePosterMode` setting, whose default is
      // `episodeThumbnail` — mixing thumbnail- and poster-aspect rows on
      // Home inconsistently.
      //
      // Follow-up (same day): Continue Watching specifically reverted back
      // to thumbnails per explicit request — it's the one hub where seeing
      // the actual episode (not the show's poster) is the point.
      episodePosterModeForHub: isTv
          ? (hub) => hub.isContinueWatchingHub ? EpisodePosterMode.episodeThumbnail : EpisodePosterMode.seriesPoster
          : null,
      // BACKLOG-Y28 follow-up (2026-09-26, explicit user direction, Plex
      // comparison): Plex's own Android TV app only shows the title/year
      // caption on grid-style rows (Browse All, More Like This), not its
      // spotlight home rails — the hero above and D-pad focus already say
      // what's selected, so the caption there is dead space.
      showsCaption: !isTv,
      onNavigateUp: isTv ? _focusTopActions : _focusTopBoundary,
      onNavigateToSidebar: _navigateToSidebar,
      // GenericHubRow's own TV card clamp has no display-resolution scale
      // factor and is tuned for full-page grids, reading oversized in a
      // compact spotlight rail — same finding, same reasoned-starting-point
      // value as phases 3.1/3.2 (real-device pass on this screen still has
      // final say; this screen wasn't available to verify against a real
      // TV this round).
      tvCardScale: _DiscoverScreenState._tvRailCardScale,
      onHeightChanged: isTv
          ? (height) {
              if (height == _tvRailHeight) return;
              _setDiscoverState(() => _tvRailHeight = height);
            }
          : null,
    );
  }

  Widget _buildTvContent(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final theme = Theme.of(context);
    final svc = SettingsService.instance;
    final hideSpoilers = svc.read(SettingsService.hideSpoilers);
    final showServerNameOnHubs = svc.read(SettingsService.showServerNameOnHubs);
    final hubsSpanMultipleServers = _hubsSpanMultipleServers();
    final scale = TvLayoutConstants.scaleForSize(size);
    // Only layout-aspect (flip-stable) scope values may be read here: an
    // offset-aspect read at this level would rebuild the whole screen on
    // every sidebar focus flip. Offset values are read in small Builders
    // around the widgets that position against them.
    final fullBleedWidth = MainScreenFocusScope.fullBleedWidthOf(context);
    // BACKLOG-Y9 phase 3.3 follow-up (2026-09-20): was bottom-anchored
    // content within a box sized by `(size.height*0.48).clamp(160,820)` — a
    // floor tuned for TvBrowseRailLayout.estimateHeight()'s old, more
    // generous formula, which rarely bound anything; the same bug already
    // found and fixed on Library Recommended (phase 3.2 follow-up, same
    // root cause). Content now pins a small fixed distance below the top
    // chrome, and the rail stacks directly beneath it — computed forwards
    // from the top, not backwards from the screen's true bottom.
    final spotlightTop = 64.0 * scale;
    // BACKLOG-Y24/Y26 follow-up (2026-09-26, real device report): was a
    // fixed `230.0` estimate ("logo/title + metadata + up-to-3-line
    // description, roughly") — real-device testing after the gap-
    // unification fix showed a real device could still see a visible dead
    // gap here, because a real title's actual rendered content is often
    // shorter than 230 (e.g. a 1-2 line description), and the rail was
    // still positioned as if it were the full estimate every time. Now
    // follows `_tvHeroContentHeight`, the hero's own live-measured height
    // (see `TvSpotlightBackground.onContentHeightChanged`), same technique
    // `media_detail_screen.dart`'s Library detail hero already used.
    final gapAfterContent = TvLayoutConstants.railGap(scale);
    final afterHeroTop = spotlightTop + _tvHeroContentHeight + gapAfterContent;
    final spotlightLeft = (24 * scale).clamp(18.0, 40.0).toDouble();
    // Feature 45 step 3 / BACKLOG-Z6: the Discovery rows are rows of the rail
    // itself now, in Home Row Order — no separate, height-capped block above
    // it (that block showed at most two rows, and only what fit).
    _watchHomeRowSources(context);
    final railTop = afterHeroTop;

    final browseHubs = _homeHubs;
    return Material(
      color: theme.scaffoldBackgroundColor,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // The animated -bleed mirrors the content-slide tween in MainScreen,
          // keeping the full-bleed background viewport-pinned while the
          // content box slides during sidebar expansion. The Builder scopes
          // the offset-aspect dependency to just this subtree.
          Builder(
            builder: (context) {
              final foregroundLeft = MainScreenFocusScope.foregroundLeftOf(context);
              return SideNavigationBleedBuilder(
                targetBleed: foregroundLeft,
                child: ValueListenableBuilder<MediaItem?>(
                  valueListenable: _spotlightItem,
                  builder: (context, _, _) {
                    final spotlight = _effectiveSpotlightItem;
                    return TvSpotlightBackground(
                      item: spotlight,
                      client: spotlight?.isDiscoverItem ?? false ? null : _getMediaClientForItem(spotlight),
                      hideSpoilers: hideSpoilers,
                      contentTop: spotlightTop,
                      contentBottom: (size.height - afterHeroTop).clamp(0.0, double.infinity).toDouble(),
                      contentLeft: spotlightLeft + foregroundLeft,
                      contentAlignment: Alignment.topLeft,
                      compact: true,
                      showPrimaryAction: false,
                      onContentHeightChanged: (height) {
                        if (height == _tvHeroContentHeight) return;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted) return;
                          _setDiscoverState(() => _tvHeroContentHeight = height);
                        });
                      },
                    );
                  },
                ),
                builder: (context, animatedBleed, child) =>
                    Positioned(top: 0, bottom: 0, left: -animatedBleed, width: fullBleedWidth, child: child!),
              );
            },
          ),
          if (_isLoading || (_areHubsLoading && browseHubs.isEmpty)) const Center(child: CircularProgressIndicator()),
          if (_errorMessage != null)
            Center(
              child: Column(
                mainAxisSize: .min,
                children: [
                  const AppIcon(Symbols.error_outline_rounded, fill: 1, size: 64, color: Colors.grey),
                  const SizedBox(height: 16),
                  Text(_errorMessage!),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _discover.load, child: Text(t.common.retry)),
                ],
              ),
            ),
          if (!_isLoading && _errorMessage == null && browseHubs.isEmpty && !_areHubsLoading)
            Center(
              child: Column(
                mainAxisAlignment: .center,
                children: [
                  const AppIcon(Symbols.movie_rounded, fill: 1, size: 64, color: Colors.grey),
                  const SizedBox(height: 16),
                  Text(t.discover.noContentAvailable),
                  const SizedBox(height: 8),
                  Text(t.discover.addMediaToLibraries, style: const TextStyle(color: Colors.grey)),
                ],
              ),
            ),
          if (browseHubs.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              top: railTop,
              // BACKLOG-Y16-follow-up (2026-09-24): see HubRowList's own
              // LayoutBuilder doc comment — was unbounded, letting a tall
              // active hub get silently clipped instead of fitting.
              bottom: TvLayoutConstants.railBottomSafeMargin(scale),
              // BACKLOG-Y24 (2026-09-25, live debug trace): a `Positioned`
              // with BOTH `top` and `bottom` set hands its child a TIGHT
              // height constraint (min == max), not a loose upper bound —
              // so `HubRowList`'s own `SizedBox(height: clampedHeight)`
              // deep inside could never actually render smaller than the
              // full available space, no matter what `clampedHeight`
              // computed to. Every peek/gap value tuned this session had
              // zero visible effect because of this — confirmed live:
              // multiple full, undimmed hub rows rendered simultaneously
              // regardless of the computed clamp. `Align` gives its child a
              // LOOSE constraint (same max, min 0), letting the inner
              // `SizedBox` actually pick a smaller height again.
              child: Align(
                alignment: Alignment.topLeft,
                child: _buildHomeRowList(browseHubs, showServerName: showServerNameOnHubs || hubsSpanMultipleServers),
              ),
            ),
          Builder(
            builder: (context) => SideNavigationBleedBuilder(
              targetBleed: MainScreenFocusScope.sideNavigationBleedOf(context),
              child: ExcludeFocusTraversal(child: _buildOverlaidAppBar()),
              builder: (context, animatedBleed, child) =>
                  Positioned(top: 0, left: -animatedBleed, width: fullBleedWidth, child: child!),
            ),
          ),
          if (_switchingProfile) const ProfileSwitchingOverlay(),
        ],
      ),
    );
  }

  /// Feature 48: seasonal "to request" row ids, shown with the Home rows on
  /// every device. TV used to put them in its Seerr rows above the rail,
  /// which often had no room for them at all (user, 2026-10-16).
  List<String> get _seasonalRequestIdsInHomeGroup => [
    for (final titles in _seasonalRequestTitles)
      if (titles.toRequest.isNotEmpty) seasonalRequestRowId(titles.season.key),
  ];

  /// Feature 48: the active seasons' Discover titles for their
  /// "`<Season>` to request" rows — none while Seasonal rows is off.
  List<SeasonalTitles> get _seasonalRequestTitles =>
      seasonalRequestRowsOn(profileId: _activeProfileId) ? _seasonalTitles : const [];
}
