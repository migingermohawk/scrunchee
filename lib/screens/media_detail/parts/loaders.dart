part of '../../media_detail_screen.dart';

/// Loading what the page shows beside the metadata: cast, trailer, extras, related rows, ids and hero extras.
extension _MediaDetailLoaders on _MediaDetailScreenState {
  /// Resolves this item's library section id, re-fetching it when the
  /// metadata already in hand doesn't carry one. BACKLOG-Y28 follow-up
  /// (2026-09-27, real device report): "there's no clickable action there"
  /// on the genre/studio chips — traced via live debug prints all the way
  /// through `_handleTvDetailRailItemActivated` to
  /// `_openGenreInLibrary`/`_openStudioInLibrary` themselves, which were
  /// silently no-op'ing on a null `libraryId` (confirmed live: `serverId`
  /// and `kind` were both populated, `libraryId` alone was null). Same gap
  /// `media_context_menu.dart`'s `_showAddToCollectionDialog` already found
  /// and worked around for a different feature — `_fullMetadata`'s own
  /// fetch path apparently doesn't always return `ParentLibraryId`/
  /// `ParentId`, even though a direct `client.fetchItem` call does. Mirrors
  /// that same fallback rather than inventing a second one.
  Future<String?> _resolveLibraryIdForChipNavigation() async {
    final existing = _metadata.libraryId;
    if (existing != null && existing.isNotEmpty) return existing;
    final client = _getMediaClientForMetadata(context);
    if (client == null) return null;
    try {
      final fresh = await client.fetchItem(_metadata.id);
      return fresh?.libraryId;
    } catch (e) {
      appLogger.d('Failed to resolve libraryId for genre/studio navigation', error: e);
      return null;
    }
  }

  /// Resolve version selection for download using shared utility.
  Future<DownloadVersionConfig?> _resolveDownloadVersion(
    BuildContext context,
    MediaItem metadata,
    MediaServerClient client,
  ) {
    final fallback = _fullMetadata?.mediaVersions;
    return resolveDownloadVersion(context, metadata, client, fallbackVersions: fallback);
  }

  Future<void> _loadFullMetadata() async {
    _setDetailState(() {
      _isLoadingMetadata = true;
      _hasLoadedExtras = false;
      _hasLoadedRelatedHubs = false;
    });

    // Offline mode: try to load full metadata from cache (has clearLogo, summary, etc.)
    if (widget.isOffline) {
      final serverId = serverIdOrNull(_metadata.serverId);
      final cachedMetadata = serverId == null
          ? null
          : await context.read<DownloadProvider>().lookupOfflineMetadata(serverId, _metadata.id);
      if (!mounted) return;
      _setDetailState(() {
        _fullMetadata = cachedMetadata ?? _metadata;
        _isLoadingMetadata = false;
        _hasLoadedExtras = true;
        _hasLoadedRelatedHubs = true;
      });

      if (_metadata.isShow) {
        _loadSeasonsFromDownloads();
        // Get offline OnDeck episode
        unawaited(_loadOfflineOnDeckEpisode());
      } else if (_metadata.isSeason) {
        _seasons = [_metadata];
        _showEpisodesDirectly = true;
        _loadEpisodesFromDownloads();
      }
      return;
    }

    try {
      // Backend-neutral lookup. Plex returns the OnDeck episode bundled in
      // the same response (`?includeOnDeck=1`); Jellyfin's
      // [fetchItemWithOnDeck] returns onDeckEpisode=null and the UI
      // populates resume separately if needed.
      final client = getServerBoundMediaClient(context);
      if (client == null) {
        // Truly orphaned item (server gone) — fall back to widget metadata
        // and let downstream loaders no-op gracefully.
        _setDetailState(() {
          _fullMetadata = _metadata;
          _isLoadingMetadata = false;
          _hasLoadedSeasons = true;
          _hasLoadedEpisodes = true;
          _hasLoadedExtras = true;
          _hasLoadedRelatedHubs = true;
        });
        return;
      }
      _usesLazyCast = client is CastLazyLoadClient;

      final result = await client.fetchItemWithOnDeck(_metadata.id);
      final metadata = result.item;
      final onDeckEpisode = result.onDeckEpisode;

      if (!mounted) return;

      // Preserve serverId from original metadata
      final serverId = _metadata.serverId;
      final serverName = _metadata.serverName;
      final source = metadata ?? _metadata;
      final base = _withFallbackLibrary(
        source.copyWith(serverId: serverId ?? source.serverId, serverName: serverName ?? source.serverName),
        _metadata,
      );
      final onDeckWithServerId = onDeckEpisode == null
          ? null
          : _withFallbackLibrary(
              onDeckEpisode.copyWith(
                serverId: serverId ?? onDeckEpisode.serverId,
                serverName: serverName ?? onDeckEpisode.serverName,
              ),
              base,
            );

      _setDetailState(() {
        _fullMetadata = base;
        _onDeckEpisode = onDeckWithServerId;
        _isLoadingMetadata = false;
      });

      if (base.isShow) {
        unawaited(_loadSeasons());
      } else if (base.isSeason) {
        _seasons = [base];
        _showEpisodesDirectly = true;
        unawaited(_fetchAllEpisodes());
      }

      // [_loadExtras] and [_loadRelatedHubs] are both backend-neutral (each
      // client implements them for real — see fetchExtras/fetchRelatedHubs);
      // safe to call unconditionally. [_loadCast] runs alongside them
      // (SP-08): chained after "More like this" it was the last row to
      // appear on every title page.
      unawaited(_loadRelatedHubs());
      unawaited(_loadCast());
      if (base.isMovie || base.isShow) {
        unawaited(_loadTrailer(base));
        unawaited(_loadTraktIds());
      }
      // Below the fold: started once the page has finished opening (SP-20).
      _afterTransition(() {
        unawaited(_loadExtras());
        final studio = base.studio;
        if (studio != null && studio.isNotEmpty) {
          unawaited(_loadStudioLogo(studio));
        }
        for (final genre in base.genres ?? const <String>[]) {
          unawaited(_loadGenreBackdrop(genre, base.isMovie));
        }
      });
      if (base.isMovie || base.isEpisode) {
        unawaited(_loadHeroFileSize(base));
      }
    } catch (e) {
      // Fallback to passed metadata on error
      if (!mounted) return;
      _setDetailState(() {
        _fullMetadata = _metadata;
        _isLoadingMetadata = false;
        _hasLoadedExtras = true;
        _hasLoadedRelatedHubs = true;
      });

      if (_metadata.isShow) {
        unawaited(_loadSeasons());
      } else if (_metadata.isSeason) {
        _seasons = [_metadata];
        _showEpisodesDirectly = true;
        unawaited(_fetchAllEpisodes());
      }
    }
  }

  /// Load extras (trailers, featurettes, behind-the-scenes, etc.).
  Future<void> _loadExtras() async {
    void markLoaded() {
      setStateIfMounted(() {
        _hasLoadedExtras = true;
      });
    }

    // Only load extras for movies and shows
    if (!_metadata.isMovie && !_metadata.isShow) {
      markLoaded();
      return;
    }

    // Skip in offline mode (no server available)
    if (widget.isOffline) {
      markLoaded();
      return;
    }

    try {
      final client = getServerBoundMediaClient(context);
      if (client == null) {
        markLoaded();
        return;
      }

      final extras = await client.fetchExtras(_metadata.id);

      // Preserve serverId for each extra (needed for multi-server setups).
      final extrasWithServerId = extras
          .map(
            (extra) => extra.copyWith(
              serverId: _metadata.serverId ?? extra.serverId,
              serverName: _metadata.serverName ?? extra.serverName,
            ),
          )
          .toList();

      setStateIfMounted(() {
        _extras = extrasWithServerId;
        _hasLoadedExtras = true;
      });
    } catch (e) {
      // Silently fail - extras section won't appear if fetch fails
      markLoaded();
    }
  }

  /// Load related hubs (collections, similar, "more from" director/actor).
  /// Backend-neutral — both Plex and Jellyfin implement
  /// [MediaServerClient.fetchRelatedHubs].
  Future<void> _loadRelatedHubs() async {
    void markLoaded() {
      setStateIfMounted(() {
        _hasLoadedRelatedHubs = true;
      });
    }

    if (!_metadata.isMovie && !_metadata.isShow) {
      markLoaded();
      return;
    }

    if (widget.isOffline) {
      markLoaded();
      return;
    }

    final serverId = _metadata.serverId;
    final client = serverId == null ? null : context.tryGetMediaClientForServer(ServerId(serverId));
    if (client == null) {
      markLoaded();
      return;
    }

    try {
      // BACKLOG-AA39: enough for the row length, and more for View All.
      final relatedHubs = await client.fetchRelatedHubs(_metadata.id, count: RowItemLimit.fetchSize());

      // BACKLOG-Y36: drop suggestions rated more restrictively than the
      // item being viewed (e.g. a PG movie's "More Like This" shouldn't
      // include an 18) — every hub `fetchRelatedHubs` returns is itself a
      // "similar/related content" suggestion by definition (Jellyfin's
      // always one "More Like This" hub; Plex's own related hubs are the
      // same shape), so the filter applies uniformly across all of them,
      // not just a specifically-named one.
      final filteredHubs = relatedHubs
          .map(
            (hub) => hub.copyWith(
              items: hub.items
                  .where(
                    (item) => !shouldExcludeFromMoreLikeThis(
                      viewedContentRating: _metadata.contentRating,
                      viewedGenres: _metadata.genres ?? const [],
                      candidateContentRating: item.contentRating,
                      candidateGenres: item.genres ?? const [],
                    ),
                  )
                  .toList(),
            ),
          )
          .where((hub) => hub.items.isNotEmpty)
          .toList();

      setStateIfMounted(() {
        _relatedHubs = filteredHubs;
        _hasLoadedRelatedHubs = true;
      });
    } catch (e) {
      // Silently fail - related sections won't appear if fetch fails
      markLoaded();
    }
  }

  /// Fetch cast/crew separately from the main detail metadata — see
  /// [CastLazyLoadClient]. No-op for backends that already bundle roles into
  /// [_fullMetadata] (i.e. anything that isn't a [CastLazyLoadClient]).
  /// Started with the related rows once the detail is in (SP-08).
  Future<void> _loadCast() async {
    if (!_usesLazyCast) return;
    final client = getServerBoundMediaClient(context);
    final castClient = client is CastLazyLoadClient ? client as CastLazyLoadClient : null;
    if (castClient == null) return;
    try {
      var roles = await castClient.fetchCast(_metadata.id);
      if (roles.isEmpty) roles = await _loadCastFromTmdbFallback(client!);
      setStateIfMounted(() => _cast = roles);
    } catch (e) {
      // Silently fail — matches _loadExtras's existing pattern: the cast
      // section just won't appear rather than surfacing an error for a
      // non-critical enhancement.
      setStateIfMounted(() => _cast = const []);
    }
  }

  /// BACKLOG-Y31 — client-side fallback for a title whose server returns no
  /// cast of its own (e.g. jellyfin/jellyfin#14926, an upstream Jellyfin
  /// bug, or genuinely sparse NFO metadata — this helps either way, not
  /// special-cased to that bug). Resolves the TMDB id the same way
  /// `_loadTrailer` already does ([_pageExternalIds], not
  /// `_traktIds` — that isn't guaranteed resolved by the time `_loadCast`
  /// runs, both fire via `unawaited` from the same call site). The
  /// synthetic `MediaRole`s carry the TMDB person id as `tmdb:<id>`, so a
  /// tap opens that person's Discovery page ([personLandingForRole]) —
  /// there's just no "In your library" row, since there's no in-library
  /// person to match.
  Future<List<MediaRole>> _loadCastFromTmdbFallback(MediaServerClient client) async {
    final tmdb = TmdbClient.current();
    if (tmdb == null) return const [];
    final externalIds = await _pageExternalIds(client);
    final tmdbId = externalIds.tmdb;
    if (tmdbId == null) return const [];
    final credits = await tmdb.fetchCredits(tmdbId: tmdbId, isMovie: _metadata.isMovie);
    return credits
        .map(
          (member) => MediaRole(
            id: '$tmdbRoleIdPrefix${member.id}',
            tag: member.name,
            role: member.character,
            thumbPath: member.profileImageUrl,
          ),
        )
        .toList();
  }

  /// Resolves external ids for the Trakt comments section (BACKLOG-U2) —
  /// same [TrackerIdResolver] lookup the Rate sheet already uses. Silently
  /// leaves [_traktIds] null on failure; the section just won't appear,
  /// matching [_loadCast]'s own "non-critical enhancement" precedent.
  Future<void> _loadTraktIds() async {
    final client = _getMediaClientForMetadata(context);
    if (client == null) return;
    try {
      final resolver = TrackerIdResolver(client);
      // A movie or show resolves against its own ids, which the page has.
      if (_metadata.isMovie || _metadata.isShow) resolver.prime(_metadata.id, _pageExternalIds(client));
      final ctx = await resolver.resolveForRating(_metadata);
      if (ctx == null) return;
      final ids = TraktIds.fromExternal(ctx.ids.external);
      setStateIfMounted(() => _traktIds = ids);
      unawaited(_loadFriendsActivityForChip(ids));
      unawaited(_loadScrobRatingForChip(ids));
      unawaited(_loadHeroWatchers(ids));
    } catch (e) {
      appLogger.d('MediaDetailScreen: Trakt id resolution failed', error: e);
    }
  }

  /// Fetches friend activity once, purely to size/show the "Friends"
  /// rating chip (BACKLOG-U3) — `TraktFriendsActivitySection` fetches
  /// its own copy for the row itself (self-contained, same as
  /// Comments); this second fetch is cheap (an in-memory cache lookup
  /// plus a usually zero-network-call id resolve), not worth threading
  /// state between two separately-mounted widgets to avoid.
  Future<void> _loadFriendsActivityForChip(TraktIds ids) async {
    if (!mounted) return;
    final provider = context.read<TraktFriendsActivityProvider?>();
    if (provider == null || !provider.isAvailable) return;
    final activity = await provider.activityFor(ids: ids, isShow: _metadata.isShow);
    setStateIfMounted(() => _friendsActivityForChip = activity);
  }

  /// Same reasoning as [_loadFriendsActivityForChip], for the scrob rating
  /// chip (BACKLOG-U6 follow-up, 2026-09-10 user request: "I would like
  /// this at the top next to the other ratings"). Needs a real tmdb id,
  /// same gating [_showScrobRatingsSection] already applies.
  Future<void> _loadScrobRatingForChip(TraktIds ids) async {
    if (!mounted) return;
    final tmdbId = ids.tmdb;
    if (tmdbId == null) return;
    final provider = context.read<ScrobRatingsProvider?>();
    if (provider == null || !provider.isAvailable) return;
    final rating = await provider.ownRatingFor(tmdbId: tmdbId, isShow: _metadata.isShow);
    setStateIfMounted(() => _scrobOwnRatingForChip = rating);
  }

  /// Feature 46: followed scrob accounts that watched it, for the hero's
  /// "Watched by" line — same gating as [_loadScrobRatingForChip].
  Future<void> _loadHeroWatchers(TraktIds ids) async {
    if (!mounted) return;
    final tmdbId = ids.tmdb;
    if (tmdbId == null || !(_metadata.isMovie || _metadata.isShow)) return;
    final provider = context.read<ScrobRatingsProvider?>();
    if (provider == null || !provider.isAvailable) return;
    final watchers = await provider.watchersFor(tmdbId: tmdbId, isShow: _metadata.isShow);
    setStateIfMounted(() => _heroWatchers = watchers);
  }

  /// Trailer button (movie/show detail pages), sourced from TMDB — inert
  /// without either a user-supplied TMDB API key (Settings > Playback >
  /// Behavior) or a configured Seerr connection, and silently absent on any
  /// failure, same "supplementary, not load-bearing" treatment as
  /// cast/extras (#29).
  ///
  /// The direct [TmdbClient] path (using the app's own TMDB key) is tried
  /// first (BACKLOG-G1 follow-up, 2026-09-08) — that key is no longer a
  /// manual-paste-per-device chore once the Scrunchee Sync plugin auto-fills
  /// it, so a Seerr detour to reuse *its* server-side TMDB key isn't the
  /// convenience it used to be. Seerr is kept as a fallback, not removed
  /// outright, for the case where no TMDB key is set yet (e.g. before the
  /// plugin sync has ever run, or the plugin isn't installed) — trailers
  /// degrade gracefully to the old Seerr-backed behavior rather than just
  /// not appearing.
  Future<void> _loadTrailer(MediaItem item) async {
    if (!SettingsService.instance.read(SettingsService.showTrailers)) return;

    // Resolved synchronously, before any awaits below, so neither branch
    // needs a post-await `context` read.
    final seerr = context.read<SeerrProvider>();
    final seerrClient = seerr.isConfigured ? seerr.client : null;
    final client = getServerBoundMediaClient(context);
    if (client == null) return;

    final externalIds = await _pageExternalIds(client);
    final tmdbId = externalIds.tmdb;
    if (tmdbId == null) return;

    final tmdb = TmdbClient.current();
    if (tmdb != null) {
      try {
        final youtubeKey = await tmdb.fetchTrailerYoutubeKey(tmdbId: tmdbId, isMovie: item.isMovie);
        if (youtubeKey != null) {
          setStateIfMounted(() => _trailerYoutubeKey = youtubeKey);
          return;
        }
      } catch (e) {
        appLogger.d('Trailer lookup failed for ${item.id}', error: e);
      }
    }

    if (seerrClient == null) return;
    try {
      final detail = item.isMovie ? await seerrClient.getMovieDetail(tmdbId) : await seerrClient.getTvDetail(tmdbId);
      setStateIfMounted(() => _trailerYoutubeKey = detail.youtubeTrailerKey);
    } catch (e) {
      appLogger.d('Seerr trailer lookup failed for ${item.id}', error: e);
    }
  }

  /// BACKLOG-Y28 follow-up (2026-09-27, explicit user direction): "studio
  /// logo, if possible — needs new data-fetching, not just styling."
  /// Library/Jellyfin-Plex metadata only ever carries a studio *name*
  /// string (unlike Discovery's own studio chips, fed a TMDB `SeerrCompany`
  /// whose logo already came back as part of that title's own TMDB
  /// lookup) — resolves one by name via TMDB's company search. Same
  /// supplementary, never-throws contract as [_loadTrailer]: a missing/
  /// failed lookup just means the studio chip falls back to plain text,
  /// same as it always has.
  Future<void> _loadStudioLogo(String studioName) async {
    if (_studioLogoPaths.containsKey(studioName)) return;
    final tmdb = TmdbClient.current();
    if (tmdb == null) return;
    try {
      final logoPath = await tmdb.fetchCompanyLogoPath(studioName);
      setStateIfMounted(() => _studioLogoPaths[studioName] = logoPath);
    } catch (e) {
      appLogger.d('Studio logo lookup failed for "$studioName"', error: e);
    }
  }

  /// See [_heroFileSizeBytes]. Uses the same backend-neutral
  /// `MediaServerClient.getFileInfo` the file-info context-menu sheet
  /// already calls — never throws, same supplementary contract as every
  /// other hero-chip lookup here: a failed/unavailable fetch just means
  /// the chip doesn't show.
  Future<void> _loadHeroFileSize(MediaItem item) async {
    try {
      final client = _getMediaClientForMetadata(context);
      if (client == null) return;
      final info = await client.getFileInfo(item);
      final size = info?.fileSize;
      if (size != null) setStateIfMounted(() => _heroFileSizeBytes = size);
    } catch (e) {
      appLogger.d('Hero file size lookup failed for "${item.id}"', error: e);
    }
  }

  /// This page's external ids (TMDB, IMDb, TVDB), looked up once (SP-08). The
  /// trailer, the TMDB cast fallback and the trackers each fetched the whole
  /// item again for them (a request and a cache write each). Jellyfin's
  /// detail already carries them in `ProviderIds`; other backends fetch
  /// once, shared by all three.
  Future<ExternalIds> _pageExternalIds(MediaServerClient client) {
    return _externalIdsLoad ??= () {
      final raw = (_fullMetadata ?? _metadata).raw;
      final providerIds = raw?['ProviderIds'];
      if (providerIds is Map<String, Object?>) return Future.value(ExternalIds.fromJellyfinProviderIds(providerIds));
      return client.fetchExternalIds(_metadata.id);
    }();
  }

  /// See [_genreBackdropPaths]. Matches Discovery's own genre tiles: a
  /// random backdrop from a popular title in that genre, not this item's
  /// own art.
  Future<void> _loadGenreBackdrop(String genreName, bool isMovie) async {
    if (_genreBackdropPaths.containsKey(genreName)) return;
    final tmdb = TmdbClient.current();
    if (tmdb == null) return;
    try {
      final backdropPath = await tmdb.fetchGenreBackdropPath(genreName: genreName, isMovie: isMovie);
      setStateIfMounted(() => _genreBackdropPaths[genreName] = backdropPath);
    } catch (e) {
      appLogger.d('Genre backdrop lookup failed for "$genreName"', error: e);
    }
  }
}
