part of '../../jellyfin_client.dart';

String _segment(String value) => Uri.encodeComponent(value);

/// Transport policy for a hub surface: bounded transient retries, no
/// endpoint failover. See `_getItemsResponse`.
typedef _HubRetryPolicy = ({String operation, List<Duration> attemptTimeouts});

const _HubRetryPolicy _homeHubRetry = (
  operation: 'Jellyfin home hubs',
  attemptTimeouts: MediaServerTimeouts.homeHubAttemptTimeouts,
);

const _HubRetryPolicy _libraryHubRetry = (
  operation: 'Jellyfin library hubs',
  attemptTimeouts: MediaServerTimeouts.libraryHubAttemptTimeouts,
);

const _HubRetryPolicy _continueWatchingRetry = (
  operation: 'Jellyfin continue watching',
  attemptTimeouts: MediaServerTimeouts.homeHubAttemptTimeouts,
);

/// `/Shows/NextUp` specifically — always reached through
/// [_safeFetchItemsArray], which already treats any failure as "no next up
/// episode" rather than surfacing an error. Two short attempts, not the
/// long multi-tier cascades the other hub policies use (up to 17.5-23s
/// combined): those exist to ride out a slow-but-working server, which is
/// the right tradeoff for essential data, but NextUp is pure enrichment —
/// failing fast matters more here than riding out a slow server, since
/// every extra second is time the user spends staring at a stalled show
/// page or row. Still keeps one retry (worst case ~5s total) so a single
/// transient blip doesn't needlessly blank out an otherwise-healthy fetch.
const _HubRetryPolicy _nextUpRetry = (
  operation: 'Jellyfin next up',
  attemptTimeouts: [Duration(seconds: 3), Duration(seconds: 2)],
);

/// UI-17: the extra rows on a movie library's Recommended tab. The tab shows
/// its other rows without waiting for these, but Jellyfin's recommendations
/// can take a while on a big library, so they get two bounded attempts.
const _HubRetryPolicy _suggestionsRetry = (
  operation: 'Jellyfin library suggestions',
  attemptTimeouts: [Duration(seconds: 10), Duration(seconds: 5)],
);

/// The latest release date a film may have to be on a Top rated row (the user,
/// 2026-12-24): six months before [now]. A new film's rating can rest on a
/// handful of votes, which put 10/10 newcomers ahead of the classics, and the
/// server gives no vote count to go by.
///
/// The date alone, at midnight UTC, so every page of the "View all" grid asks
/// for the same films. Jellyfin 10.11 compares it in the database, so a film
/// with no release date never matches and is left out too.
@visibleForTesting
String topRatedReleasedBy(DateTime now) => DateTime.utc(now.year, now.month - 6, now.day).toIso8601String();

List<Map<String, dynamic>> _itemsArray(Object? data) {
  if (data is Map<String, dynamic>) {
    final items = data['Items'];
    if (items is List) return items.whereType<Map<String, dynamic>>().toList();
  }
  if (data is List) return data.whereType<Map<String, dynamic>>().toList();
  return const [];
}

/// Slim field set for grid/list browsing — what the card UI actually
/// renders (title, year, watched badge, episode count for series).
///
/// The real Jellyfin web client + Findroid skip explicit `Fields` for
/// list calls; we ask for the minimum extras needed to drive the
/// MediaItem mapper:
///  - `RecursiveItemCount`/`ChildCount` for series leaf count
///  - `UserData` is included in defaults but pinned for safety
///  - `PremiereDate` for sort-by-release-date and episode metadata
///  - `OriginalTitle`/`SortName` for sort + alphabetised display
///  - `Overview` so list rows can show their description
///
/// Heavier fields (`MediaSources`, `People`, `Genres`, `Studios`,
/// `Taglines`, `ProviderIds`, `Chapters`) stay in [_detailFields] — together
/// they added seconds to large-library pages on small home servers.
///
/// `Tags` moved back in here (it used to live with the heavier fields above)
/// to drive the media-source overlay badges (stream/local) on grid cards —
/// live-measured against a real 731-item library with/without it and found
/// no measurable difference (106-142ms vs 111-121ms), unlike the fields it's
/// still grouped with above.
const _browseFields = 'RecursiveItemCount,ChildCount,UserData,PremiereDate,OriginalTitle,SortName,Overview,Tags';

/// Existing episode-row requests can show Plex-style quality labels when the
/// response includes `MediaSources`. Keep this off broad library/search/latest
/// queries because it is the heaviest item field Jellyfin returns.
const _episodeRowFields = '$_browseFields,MediaSources';

/// Folder-tree field set for MEDIA children. The tree renders
/// title/thumb/watch state plus default dto fields (year, runtime, ratings);
/// it deliberately skips `RecursiveItemCount`/`ChildCount` — per-item COUNT
/// queries the server runs for every folder/series row, which made large
/// folder listings very slow — and `Overview`, which the tree never shows.
/// Jellyfin web's folder view requests none of them either. The unwatched
/// badge survives via `UserData.UnplayedItemCount`
/// ([MediaItem.unwatchedCount] fallback).
const _folderBrowseFields = 'UserData,PremiereDate,OriginalTitle,SortName';

/// Folder-tree field set for FILESYSTEM FOLDER children, which render only
/// their name. Queried with `EnableUserData=false`: user data on a folder dto
/// makes the server compute a recursive unplayed count per folder, by far the
/// dominant cost of folder browsing (see [_fetchFolderChildren]).
const _folderRowFields = 'SortName';

/// Even slimmer set used by [fetchClientSideEpisodeQueue]. Queue rows
/// only need title, thumbnail (`ImageTags['Primary']`), season/episode
/// index, watched state, and the air date that drives the watch order.
/// Title + indices come back without any `Fields` request; we ask for
/// `UserData` (watched indicator) and `PremiereDate` (air-date sort, so
/// Specials interleave — see [compareEpisodesByWatchOrder]). Drops
/// `Overview` etc. so even a thousand-episode shounen show fits in one
/// response.
const _queueFields = 'UserData,PremiereDate';

/// Page size for [fetchClientSideEpisodeQueue]. Keeps each server response
/// bounded while still returning the full series queue.
const _episodeQueuePageSize = 200;

/// How many recently played episodes to scan when stamping `/Shows/NextUp`
/// rows with their series' last-watched date (see [_attachSeriesLastPlayed]).
/// Mirrors [_episodeQueuePageSize]; covers far more distinct series than the
/// Next Up list ever returns, while keeping the response bounded.
const _continueWatchingSeriesLookback = 200;

const _childrenPageSize = 500;
const _pagedListPageSize = 200;
const _playableDescendantTypes = 'Movie,Episode';
const _playableFolderDescendantTypes = 'Movie,Episode,Video,MusicVideo';
const _episodeOrderQueryParameters = {
  'SortBy': 'ParentIndexNumber,IndexNumber,SortName',
  'SortOrder': 'Ascending,Ascending,Ascending',
};

/// Sort params for [_JellyfinBrowseMethods.fetchClientSideEpisodeQueuePage]
/// (BACKLOG-B3) — unlike [_episodeOrderQueryParameters] (season/episode
/// number order, only used where the client re-sorts the full result
/// afterward anyway), a *windowed* fetch has no complete list to re-sort, so
/// the server's own order is what ships. A live-server comparison against a
/// real series with Specials confirmed this sort matches
/// [compareEpisodesByWatchOrder] exactly — see BACKLOG-B3.
const _episodeWatchOrderQueryParameters = {'SortBy': 'PremiereDate', 'SortOrder': 'Ascending'};

bool _isJellyfinFolderDto(Map<String, dynamic> item) {
  final type = (item['Type'] as String?)?.toLowerCase();
  return type == 'folder' || type == 'collectionfolder' || (type == null && item['IsFolder'] == true);
}

String _jellyfinFolderSortName(Map<String, dynamic> item) {
  final raw = item['SortName'] as String? ?? item['Name'] as String? ?? '';
  return raw.toLowerCase();
}

int _fallbackPageTotal({required int offset, required int itemCount, int? requestedSize}) {
  if (requestedSize == null || requestedSize <= 0 || itemCount < requestedSize) {
    return offset + itemCount;
  }
  return offset + itemCount + 1;
}

/// `/Items/Filters` is a legacy unpaged endpoint; keep failures isolated from
/// the paged Browse tab so very large libraries can still open.
const _filtersTimeout = Duration(seconds: 8);

/// Full field set for the detail screen and the resume / next-up
/// pre-fetch paths. Mirrors what the Jellyfin web detail view requests,
/// with one deliberate exception: `People` is NOT included here — see the
/// note above [_JellyfinBrowseMethods.fetchCast].
const _detailFields =
    'Overview,Genres,Studios,ProductionLocations,Tags,Taglines,DateCreated,DateLastSaved,'
    'PremiereDate,RecursiveItemCount,ChildCount,UserData,MediaSources,OriginalTitle,SortName,'
    // ParentId: BACKLOG-Y28 follow-up (2026-09-27, real device report) —
    // confirmed via a live raw-JSON debug print that this server omits
    // `ParentId` (and `ParentLibraryId`) from `/Items?Ids=` responses
    // unless explicitly requested here, even though it's used elsewhere as
    // an always-present base property. Without it, `MediaItem.libraryId`
    // (see jellyfin_mappers.dart) stays null for a top-level item, which
    // silently broke the genre/studio chip tap-through on this screen (it
    // needs a real library id to open `CategoryBrowseScreen`).
    'ParentId,'
    // Chapters: Jellyfin returns them at the item level; the playback
    // init flow plucks `raw['Chapters']` and feeds the seek-bar tick UI.
    'Chapters,'
    // Trickplay: per-resolution sprite-sheet manifest. The scrub-thumbnail
    // loader reads `raw['Trickplay']` and computes tile URLs from it.
    'Trickplay,'
    // ProviderIds carries Tmdb/Imdb/Tvdb keys — required for Trakt + the
    // unified tracker coordinator to scrobble Jellyfin items without
    // any extra round-trip.
    'ProviderIds';

mixin _JellyfinBrowseMethods on MediaServerCacheMixin {
  JellyfinConnection get connection;
  FailoverHttpClient get _http;
  MediaItem? _mapItem(Map<String, dynamic> json);
  List<MediaItem> _mapItems(Iterable<Map<String, dynamic>> items);

  // BACKLOG-D15: lazily-built, in-memory TMDB-id indexes for
  // [findByTmdbId] — one full library fetch per media kind, kept for the
  // lifetime of this client rather than persisted (see [TmdbLookupClient]'s
  // doc comment for why this can't just be a server-side filter).
  // Futures, not maps: every lookup that arrives while the index is still
  // loading shares the one fetch (a device log showed a dozen concurrent
  // whole-library fetches, 3-7s each, before the first finished). A failed
  // fetch is dropped so the next lookup retries.
  Future<Map<int, MediaItem>>? _movieTmdbIndex;
  Future<Map<int, MediaItem>>? _showTmdbIndex;

  // Endpoint conventions follow what the official Jellyfin Kotlin SDK
  // generates (cross-checked against the Findroid client). The SDK mixes
  // `/Users/{userId}/...` for "user library" / "views" / "latest" / "single
  // item" calls and `/Items?userId=...` for the generic list and resume
  // endpoints. We mirror that exactly so requests hash the same way against
  // proxy rules and rate limiters as a stock Jellyfin app.

  @override
  Future<List<MediaLibrary>> fetchLibraries() async {
    final response = await _http.get('/Users/${_segment(connection.userId)}/Views');
    throwIfHttpError(response);
    final items = _itemsArray(response.data);
    // Jellyfin surfaces the user's collection (BoxSet) and playlist roots as
    // top-level views. We expose those as per-library tabs instead of
    // standalone library entries — matches the Plex shape and avoids
    // duplicating the same data in two navigation slots.
    return items
        .where((view) {
          final ct = (view['CollectionType'] as String?)?.toLowerCase();
          return ct != 'boxsets' && ct != 'playlists';
        })
        .map((view) => JellyfinMappers.library(view, serverId: serverId, serverName: serverName))
        .whereType<MediaLibrary>()
        .toList();
  }

  /// BACKLOG-P7: the latest [limit] items server-wide carrying [tag]
  /// (Jellyfin's `Tags` query param — OR logic when pipe-delimited, exact
  /// match for the single-tag case this is used for), optionally restricted
  /// to [includeItemTypes] (`Movie`/`Series`, or `null` for no restriction —
  /// this is what makes a single configured tag automatically show only
  /// movies under a movie library's row and only shows under a TV library's
  /// row, without the caller needing to know which). No `ParentId` — this is
  /// a genuinely server-wide scan, same shape as `fetchAllTaggedBoxSets`/
  /// `fetchAllTaggedPlaylists`.
  Future<List<MediaItem>> fetchLatestItemsByTag(
    String tag, {
    String? includeItemTypes,
    String? parentId,
    int limit = defaultHubPreviewLimit,
    AbortController? abort,
  }) async {
    final response = await _http.get(
      '/Items',
      queryParameters: {
        'userId': connection.userId,
        'Tags': tag,
        'Recursive': 'true',
        'SortBy': 'DateCreated',
        'SortOrder': 'Descending',
        'Limit': limit.toString(),
        if (includeItemTypes != null) 'IncludeItemTypes': includeItemTypes,
        if (parentId != null) 'ParentId': parentId,
        'Fields': _browseFields,
        ...jellyfinImageQueryParameters,
      },
      abort: abort,
    );
    throwIfHttpError(response);
    return _mapItems(_itemsArray(response.data));
  }

  @override
  Future<LibraryPage<MediaItem>> fetchLibraryContent(
    String libraryId,
    LibraryQuery query, {
    AbortController? abort,
  }) async {
    final translator = JellyfinLibraryQueryTranslator(
      userId: connection.userId,
      parentId: libraryId,
      fields: _browseFields,
    );
    final params = translator.toQueryParameters(query);

    final response = await _http.get('/Items', queryParameters: params, abort: abort);
    throwIfHttpError(response);
    final data = response.data;
    final items = _itemsArray(data);
    final rawTotal = data is Map<String, dynamic> ? data['TotalRecordCount'] : null;
    final total = rawTotal is int
        ? rawTotal
        : _fallbackPageTotal(offset: query.offset, itemCount: items.length, requestedSize: query.limit);
    return LibraryPage<MediaItem>(items: _mapItems(items), totalCount: total, offset: query.offset);
  }

  /// Jellyfin's `/Items/Filters` returns Genres / OfficialRatings / Tags /
  /// Categories + values from `/Items/Filters` in a single call. The unwatched
  /// boolean is synthetic because Jellyfin exposes it as an `/Items` query
  /// filter, not a filter-listing category. Keys are translated to Plex's
  /// filter naming so the existing filter-param map round-trips through
  /// `_buildFilterParams` unchanged; the synthesised `MediaFilter.key` is
  /// prefixed `jellyfin:` so FiltersBottomSheet can recognise it as cached and
  /// skip the per-category value fetch.
  @override
  Future<LibraryFilterResult> fetchLibraryFiltersWithValues(String libraryId) async {
    final filters = <MediaFilter>[
      MediaFilter(
        filter: 'unwatched',
        filterType: 'boolean',
        key: 'jellyfin:unwatched',
        title: t.libraries.filterCategories.unwatched,
        type: 'filter',
      ),
      MediaFilter(
        filter: 'favorite',
        filterType: 'boolean',
        key: 'jellyfin:favorite',
        title: t.libraries.filterCategories.favorites,
        type: 'filter',
      ),
    ];
    final data = await _safeFetchFilterPayload(libraryId);
    if (data == null) return LibraryFilterResult(filters: filters, cachedValues: const {});
    List<String> stringList(Object? raw) {
      if (raw is! List) return const [];
      return raw.whereType<String>().where((s) => s.isNotEmpty).toList();
    }

    final raw = <String, List<String>>{
      'genre': stringList(data['Genres']),
      'contentRating': stringList(data['OfficialRatings']),
      'tag': stringList(data['Tags']),
      'year': (data['Years'] is List)
          ? (data['Years'] as List).whereType<num>().map((y) => y.toInt().toString()).toList()
          : const <String>[],
    };

    const order = ['genre', 'year', 'contentRating', 'tag'];
    final titles = {
      'genre': t.libraries.filterCategories.genre,
      'year': t.libraries.filterCategories.year,
      'contentRating': t.libraries.filterCategories.contentRating,
      'tag': t.libraries.filterCategories.tag,
    };
    final values = <String, List<MediaFilterValue>>{};
    for (final key in order) {
      final entries = raw[key];
      if (entries == null || entries.isEmpty) continue;
      filters.add(
        MediaFilter(filter: key, filterType: 'string', key: 'jellyfin:$key', title: titles[key] ?? key, type: 'filter'),
      );
      final sorted = List<String>.from(entries);
      if (key == 'year') {
        sorted.sort((a, b) => (int.tryParse(b) ?? 0).compareTo(int.tryParse(a) ?? 0));
      } else {
        sorted.sort();
      }
      values[key] = sorted.map((v) => MediaFilterValue(key: v, title: v)).toList();
    }
    return LibraryFilterResult(filters: filters, cachedValues: values);
  }

  Future<Map<String, dynamic>?> _safeFetchFilterPayload(String libraryId) async {
    try {
      final response = await _http.get(
        '/Items/Filters',
        // Empty libraryId = across every library (a person's titles).
        queryParameters: {'userId': connection.userId, if (libraryId.isNotEmpty) 'ParentId': libraryId},
        timeout: _filtersTimeout,
      );
      throwIfHttpError(response);
      final data = response.data;
      return data is Map<String, dynamic> ? data : null;
    } on MediaServerHttpException catch (e, st) {
      if (!e.isTransient) rethrow;
      appLogger.w('JellyfinClient: /Items/Filters timed out (filters disabled)', error: e, stackTrace: st);
      return null;
    }
  }

  /// Jellyfin has no `/sorts` listing endpoint, so this returns a hardcoded
  /// list based on the broad sort set Streamyfin exposes. Keys remain
  /// backend-neutral where Scrunchee already had saved preferences (`rating`,
  /// `lastViewedAt`, …); [JellyfinLibraryQueryTranslator] maps them to
  /// Jellyfin's `SortBy`/`SortOrder` at request time.
  @override
  Future<List<MediaSort>> fetchSortOptions(String libraryId, {String? libraryType}) async {
    final sorts = [
      MediaSort(key: 'title', descKey: 'title:desc', title: t.libraries.sortLabels.title, defaultDirection: 'asc'),
      MediaSort(
        key: 'rating',
        descKey: 'rating:desc',
        title: t.libraries.sortLabels.communityRating,
        defaultDirection: 'desc',
      ),
      MediaSort(
        key: 'criticRating',
        descKey: 'criticRating:desc',
        title: t.libraries.sortLabels.criticRating,
        defaultDirection: 'desc',
      ),
      MediaSort(
        key: 'addedAt',
        descKey: 'addedAt:desc',
        title: t.libraries.sortLabels.dateAdded,
        defaultDirection: 'desc',
      ),
      MediaSort(
        key: 'lastViewedAt',
        descKey: 'lastViewedAt:desc',
        title: t.libraries.sortLabels.datePlayed,
        defaultDirection: 'desc',
      ),
      MediaSort(
        key: 'viewCount',
        descKey: 'viewCount:desc',
        title: t.libraries.sortLabels.playCount,
        defaultDirection: 'desc',
      ),
      MediaSort(
        key: 'productionYear',
        descKey: 'productionYear:desc',
        title: t.libraries.sortLabels.productionYear,
        defaultDirection: 'desc',
      ),
      MediaSort(
        key: 'runtime',
        descKey: 'runtime:desc',
        title: t.libraries.sortLabels.runtime,
        defaultDirection: 'desc',
      ),
      MediaSort(
        key: 'officialRating',
        descKey: 'officialRating:desc',
        title: t.libraries.sortLabels.officialRating,
        defaultDirection: 'asc',
      ),
      MediaSort(
        key: 'originallyAvailableAt',
        descKey: 'originallyAvailableAt:desc',
        title: t.libraries.sortLabels.premiereDate,
        defaultDirection: 'desc',
      ),
      MediaSort(
        key: 'startDate',
        descKey: 'startDate:desc',
        title: t.libraries.sortLabels.startDate,
        defaultDirection: 'asc',
      ),
      MediaSort(
        key: 'airTime',
        descKey: 'airTime:desc',
        title: t.libraries.sortLabels.airTime,
        defaultDirection: 'asc',
      ),
      MediaSort(key: 'studio', descKey: 'studio:desc', title: t.libraries.sortLabels.studio, defaultDirection: 'asc'),
      MediaSort(key: 'random', title: t.libraries.sortLabels.random, defaultDirection: 'asc'),
    ];

    if (libraryType?.toLowerCase() == 'show') {
      sorts.insert(
        4,
        MediaSort(
          key: 'episode.addedAt',
          descKey: 'episode.addedAt:desc',
          title: t.libraries.sortLabels.lastEpisodeDateAdded,
          defaultDirection: 'desc',
        ),
      );
    }

    return sorts;
  }

  /// Jellyfin internalisation of the Plex-style filter map → [LibraryQuery]
  /// translation. Routes through [fetchLibraryContent] so the
  /// [JellyfinLibraryQueryTranslator] handles the actual `/Items` query.
  ///
  /// [libraryKind] threads through so a "Shows" library returns Series rows
  /// rather than the recursive episode expansion Jellyfin would otherwise
  /// produce.
  @override
  Future<LibraryPage<MediaItem>> fetchLibraryPagedContent(
    String libraryId, {
    required LibraryQuery query,
    MediaKind? libraryKind,
    AbortController? abort,
  }) async {
    // [libraryKind] is only a fallback for library-default browsing. Explicit
    // grouping types on [query] (seasons/episodes) must keep priority.
    final effective = (query.kind == null && libraryKind != null && libraryKind != MediaKind.unknown)
        ? query.copyWith(kind: libraryKind)
        : query;
    return fetchLibraryContent(libraryId, effective, abort: abort);
  }

  /// Synthesised 27-letter alphabet — Jellyfin has no equivalent of Plex's
  /// `/firstCharacter` endpoint, so the UI treats the bar as a name-prefix
  /// filter instead of a scroll affordance. Each entry has `size: 1` so
  /// the alpha-jump helper renders it without trying to do offset math.
  @override
  Future<List<LibraryFirstCharacter>> fetchFirstCharacters(String libraryId, {Map<String, String>? filters}) async {
    const letters = [
      '#',
      'A',
      'B',
      'C',
      'D',
      'E',
      'F',
      'G',
      'H',
      'I',
      'J',
      'K',
      'L',
      'M',
      'N',
      'O',
      'P',
      'Q',
      'R',
      'S',
      'T',
      'U',
      'V',
      'W',
      'X',
      'Y',
      'Z',
    ];
    return [for (final l in letters) LibraryFirstCharacter(key: l, title: l, size: 1)];
  }

  /// Queue a metadata refresh for the library. Jellyfin treats a library
  /// view as an item, so we POST to `/Items/{id}/Refresh`. `FullRefresh`
  /// re-pulls metadata from configured providers; `replaceAllMetadata=false`
  /// preserves user edits — same UX as Plex's `refresh?force=1`.
  @override
  Future<void> refreshLibraryMetadata(String libraryId) async {
    final response = await _http.post(
      '/Items/${_segment(libraryId)}/Refresh',
      queryParameters: {
        'metadataRefreshMode': 'FullRefresh',
        'imageRefreshMode': 'Default',
        'replaceAllMetadata': 'false',
        'replaceAllImages': 'false',
      },
    );
    throwIfHttpError(response);
  }

  /// Jellyfin has no single-round-trip equivalent of Plex's
  /// `?includeOnDeck=1`. We approximate it for shows by chaining a second
  /// request to `/Shows/NextUp` filtered by `seriesId`. NextUp's defaults
  /// (`enableResumable=true`, `disableFirstEpisode=false`) match Plex
  /// OnDeck semantics: returns the resume episode when one exists, or S1E1
  /// when the user hasn't started. Movies and other kinds short-circuit.
  @override
  Future<({MediaItem? item, MediaItem? onDeckEpisode})> fetchItemWithOnDeck(String id) async {
    final item = await fetchItem(id);
    if (item == null || item.kind != MediaKind.show) {
      return (item: item, onDeckEpisode: null);
    }
    final nextUp = await _safeFetchItemsArray('/Shows/NextUp', {
      'seriesId': id,
      'userId': connection.userId,
      'Limit': '1',
      'Fields': _episodeRowFields,
      ...jellyfinImageQueryParameters,
    }, retry: _nextUpRetry);
    final onDeckEpisode = nextUp.isEmpty ? null : _mapItem(nextUp.first);
    return (item: item, onDeckEpisode: onDeckEpisode);
  }

  @override
  Future<MediaItem?> fetchItem(String id) async {
    // Cache key format preserved from the previous /Users/{userId}/Items/{id}
    // endpoint so already-cached offline rows keep resolving unchanged; the
    // actual HTTP request below now goes through a different endpoint (see
    // rationale below) — the key is just an identifier, not the URL.
    final cacheKey = '/Users/${_segment(connection.userId)}/Items/${_segment(id)}';
    // Contract:
    //   - 200 with a matching item → MediaItem
    //   - 200 with an empty Items array (unknown id) → null
    //   - 404 → null (defensive; the list endpoint below normally reports
    //     "not found" as an empty array rather than a 404, but this mirrors
    //     the previous endpoint's contract in case it ever does 404)
    //   - 401/403/5xx → throw [MediaServerHttpException] so the UI can
    //     surface "auth required" / "server unavailable". Falling back to
    //     a cached row here would mislead the user into thinking they're
    //     still connected — explicit cache reads belong to the offline path.
    //   - Pure transport errors (no HTTP response) → fall back to cached row
    //     when present, otherwise rethrow.
    //
    // Uses /Items?Ids={id} (the generic list endpoint, filtered to one id)
    // rather than /Users/{userId}/Items/{id} (the dedicated single-item
    // endpoint). A live-server comparison found the single-item route
    // consistently ~2.5-3x slower than the list endpoint when the request
    // carries a light field set (or none at all) — root cause on the
    // server side unconfirmed, but consistent across multiple items.
    //
    // Caveat found *after* switching: with the full [_detailFields] set
    // this app actually requests, that gap mostly disappears — a further
    // live comparison isolating field weight from endpoint choice on this
    // same /Items?Ids= endpoint found the People field alone accounts for
    // the large majority of the ~1s detail-fetch cost on a movie with 30
    // cast/crew (full fields ~1000ms vs. ~1000ms minus People ~225ms).
    // Chapters/Trickplay/MediaSources are minor by comparison. So this
    // switch is still a real, tested improvement for light-field callers
    // (e.g. anything not requesting People), but it does NOT fix the
    // detail-page's dominant latency — that needs a separate fix deferring
    // or shrinking the People field, not an endpoint change.
    if (isOfflineMode) {
      final cached = await cache.get(ServerId(cacheServerId), cacheKey);
      if (cached is Map<String, dynamic>) return _mapItem(cached);
      return null;
    }
    try {
      final response = await _http.get(
        '/Items',
        queryParameters: {
          'userId': connection.userId,
          'Ids': id,
          'Fields': _detailFields,
          ...jellyfinImageQueryParameters,
        },
      );
      throwIfHttpError(response);
      final items = _itemsArray(response.data);
      if (items.isEmpty) return null;
      final data = items.first;
      try {
        await cache.put(ServerId(cacheServerId), cacheKey, data);
      } catch (e, st) {
        appLogger.w('JellyfinClient.fetchItem cache write failed', error: e, stackTrace: st);
      }
      return _mapItem(data);
    } on MediaServerHttpException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    } catch (e) {
      // Transport-layer failure: socket error, DNS, TLS, etc. Try cache.
      appLogger.w('JellyfinClient.fetchItem network call failed', error: e);
      try {
        final cached = await cache.get(ServerId(cacheServerId), cacheKey);
        if (cached is Map<String, dynamic>) return _mapItem(cached);
      } catch (cacheError, st) {
        appLogger.w('JellyfinClient.fetchItem cache fallback failed', error: cacheError, stackTrace: st);
      }
      rethrow;
    }
  }

  /// Cast/crew for [itemId], fetched separately from [fetchItem] — see the
  /// note on [CastLazyLoadClient] for why. Deliberately no cache/offline
  /// fallback (unlike [fetchItem]): this is a lazily-triggered UI
  /// enhancement, not core item data, so a failure here should just leave
  /// the cast row empty rather than serving a stale cached cast list or
  /// surfacing an error to the user.
  @override
  Future<List<MediaRole>> fetchCast(String itemId) async {
    if (isOfflineMode) return const [];
    final response = await _http.get(
      '/Items',
      queryParameters: {'userId': connection.userId, 'Ids': itemId, 'Fields': 'People'},
    );
    throwIfHttpError(response);
    final items = _itemsArray(response.data);
    if (items.isEmpty) return const [];
    return JellyfinMappers.actors(items.first['People']) ?? const [];
  }

  @override
  Future<List<MediaItem>> fetchChildren(String parentId) => _fetchChildrenInternal(parentId);

  /// [fetchChildren] plus incremental delivery: [onPage] receives the
  /// accumulated items after each intermediate page of the generic
  /// direct-children query — never for single-page listings, the final page,
  /// or the single-shot seasons response.
  Future<List<MediaItem>> _fetchChildrenInternal(
    String parentId, {
    void Function(List<MediaItem> itemsSoFar)? onPage,
  }) async {
    // Cache keys include userId so two users on the same server don't share
    // per-user UserData (watched state) baked into the response.
    final seasonsKey = '/Shows/$parentId/Seasons?userId=${connection.userId}';
    final childrenKey = '/Items?ParentId=$parentId&userId=${connection.userId}';

    if (isOfflineMode) {
      final cachedSeasons = await cache.get(ServerId(cacheServerId), seasonsKey);
      if (cachedSeasons != null) {
        final items = _itemsArray(cachedSeasons);
        if (items.isNotEmpty) return _mapItems(items);
      }
      final cachedChildren = await cache.get(ServerId(cacheServerId), childrenKey);
      if (cachedChildren != null) {
        return _mapItems(_itemsArray(cachedChildren));
      }
      return const [];
    }

    // For a series, the direct children are SEASONS (not the recursive
    // episode expansion). Match Findroid: showsApi.getSeasons(seriesId)
    // → /Shows/{seriesId}/Seasons. If the parent isn't a series this
    // returns an empty list (or 404), so we fall through.
    try {
      final seasons = await _http.get(
        '/Shows/${_segment(parentId)}/Seasons',
        queryParameters: {'userId': connection.userId, 'Fields': _browseFields, ...jellyfinImageQueryParameters},
      );
      if (seasons.statusCode == 200) {
        final data = seasons.data;
        final items = _itemsArray(data);
        if (items.isNotEmpty && data is Map<String, dynamic>) {
          await cache.put(ServerId(cacheServerId), seasonsKey, data);
          return _mapItems(items);
        }
      }
    } on MediaServerHttpException {
      // Not a series — fall through to the generic ParentId query.
    }
    // Generic direct-children query: works for season → episodes,
    // collection → items, etc. Page it so large seasons/folders don't truncate
    // at Jellyfin's per-request limit.
    final allRaw = <Map<String, dynamic>>[];
    var startIndex = 0;
    int? totalRecordCount;
    while (totalRecordCount == null || startIndex < totalRecordCount) {
      final response = await _http.get(
        '/Items',
        queryParameters: {
          'userId': connection.userId,
          'ParentId': parentId,
          'Fields': _episodeRowFields,
          'StartIndex': '$startIndex',
          'Limit': '$_childrenPageSize',
          ..._episodeOrderQueryParameters,
          ...jellyfinImageQueryParameters,
        },
      );
      throwIfHttpError(response);
      final data = response.data;
      final page = _itemsArray(data);
      allRaw.addAll(page);
      if (data is Map<String, dynamic>) {
        final rawTotal = data['TotalRecordCount'];
        if (rawTotal is int) totalRecordCount = rawTotal;
      }
      if (page.isEmpty || page.length < _childrenPageSize) break;
      startIndex += page.length;
      if (onPage != null && (totalRecordCount == null || startIndex < totalRecordCount)) {
        onPage(_mapItems(allRaw));
      }
    }
    try {
      await cache.put(ServerId(cacheServerId), childrenKey, {'Items': allRaw, 'TotalRecordCount': allRaw.length});
    } catch (e, st) {
      appLogger.w('JellyfinClient.fetchChildren cache write failed', error: e, stackTrace: st);
    }
    return _mapItems(allRaw);
  }

  @override
  Future<LibraryPage<MediaItem>> fetchChildrenPage(
    String parentId, {
    int? start,
    int? size,
    AbortController? abort,
  }) async {
    final offset = start ?? 0;
    final pageSize = size ?? _pagedListPageSize;
    final seasonsKey = '/Shows/$parentId/Seasons?userId=${connection.userId}';
    final childrenKey = '/Items?ParentId=$parentId&userId=${connection.userId}';

    if (isOfflineMode) {
      final cachedSeasons = await cache.get(ServerId(cacheServerId), seasonsKey);
      if (cachedSeasons != null) {
        final allSeasons = _mapItems(_itemsArray(cachedSeasons));
        if (allSeasons.isNotEmpty) {
          final safeOffset = offset.clamp(0, allSeasons.length).toInt();
          final end = (safeOffset + pageSize).clamp(0, allSeasons.length).toInt();
          return LibraryPage<MediaItem>(
            items: allSeasons.sublist(safeOffset, end),
            totalCount: allSeasons.length,
            offset: offset,
          );
        }
      }
      final cached = await cache.get(ServerId(cacheServerId), childrenKey);
      final all = cached == null ? const <MediaItem>[] : _mapItems(_itemsArray(cached));
      final safeOffset = offset.clamp(0, all.length).toInt();
      final end = (safeOffset + pageSize).clamp(0, all.length).toInt();
      final pageItems = all.sublist(safeOffset, end);
      return LibraryPage<MediaItem>(items: pageItems, totalCount: all.length, offset: offset);
    }

    try {
      final seasons = await _http.get(
        '/Shows/${_segment(parentId)}/Seasons',
        queryParameters: {
          'userId': connection.userId,
          'StartIndex': offset.toString(),
          'Limit': pageSize.toString(),
          'EnableTotalRecordCount': 'true',
          'Fields': _browseFields,
          ...jellyfinImageQueryParameters,
        },
        abort: abort,
      );
      if (seasons.statusCode == 200) {
        final data = seasons.data;
        final items = _itemsArray(data);
        final rawTotal = data is Map<String, dynamic> ? data['TotalRecordCount'] : null;
        if (items.isNotEmpty || (rawTotal is int && rawTotal > 0)) {
          return _pagedMediaItems(data, offset: offset, requestedSize: pageSize);
        }
      }
    } on MediaServerHttpException {
      // Not a series — fall through to the generic ParentId query.
    }

    final response = await _http.get(
      '/Items',
      queryParameters: {
        'userId': connection.userId,
        'ParentId': parentId,
        'StartIndex': offset.toString(),
        'Limit': pageSize.toString(),
        'EnableTotalRecordCount': 'true',
        'Fields': _episodeRowFields,
        ..._episodeOrderQueryParameters,
        ...jellyfinImageQueryParameters,
      },
      abort: abort,
    );
    throwIfHttpError(response);
    return _pagedMediaItems(response.data, offset: offset, requestedSize: pageSize);
  }

  Future<LibraryPage<MediaItem>> fetchSeasonEpisodesPage(
    String seriesId,
    String seasonId, {
    int? start,
    int? size,
    AbortController? abort,
  }) async {
    if (isOfflineMode) {
      return fetchChildrenPage(seasonId, start: start, size: size, abort: abort);
    }

    final offset = start ?? 0;
    final pageSize = size ?? _pagedListPageSize;
    final response = await _http.get(
      '/Shows/${_segment(seriesId)}/Episodes',
      queryParameters: {
        'userId': connection.userId,
        'SeasonId': seasonId,
        'StartIndex': offset.toString(),
        'Limit': pageSize.toString(),
        'EnableTotalRecordCount': 'true',
        'IsMissing': 'false',
        'IsVirtualUnaired': 'false',
        'Fields': _episodeRowFields,
        ...jellyfinImageQueryParameters,
      },
      abort: abort,
    );
    throwIfHttpError(response);
    return _pagedMediaItems(response.data, offset: offset, requestedSize: pageSize);
  }

  /// Jellyfin folder browsing mirrors Jellyfin Web/Findroid/Swiftfin: query
  /// direct children of the library/folder with `Recursive=false`. This is
  /// distinct from [fetchLibraryContent], which intentionally recurses through
  /// a library to show metadata groupings like albums, artists, shows, etc.
  @override
  Future<List<MediaItem>> fetchLibraryFolders(String libraryId, {void Function(List<MediaItem> itemsSoFar)? onPage}) =>
      _fetchFolderChildren(libraryId, onPage: onPage);

  /// Contents of a Jellyfin folder. Kept separate from [fetchChildren] so the
  /// folder tree can use direct-child semantics even for music libraries —
  /// except for show/season rows, which surface as expandable folders in the
  /// tree but whose children come from the metadata hierarchy.
  ///
  /// [onPage] surfaces the accumulated items (server order) after each
  /// intermediate page so callers can render while pagination continues; it is
  /// never called for single-page listings or the final page (the returned
  /// list covers those).
  @override
  Future<List<MediaItem>> fetchFolderChildren(
    MediaItem folder, {
    String? libraryId,
    String? libraryTitle,
    void Function(List<MediaItem> itemsSoFar)? onPage,
  }) {
    if (folder.kind == MediaKind.show || folder.kind == MediaKind.season) {
      return _fetchChildrenInternal(folder.id, onPage: onPage);
    }
    return _fetchFolderChildren(folder.id, onPage: onPage);
  }

  /// Page through `/Items?ParentId=...&Recursive=false` with the given type
  /// filter. [onRawPage] receives the accumulated rows after each intermediate
  /// page (never for single-page listings or the final page).
  Future<List<Map<String, dynamic>>> _pageFolderQuery(
    String parentId,
    Map<String, String> typeParams,
    String fields, {
    void Function(List<Map<String, dynamic>> rowsSoFar)? onRawPage,
  }) async {
    final out = <Map<String, dynamic>>[];
    var startIndex = 0;
    int? totalRecordCount;
    while (totalRecordCount == null || startIndex < totalRecordCount) {
      final response = await _http.get(
        '/Items',
        queryParameters: {
          'userId': connection.userId,
          'ParentId': parentId,
          'Recursive': 'false',
          'StartIndex': '$startIndex',
          'Limit': '$_childrenPageSize',
          'EnableTotalRecordCount': 'true',
          'SortBy': 'SortName',
          'SortOrder': 'Ascending',
          'Fields': fields,
          ...typeParams,
          ...jellyfinImageQueryParameters,
        },
      );
      throwIfHttpError(response);
      final data = response.data;
      final page = _itemsArray(data);
      out.addAll(page);
      if (data is Map<String, dynamic>) {
        final rawTotal = data['TotalRecordCount'];
        if (rawTotal is int) totalRecordCount = rawTotal;
      }
      if (page.isEmpty || page.length < _childrenPageSize) break;
      startIndex += page.length;
      if (onRawPage != null && (totalRecordCount == null || startIndex < totalRecordCount)) {
        onRawPage(out);
      }
    }
    return out;
  }

  Future<List<MediaItem>> _fetchFolderChildren(
    String parentId, {
    void Function(List<MediaItem> itemsSoFar)? onPage,
  }) async {
    final cacheKey = '/Items?ParentId=$parentId&Recursive=false&userId=${connection.userId}';
    if (isOfflineMode) {
      final cached = await cache.get(ServerId(cacheServerId), cacheKey);
      return cached == null ? const [] : _mapItems(_itemsArray(cached));
    }

    // Two parallel queries split by type: attaching UserData to a folder dto
    // makes Jellyfin compute a recursive unplayed count PER FOLDER (measured
    // ~100-200ms each on a real 10.11 server — the dominant cost of folder
    // browsing), and the tree renders no watch state on plain folder rows.
    // Media children keep UserData: leaves resolve it with a cheap lookup and
    // series need it for the unwatched badge. Folders-then-media matches the
    // folders-first ordering the final sort below produces.
    List<Map<String, dynamic>>? folderRows;
    final foldersFuture = _pageFolderQuery(parentId, {
      'IncludeItemTypes': 'Folder,CollectionFolder',
      'EnableUserData': 'false',
    }, _folderRowFields).then((rows) => folderRows = rows);

    final mediaFuture = _pageFolderQuery(
      parentId,
      {'ExcludeItemTypes': 'Folder,CollectionFolder'},
      _folderBrowseFields,
      onRawPage: onPage == null
          ? null
          : (rowsSoFar) {
              // Only emit once the (typically single, fast) folders query has
              // landed so partial snapshots never reorder later.
              final folders = folderRows;
              if (folders == null) return;
              onPage(List<MediaItem>.unmodifiable(_mapItems([...folders, ...rowsSoFar])));
            },
    );

    final results = await Future.wait([foldersFuture, mediaFuture]);
    final allRaw = <Map<String, dynamic>>[...results[0], ...results[1]];

    allRaw.sort((a, b) {
      final folderRank = (_isJellyfinFolderDto(a) ? 0 : 1).compareTo(_isJellyfinFolderDto(b) ? 0 : 1);
      if (folderRank != 0) return folderRank;
      return _jellyfinFolderSortName(a).compareTo(_jellyfinFolderSortName(b));
    });

    try {
      await cache.put(ServerId(cacheServerId), cacheKey, {'Items': allRaw, 'TotalRecordCount': allRaw.length});
    } catch (e, st) {
      appLogger.w('JellyfinClient.fetchFolderChildren cache write failed', error: e, stackTrace: st);
    }
    return _mapItems(allRaw);
  }

  /// All directly-playable descendants of [parentId] (Movies + Episodes),
  /// recursively expanded. Used by the playback launcher so a collection
  /// containing a Series plays its episodes instead of the unplayable
  /// Series entry, and a playlist mixing both comes through the same path.
  /// Direct browsing keeps using [fetchChildren] / [fetchPlaylistItems]
  /// since those preserve the container shape (Series rows, PlaylistItemId).
  ///
  @override
  Future<List<MediaItem>> fetchPlayableDescendants(String parentId) {
    return _fetchAllPlayableDescendants(parentId, includeItemTypes: _playableDescendantTypes);
  }

  /// Playable video descendants for a folder browse row. This includes
  /// Jellyfin's generic `Video` / `MusicVideo` kinds for home-video libraries,
  /// but deliberately excludes `Audio` so folder playback never starts music.
  Future<List<MediaItem>> fetchPlayableFolderDescendants(String parentId) {
    return _fetchAllPlayableDescendants(parentId, includeItemTypes: _playableFolderDescendantTypes);
  }

  /// Paged sibling of [fetchPlayableFolderDescendants] — lets folder
  /// Play/Shuffle start on page 0 instead of blocking on the whole folder.
  Future<LibraryPage<MediaItem>> fetchPlayableFolderDescendantsPage(
    String parentId, {
    int? start,
    int? size,
    AbortController? abort,
  }) {
    return _fetchPlayableDescendantsPage(
      parentId,
      start: start,
      size: size,
      abort: abort,
      includeItemTypes: _playableFolderDescendantTypes,
    );
  }

  Future<List<MediaItem>> _fetchAllPlayableDescendants(String parentId, {required String includeItemTypes}) async {
    final all = <MediaItem>[];
    var start = 0;
    while (true) {
      final page = await _fetchPlayableDescendantsPage(
        parentId,
        start: start,
        size: _pagedListPageSize,
        includeItemTypes: includeItemTypes,
      );
      if (page.items.isEmpty) break;
      all.addAll(page.items);
      start += page.items.length;
      if (start >= page.totalCount) break;
    }
    return all;
  }

  @override
  Future<LibraryPage<MediaItem>> fetchPlayableDescendantsPage(
    String parentId, {
    int? start,
    int? size,
    AbortController? abort,
  }) {
    return _fetchPlayableDescendantsPage(
      parentId,
      start: start,
      size: size,
      abort: abort,
      includeItemTypes: _playableDescendantTypes,
    );
  }

  Future<LibraryPage<MediaItem>> _fetchPlayableDescendantsPage(
    String parentId, {
    int? start,
    int? size,
    AbortController? abort,
    required String includeItemTypes,
  }) async {
    final offset = start ?? 0;
    final pageSize = size ?? _pagedListPageSize;
    final response = await _http.get(
      '/Items',
      queryParameters: {
        'userId': connection.userId,
        'ParentId': parentId,
        'Recursive': 'true',
        'IncludeItemTypes': includeItemTypes,
        'StartIndex': offset.toString(),
        'Limit': pageSize.toString(),
        'Fields': _episodeRowFields,
        ...jellyfinImageQueryParameters,
      },
      abort: abort,
    );
    throwIfHttpError(response);
    return _pagedMediaItems(response.data, offset: offset, requestedSize: pageSize);
  }

  /// All episodes of a series in the app's **aired watch order** — primarily by
  /// air date, so Specials interleave between regular episodes the way Plex's
  /// own play queue does — so the client-side next/previous queue matches
  /// streaming, downloads, and offline playback (#1416/#1414). The server sort
  /// ([_episodeOrderQueryParameters]) only keeps paging stable;
  /// [sortEpisodesByWatchOrder] then orders the assembled list, leaving a single
  /// definition of "episode order".
  ///
  /// Uses [_queueFields] (`UserData` + `PremiereDate`) instead of the full
  /// browse field set so the response stays small even for shows with thousands
  /// of episodes.
  ///
  /// Paged in [_episodeQueuePageSize] chunks so long-running shows still get
  /// a complete client-side next/previous queue without one huge response.
  @override
  Future<List<MediaItem>?> fetchClientSideEpisodeQueue(String seriesId) async {
    final all = <MediaItem>[];
    var startIndex = 0;
    int? totalRecordCount;

    while (totalRecordCount == null || startIndex < totalRecordCount) {
      final response = await _http.get(
        '/Shows/${_segment(seriesId)}/Episodes',
        queryParameters: {
          'userId': connection.userId,
          'Fields': _queueFields,
          'StartIndex': '$startIndex',
          'Limit': '$_episodeQueuePageSize',
          'IsMissing': 'false',
          'IsVirtualUnaired': 'false',
          ..._episodeOrderQueryParameters,
          ...jellyfinImageQueryParameters,
        },
      );
      throwIfHttpError(response);
      final data = response.data;
      final page = _mapItems(_itemsArray(data));
      all.addAll(page);
      if (data is Map<String, dynamic>) {
        final rawTotal = data['TotalRecordCount'];
        if (rawTotal is int) totalRecordCount = rawTotal;
      }
      if (page.length < _episodeQueuePageSize) break;
      startIndex += page.length;
    }

    // Server lists Specials first (ParentIndexNumber asc); reorder into the
    // shared aired watch order so online next/prev matches offline + downloads.
    sortEpisodesByWatchOrder(all);
    return all;
  }

  /// Single-page sibling of [fetchClientSideEpisodeQueue] (BACKLOG-B3),
  /// letting a caller fetch one window of a long-running series' episode
  /// list without walking the whole thing first. Sorted server-side by
  /// [_episodeWatchOrderQueryParameters] — verified against a live server to
  /// match [compareEpisodesByWatchOrder] exactly, including Specials
  /// interleaving, so a window's order can be trusted directly without a
  /// client-side re-sort. [EpisodeNavigationService] uses
  /// [estimateEpisodePosition] to center a window on an arbitrary episode
  /// without walking the whole series first — that estimate is approximate
  /// (excludes Specials from its running count), so treat [start] as "roughly
  /// here," not exact.
  @override
  Future<LibraryPage<MediaItem>> fetchClientSideEpisodeQueuePage(
    String seriesId, {
    int? start,
    int? size,
    AbortController? abort,
  }) async {
    final offset = start ?? 0;
    final pageSize = size ?? _episodeQueuePageSize;
    final response = await _http.get(
      '/Shows/${_segment(seriesId)}/Episodes',
      queryParameters: {
        'userId': connection.userId,
        'Fields': _queueFields,
        'StartIndex': '$offset',
        'Limit': '$pageSize',
        'IsMissing': 'false',
        'IsVirtualUnaired': 'false',
        ..._episodeWatchOrderQueryParameters,
        ...jellyfinImageQueryParameters,
      },
      abort: abort,
    );
    throwIfHttpError(response);
    return _pagedMediaItems(response.data, offset: offset, requestedSize: pageSize);
  }

  @override
  Future<List<MediaItem>> searchItems(String query, {int limit = 100}) async {
    final response = await _http.get(
      '/Items',
      queryParameters: {
        'userId': connection.userId,
        'SearchTerm': query,
        'Recursive': 'true',
        'Limit': limit.toString(),
        'IncludeItemTypes': 'Movie,Series,Episode',
        'Fields': _browseFields,
        ...jellyfinImageQueryParameters,
      },
    );
    throwIfHttpError(response);
    return _mapItems(_itemsArray(response.data));
  }

  /// UI-20: the ids [searchItems] would find for [query] inside one library.
  /// Jellyfin's search results don't say which library they are in (their
  /// `ParentId` is a folder), and `Ids=` with `ParentId=` doesn't filter
  /// either, so the screen asks each library the same search: ids only, no
  /// images, user data or total.
  Future<Set<String>> searchItemIdsInLibrary(
    String query, {
    required String libraryId,
    required String includeItemTypes,
    required int limit,
    AbortController? abort,
  }) async {
    final response = await _http.get(
      '/Items',
      queryParameters: {
        'userId': connection.userId,
        'SearchTerm': query,
        'ParentId': libraryId,
        'Recursive': 'true',
        'Limit': limit.toString(),
        'IncludeItemTypes': includeItemTypes,
        'EnableImages': 'false',
        'EnableUserData': 'false',
        'EnableTotalRecordCount': 'false',
      },
      abort: abort,
    );
    throwIfHttpError(response);
    return {
      for (final item in _itemsArray(response.data))
        if (item['Id'] case final String id) id,
    };
  }

  @override
  Future<LibraryPage<MediaItem>> searchItemsPage(String query, {int? start, int? size, AbortController? abort}) async {
    final offset = start ?? 0;
    final pageSize = size ?? 100;
    final response = await _http.get(
      '/Items',
      queryParameters: {
        'userId': connection.userId,
        'SearchTerm': query,
        'Recursive': 'true',
        'StartIndex': offset.toString(),
        'Limit': pageSize.toString(),
        'IncludeItemTypes': 'Movie,Series,Episode',
        'Fields': _browseFields,
        ...jellyfinImageQueryParameters,
      },
      abort: abort,
    );
    throwIfHttpError(response);
    return _pagedMediaItems(response.data, offset: offset, requestedSize: pageSize);
  }

  @override
  Future<LibraryPage<MediaItem>> fetchPersonMediaPage(
    String personId, {
    int? start,
    int? size,
    AbortController? abort,
  }) async {
    final offset = start ?? 0;
    final pageSize = size ?? _pagedListPageSize;
    final response = await _http.get(
      '/Items',
      queryParameters: {
        'userId': connection.userId,
        'PersonIds': personId,
        'IncludeItemTypes': 'Movie,Series',
        'Recursive': 'true',
        'StartIndex': offset.toString(),
        'Limit': pageSize.toString(),
        'Fields': _browseFields,
        'SortBy': 'PremiereDate,ProductionYear,SortName',
        'SortOrder': 'Descending,Descending,Ascending',
        'CollapseBoxSetItems': 'false',
        ...jellyfinImageQueryParameters,
      },
      abort: abort,
    );
    throwIfHttpError(response);
    return _pagedMediaItems(response.data, offset: offset, requestedSize: pageSize);
  }

  @override
  Future<List<MediaItem>> fetchRecentlyAdded({int limit = 50}) async {
    // Matches userLibraryApi.getLatestMedia in the Jellyfin SDK.
    final response = await _http.get(
      '/Users/${_segment(connection.userId)}/Items/Latest',
      queryParameters: {
        'Limit': limit.toString(),
        'Fields': _browseFields,
        'IncludeItemTypes': 'Movie,Series,Episode',
        ...jellyfinImageQueryParameters,
      },
    );
    throwIfHttpError(response);
    final data = response.data;
    // Latest returns a bare array, not an Items wrapper.
    if (data is List) {
      return _mapItems(data.whereType<Map<String, dynamic>>());
    }
    return _mapItems(_itemsArray(data));
  }

  @override
  Future<List<MediaItem>> fetchContinueWatching({int? count = 20}) async {
    final results = await Future.wait([
      _fetchItemsArray('/UserItems/Resume', {
        'userId': connection.userId,
        'Limit': ?count?.toString(),
        'Fields': _browseFields,
        'MediaTypes': 'Video',
        'Recursive': 'true',
        'EnableTotalRecordCount': 'false',
        ...jellyfinImageQueryParameters,
      }, retry: _continueWatchingRetry),
      _safeFetchItemsArray('/Shows/NextUp', {
        'userId': connection.userId,
        'Limit': ?count?.toString(),
        'Fields': _browseFields,
        'EnableResumable': 'false',
        'EnableTotalRecordCount': 'false',
        ...jellyfinImageQueryParameters,
      }, retry: _nextUpRetry),
    ]);

    return _mergeContinueWatchingAndNextUp(
      resume: _mapItems(results.first),
      nextUp: await _attachSeriesLastPlayed(_mapItems(results[1])),
      limit: count,
    );
  }

  @override
  Future<List<MediaHub>> fetchGlobalHubs({int limit = defaultHubPreviewLimit, bool includePlaybackHubs = true}) async {
    // Jellyfin doesn't expose a single "hubs" endpoint, so we synthesise the
    // home rows from Latest plus optional playback rows. The richer Plex Discover surface
    // is intentionally left untranslated — see ServerCapabilities.richHubs.
    final latestFuture = _safeFetchItemsArray('/Users/${_segment(connection.userId)}/Items/Latest', {
      'Limit': limit.toString(),
      'Fields': _browseFields,
      'IncludeItemTypes': 'Movie,Series,Episode',
      ...jellyfinImageQueryParameters,
    }, retry: _homeHubRetry);

    if (!includePlaybackHubs) {
      final latest = await latestFuture;
      return [
        JellyfinMappers.syntheticHub(
          mapItem: _mapItem,
          identifier: 'home.recent',
          title: t.discover.recentlyAdded,
          type: 'mixed',
          items: latest,
          previewLimit: limit,
          serverId: serverId,
          serverName: serverName,
        ),
      ].where((h) => h.items.isNotEmpty).toList();
    }

    final results = await Future.wait([
      latestFuture,
      _safeFetchItemsArray('/UserItems/Resume', {
        'userId': connection.userId,
        'Limit': limit.toString(),
        'Fields': _browseFields,
        'MediaTypes': 'Video',
        'Recursive': 'true',
        'EnableTotalRecordCount': 'false',
        ...jellyfinImageQueryParameters,
      }, retry: _homeHubRetry),
      _safeFetchItemsArray('/Shows/NextUp', {
        'userId': connection.userId,
        'Limit': limit.toString(),
        'Fields': _browseFields,
        'EnableResumable': 'false',
        'EnableTotalRecordCount': 'false',
        ...jellyfinImageQueryParameters,
      }, retry: _nextUpRetry),
    ]);

    return [
      JellyfinMappers.syntheticHub(
        mapItem: _mapItem,
        identifier: 'home.continue',
        title: t.discover.continueWatching,
        type: 'mixed',
        items: results[1],
        previewLimit: limit,
        serverId: serverId,
        serverName: serverName,
      ),
      JellyfinMappers.syntheticHub(
        mapItem: _mapItem,
        identifier: 'home.nextup',
        title: t.discover.nextUp,
        type: 'episode',
        items: results[2],
        previewLimit: limit,
        serverId: serverId,
        serverName: serverName,
      ),
      JellyfinMappers.syntheticHub(
        mapItem: _mapItem,
        identifier: 'home.recent',
        title: t.discover.recentlyAdded,
        type: 'mixed',
        items: results.first,
        previewLimit: limit,
        serverId: serverId,
        serverName: serverName,
      ),
    ].where((h) => h.items.isNotEmpty).toList();
  }

  @override
  Future<List<MediaHub>> fetchLibraryHubs(
    String libraryId, {
    required String libraryName,
    int limit = defaultHubPreviewLimit,
    bool includePlaybackHubs = true,
    MediaKind? libraryKind,
  }) async {
    // Mirror the Jellyfin web client's per-library "Suggestions" tab:
    // Continue Watching + Next Up (TV libraries) + Recently Added.
    //
    // Issued in parallel so the recommended tab loads in one round-trip.
    // When the caller knows the library kind, skip NextUp for movie libraries;
    // Jellyfin can otherwise spend time scanning TV state only to return [].
    final latestFuture = _safeFetchItemsArray('/Users/${_segment(connection.userId)}/Items/Latest', {
      'Limit': limit.toString(),
      'ParentId': libraryId,
      'Fields': _browseFields,
      ...jellyfinImageQueryParameters,
    }, retry: _libraryHubRetry);

    if (!includePlaybackHubs) {
      final latest = await latestFuture;
      return [
        JellyfinMappers.syntheticHub(
          mapItem: _mapItem,
          identifier: 'library.$libraryId.recent',
          title: t.discover.recentlyAddedIn(library: libraryName),
          type: 'mixed',
          items: latest,
          previewLimit: limit,
          serverId: serverId,
          serverName: serverName,
        ),
      ].where((h) => h.items.isNotEmpty).toList();
    }

    final includeNextUp = libraryKind == null || libraryKind == MediaKind.show;
    final results = await Future.wait([
      latestFuture,
      _safeFetchItemsArray('/UserItems/Resume', {
        'userId': connection.userId,
        'ParentId': libraryId,
        'Limit': limit.toString(),
        'Fields': _browseFields,
        'MediaTypes': 'Video',
        'Recursive': 'true',
        'EnableTotalRecordCount': 'false',
        ...jellyfinImageQueryParameters,
      }, retry: _libraryHubRetry),
      includeNextUp
          ? _safeFetchItemsArray('/Shows/NextUp', {
              'userId': connection.userId,
              'ParentId': libraryId,
              'Limit': limit.toString(),
              'Fields': _browseFields,
              'EnableResumable': 'false',
              'EnableTotalRecordCount': 'false',
              ...jellyfinImageQueryParameters,
            }, retry: _nextUpRetry)
          : Future.value(const <Map<String, dynamic>>[]),
    ]);

    return [
      JellyfinMappers.syntheticHub(
        mapItem: _mapItem,
        identifier: 'library.$libraryId.continue',
        title: t.discover.continueWatchingIn(library: libraryName),
        type: 'mixed',
        items: results[1],
        previewLimit: limit,
        serverId: serverId,
        serverName: serverName,
      ),
      JellyfinMappers.syntheticHub(
        mapItem: _mapItem,
        identifier: 'library.$libraryId.nextup',
        title: t.discover.nextUpIn(library: libraryName),
        type: 'episode',
        items: results[2],
        previewLimit: limit,
        serverId: serverId,
        serverName: serverName,
      ),
      JellyfinMappers.syntheticHub(
        mapItem: _mapItem,
        identifier: 'library.$libraryId.recent',
        title: t.discover.recentlyAddedIn(library: libraryName),
        type: 'mixed',
        items: results.first,
        previewLimit: limit,
        serverId: serverId,
        serverName: serverName,
      ),
    ].where((h) => h.items.isNotEmpty).toList();
  }

  /// How many "Because you watched…" style rows a movie library's
  /// Recommended tab asks Jellyfin for (UI-17).
  static const int movieRecommendationCategories = 3;

  /// UI-17: the rows a movie library's Recommended tab adds after Recently
  /// added, which had been its only row: Jellyfin's own recommendations
  /// ("Because you watched…", "Starring…", "Directed by…", as its web client
  /// shows them), then Unwatched, Top rated and Favourites. Only the
  /// Recommended tab asks for these; Home's library rows don't change.
  /// Best-effort: a row whose request fails, or that has nothing in it, is
  /// left out. Reads only.
  Future<List<MediaHub>> fetchMovieLibrarySuggestionHubs(
    String libraryId, {
    required String libraryName,
    int limit = defaultHubPreviewLimit,
  }) async {
    final results = await Future.wait([
      _safeFetchItemsArray('/Movies/Recommendations', {
        'userId': connection.userId,
        'ParentId': libraryId,
        'CategoryLimit': movieRecommendationCategories.toString(),
        'ItemLimit': limit.toString(),
        'Fields': _browseFields,
        ...jellyfinImageQueryParameters,
      }, retry: _suggestionsRetry),
      for (final tail in const ['unwatched', 'toprated', 'favourites'])
        _safeFetchItemsArray(
          '/Items',
          _movieSuggestionQuery(tail, libraryId: libraryId, start: 0, limit: limit, forRow: true),
          retry: _suggestionsRetry,
        ),
    ]);

    final similar = await _similarFilmCandidates(results.first, libraryId: libraryId);
    final recommendations = <MediaHub>[];
    final shown = <Object?>{};
    for (final (index, category) in results.first.indexed) {
      final title = _recommendationTitle(category);
      final serverItems = category['Items'];
      if (title == null || serverItems is! List) continue;
      var items = serverItems.whereType<Map<String, dynamic>>().toList();
      if (_isSimilarCategory(category)) {
        // No film on two of these rows. When our own search found nothing,
        // the server's list stands in, less what is already shown.
        final own = similar[category['CategoryId']] ?? const [];
        items = [
          for (final item in own.isEmpty ? items : own)
            if (!shown.contains(item['Id'])) item,
        ].take(limit).toList();
      }
      shown.addAll(items.map((item) => item['Id']));
      recommendations.add(
        JellyfinMappers.syntheticHub(
          mapItem: _mapItem,
          // No previewLimit: Jellyfin can't page one category, so "View all"
          // opens the titles already here.
          identifier: 'library.$libraryId.$index.suggested',
          title: title,
          type: 'movie',
          items: items,
          serverId: serverId,
          serverName: serverName,
        ),
      );
    }

    MediaHub row(String tail, String title, List<Map<String, dynamic>> items) => JellyfinMappers.syntheticHub(
      mapItem: _mapItem,
      identifier: 'library.$libraryId.$tail',
      title: title,
      type: 'movie',
      items: items,
      previewLimit: limit,
      serverId: serverId,
      serverName: serverName,
    );

    return [
      ...recommendations,
      row('unwatched', t.discover.unwatchedIn(library: libraryName), results[1]),
      row('toprated', t.discover.topRatedIn(library: libraryName), results[2]),
      row('favourites', t.discover.favouritesIn(library: libraryName), results[3]),
    ].where((h) => h.items.isNotEmpty).toList();
  }

  static bool _isSimilarCategory(Map<String, dynamic> category) => switch (category['RecommendationType']) {
    'SimilarToRecentlyPlayed' || 'SimilarToLikedItem' => true,
    _ => false,
  };

  /// How many films to rank for one "Because you watched…" row.
  static const int _similarCandidates = 100;

  /// Films like each "Because you watched/liked…" film, by its id (the
  /// category's `CategoryId`), those sharing the most genres first.
  ///
  /// Jellyfin 10.11 no longer compares anything for these rows: every one of
  /// them holds the same films, whatever it is named after. So the app looks
  /// for films of the same genres itself. Best-effort: a film whose request
  /// fails, or that has no genres, is left out of the result.
  Future<Map<String, List<Map<String, dynamic>>>> _similarFilmCandidates(
    List<Map<String, dynamic>> categories, {
    required String libraryId,
  }) async {
    final ids = {
      for (final category in categories)
        if (_isSimilarCategory(category))
          if (category['CategoryId'] case final String id when id.isNotEmpty) id,
    };
    if (ids.isEmpty) return const {};
    final films = await _safeFetchItemsArray('/Items', {
      'userId': connection.userId,
      'Ids': ids.join(','),
      'Fields': 'Genres',
      'EnableTotalRecordCount': 'false',
    }, retry: _suggestionsRetry);

    Set<String> genresOf(Map<String, dynamic> film) => switch (film['Genres']) {
      final List genres => genres.whereType<String>().toSet(),
      _ => const {},
    };

    final result = <String, List<Map<String, dynamic>>>{};
    await Future.wait([
      for (final film in films)
        if (film['Id'] case final String id when ids.contains(id) && genresOf(film).isNotEmpty)
          () async {
            final genres = genresOf(film);
            final candidates = await _safeFetchItemsArray('/Items', {
              'userId': connection.userId,
              'ParentId': libraryId,
              'IncludeItemTypes': 'Movie',
              'Recursive': 'true',
              // Any of these genres.
              'Genres': genres.join('|'),
              'SortBy': 'Random',
              'Limit': _similarCandidates.toString(),
              'Fields': '$_browseFields,Genres',
              'EnableTotalRecordCount': 'false',
              ...jellyfinImageQueryParameters,
            }, retry: _suggestionsRetry);
            // Shared genres out of all genres either film has, so a film
            // tagged with everything doesn't match everything.
            double likeness(Map<String, dynamic> other) {
              final others = genresOf(other);
              return genres.intersection(others).length / genres.union(others).length;
            }

            result[id] = [
              for (final other in candidates)
                if (other['Id'] != id) other,
            ]..sort((a, b) => likeness(b).compareTo(likeness(a)));
          }(),
    ]);
    return result;
  }

  /// The heading Jellyfin's web client gives a recommendation category; null
  /// for a kind it doesn't name (the row is left out).
  static String? _recommendationTitle(Map<String, dynamic> category) {
    final name = category['BaselineItemName'];
    if (name is! String || name.isEmpty) return null;
    return switch (category['RecommendationType']) {
      'SimilarToRecentlyPlayed' => t.discover.becauseYouWatched(title: name),
      'SimilarToLikedItem' => t.discover.becauseYouLiked(title: name),
      'HasDirectorFromRecentlyPlayed' || 'HasLikedDirector' => t.discover.directedBy(name: name),
      'HasActorFromRecentlyPlayed' || 'HasLikedActor' => t.discover.starring(name: name),
      _ => null,
    };
  }

  /// The `/Items` query behind a movie library's Unwatched, Top rated and
  /// Favourites rows (UI-17), for the row and for its "View all" grid. The
  /// row shows unwatched films in a random order, to have something new to
  /// pick each visit; the grid lists them by name so its pages stay stable.
  /// Top rated leaves out films with no rating, and films released in the last
  /// six months ([topRatedReleasedBy]).
  Map<String, dynamic> _movieSuggestionQuery(
    String tail, {
    required String? libraryId,
    required int start,
    required int limit,
    required bool forRow,
  }) => {
    'userId': connection.userId,
    'ParentId': ?libraryId,
    'IncludeItemTypes': 'Movie',
    'Recursive': 'true',
    'StartIndex': start.toString(),
    'Limit': limit.toString(),
    'Fields': _browseFields,
    'EnableTotalRecordCount': forRow ? 'false' : 'true',
    ...switch (tail) {
      'unwatched' => {'Filters': 'IsUnplayed', 'SortBy': forRow ? 'Random' : 'SortName'},
      'toprated' => {
        'SortBy': 'CommunityRating,SortName',
        'SortOrder': 'Descending,Ascending',
        'MinCommunityRating': '1',
        'MaxPremiereDate': topRatedReleasedBy(DateTime.now()),
      },
      _ => {'Filters': 'IsFavorite', 'SortBy': 'SortName'},
    },
    ...jellyfinImageQueryParameters,
  };

  /// Re-run the synthetic hub query without the preview limit so the
  /// hub-detail screen can render the full list. Branches on the
  /// identifier emitted by [fetchGlobalHubs] / [fetchLibraryHubs]:
  /// `home.recent` / `library.{id}.recent` → Latest, `*.continue` → Resume,
  /// `*.nextup` → NextUp, and a movie library's `*.unwatched`, `*.toprated`
  /// and `*.favourites` → Items (UI-17). Unknown ids return an empty list.
  @override
  Future<List<MediaItem>> fetchMoreHubItems(String hubId, {int? limit}) async {
    try {
      final page = await fetchMoreHubItemsPage(hubId, start: 0, size: limit ?? 50);
      return page.items;
    } catch (e, st) {
      // A cancelled request says nothing about the hub's contents — let it
      // propagate so the caller classifies the fetch as disrupted, not empty.
      if (e is MediaServerHttpException && e.isCancellation) rethrow;
      appLogger.w('JellyfinClient: failed to fetch hub items for $hubId (treating as empty)', error: e, stackTrace: st);
      return const [];
    }
  }

  @override
  Future<LibraryPage<MediaItem>> fetchMoreHubItemsPage(
    String hubId, {
    int? start,
    int? size,
    AbortController? abort,
  }) async {
    final offset = start ?? 0;
    final pageSize = size ?? 50;
    final effectiveLimit = pageSize.toString();
    String? parentId;
    if (hubId.startsWith('library.')) {
      final rest = hubId.substring('library.'.length);
      final dot = rest.lastIndexOf('.');
      if (dot > 0) parentId = rest.substring(0, dot);
    }
    final tail = hubId.split('.').last;
    switch (tail) {
      case 'recent':
        // Jellyfin's Latest endpoint has a Limit but no StartIndex. Expose it
        // as one bounded page so callers don't infer endless fake pages.
        if (offset > 0) return LibraryPage<MediaItem>(items: const [], totalCount: offset, offset: offset);
        return _safeFetchMediaPage(
          '/Users/${_segment(connection.userId)}/Items/Latest',
          {
            'Limit': effectiveLimit,
            'Fields': _browseFields,
            if (parentId != null) 'ParentId': parentId else 'IncludeItemTypes': 'Movie,Series,Episode',
            ...jellyfinImageQueryParameters,
          },
          offset: offset,
          requestedSize: pageSize,
          singlePage: true,
          abort: abort,
        );
      case 'continue':
        return _safeFetchMediaPage(
          '/UserItems/Resume',
          {
            'userId': connection.userId,
            'StartIndex': offset.toString(),
            'Limit': effectiveLimit,
            'Fields': _browseFields,
            'Recursive': 'true',
            'EnableTotalRecordCount': 'true',
            if (parentId != null) 'ParentId': parentId else 'MediaTypes': 'Video',
            ...jellyfinImageQueryParameters,
          },
          offset: offset,
          requestedSize: pageSize,
          abort: abort,
        );
      case 'nextup':
        return _safeFetchMediaPage(
          '/Shows/NextUp',
          {
            'userId': connection.userId,
            'StartIndex': offset.toString(),
            'Limit': effectiveLimit,
            'Fields': _browseFields,
            'ParentId': ?parentId,
            'EnableResumable': 'false',
            'EnableTotalRecordCount': 'true',
            ...jellyfinImageQueryParameters,
          },
          offset: offset,
          requestedSize: pageSize,
          abort: abort,
        );
      case 'unwatched' || 'toprated' || 'favourites':
        // UI-17: a movie library's Unwatched, Top rated and Favourites rows.
        return _safeFetchMediaPage(
          '/Items',
          _movieSuggestionQuery(tail, libraryId: parentId, start: offset, limit: pageSize, forRow: false),
          offset: offset,
          requestedSize: pageSize,
          abort: abort,
        );
      default:
        return LibraryPage<MediaItem>(items: const [], totalCount: 0, offset: offset);
    }
  }

  Future<LibraryPage<MediaItem>> _safeFetchMediaPage(
    String path,
    Map<String, dynamic> queryParameters, {
    required int offset,
    required int requestedSize,
    bool singlePage = false,
    AbortController? abort,
  }) async {
    try {
      final response = await _http.get(path, queryParameters: queryParameters, abort: abort);
      throwIfHttpError(response);
      final data = response.data;
      final rawItems = data is List ? data.whereType<Map<String, dynamic>>().toList() : _itemsArray(data);
      final rawTotal = data is Map<String, dynamic> ? data['TotalRecordCount'] : null;
      final fallbackTotal = singlePage
          ? offset + rawItems.length
          : _fallbackPageTotal(offset: offset, itemCount: rawItems.length, requestedSize: requestedSize);
      return LibraryPage<MediaItem>(
        items: _mapItems(rawItems),
        totalCount: rawTotal is int ? rawTotal : fallbackTotal,
        offset: offset,
      );
    } catch (e, st) {
      appLogger.w('JellyfinClient: $path failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  LibraryPage<MediaItem> _pagedMediaItems(Object? data, {required int offset, required int requestedSize}) {
    final rawItems = _itemsArray(data);
    final rawTotal = data is Map<String, dynamic> ? data['TotalRecordCount'] : null;
    final fallbackTotal = _fallbackPageTotal(offset: offset, itemCount: rawItems.length, requestedSize: requestedSize);
    return LibraryPage<MediaItem>(
      items: _mapItems(rawItems),
      totalCount: rawTotal is int ? rawTotal : fallbackTotal,
      offset: offset,
    );
  }

  @override
  Future<List<MediaHub>> fetchRelatedHubs(String id, {int count = 10}) async {
    final response = await _http.get(
      '/Items/${_segment(id)}/Similar',
      queryParameters: {
        'userId': connection.userId,
        'Limit': count.toString(),
        'Fields': _browseFields,
        ...jellyfinImageQueryParameters,
      },
    );
    throwIfHttpError(response);
    return [
      JellyfinMappers.syntheticHub(
        mapItem: _mapItem,
        identifier: 'item.$id.similar',
        title: t.discover.moreLikeThis,
        type: 'mixed',
        items: _itemsArray(response.data),
        serverId: serverId,
        serverName: serverName,
      ),
    ].where((h) => h.items.isNotEmpty).toList();
  }

  /// Jellyfin exposes local trailers separately from special features. Combine
  /// both into Scrunchee's existing extras row, but keep remote/YouTube trailers
  /// out of scope because they are external URLs, not playable Jellyfin items.
  @override
  Future<List<MediaItem>> fetchExtras(String id) async {
    if (isOfflineMode) return const [];

    final results = await Future.wait([
      _safeFetchItemsArray('/Items/${_segment(id)}/LocalTrailers', {
        'userId': connection.userId,
        ...jellyfinImageQueryParameters,
      }),
      _safeFetchItemsArray('/Items/${_segment(id)}/SpecialFeatures', {
        'userId': connection.userId,
        ...jellyfinImageQueryParameters,
      }),
    ]);

    return _playableExtrasFromRaw(results.expand((items) => items));
  }

  List<MediaItem> _playableExtrasFromRaw(Iterable<Map<String, dynamic>> rawExtras) {
    final extras = <MediaItem>[];
    final seenIds = <String>{};

    for (final raw in rawExtras) {
      final item = _mapItem(raw);
      if (item == null || !item.kind.isVideo || !seenIds.add(item.id)) continue;
      extras.add(item);
    }

    return extras;
  }

  /// Jellyfin's `/Shows/NextUp` returns the *next* (unwatched) episode for each
  /// series, so those rows have no `LastPlayedDate` of their own and a Series DTO
  /// doesn't expose an aggregated one. To let the Continue Watching shelf
  /// interleave Next Up with resume items by recency, stamp each Next Up episode
  /// with its series' last-watched date, read from the most recently played
  /// episode of that series.
  Future<List<MediaItem>> _attachSeriesLastPlayed(List<MediaItem> nextUp) async {
    final pendingSeriesIds = <String>{
      for (final item in nextUp)
        if (item.kind == MediaKind.episode && item.lastViewedAt == null && item.grandparentId != null)
          item.grandparentId!,
    };
    if (pendingSeriesIds.isEmpty) return nextUp;

    // One lightweight pass over the most recently played episodes server-wide,
    // ordered DatePlayed-descending so the first time we see a series is its
    // newest play. We deliberately do NOT filter on the Played flag: Jellyfin's
    // own NextUp ranks series by MAX(LastPlayedDate) across every episode, and an
    // episode can carry a LastPlayedDate while Played==false (started but not
    // finished, or later marked unwatched). Filtering to IsPlayed would miss
    // those and leave such series un-dated. Null dates sort last, so the limit
    // still captures the genuinely-recent episodes; a series whose last play
    // falls beyond the window keeps a null date and degrades to its addedAt in
    // the sort — it would rank near the bottom anyway, being least-recent.
    final rawPlayed = await _safeFetchItemsArray('/Items', {
      'userId': connection.userId,
      'IncludeItemTypes': 'Episode',
      'Recursive': 'true',
      'SortBy': 'DatePlayed',
      'SortOrder': 'Descending',
      'Fields': _queueFields,
      'Limit': _continueWatchingSeriesLookback.toString(),
      'EnableImages': 'false',
      'EnableTotalRecordCount': 'false',
    });

    final lastPlayedBySeries = <String, int>{};
    for (final episode in _mapItems(rawPlayed)) {
      final seriesId = episode.grandparentId;
      final playedAt = episode.lastViewedAt;
      if (seriesId == null || playedAt == null) continue;
      if (!pendingSeriesIds.contains(seriesId)) continue;
      lastPlayedBySeries.putIfAbsent(seriesId, () => playedAt);
    }
    if (lastPlayedBySeries.isEmpty) return nextUp;

    return [
      for (final item in nextUp)
        if (item.lastViewedAt == null && lastPlayedBySeries[item.grandparentId] != null)
          item.copyWith(lastViewedAt: lastPlayedBySeries[item.grandparentId])
        else
          item,
    ];
  }

  /// Merge Jellyfin's two continue-watching sources into one recency-ordered
  /// shelf. Resume items are deduped first so an in-progress episode wins over
  /// the same series' Next Up entry, then the combined list is ordered by
  /// [MediaItem.recencySortKey] (matching `DataAggregationService`) before the
  /// limit is applied — so a recent Next Up episode is never starved by a long
  /// run of older resume items.
  List<MediaItem> _mergeContinueWatchingAndNextUp({
    required List<MediaItem> resume,
    required List<MediaItem> nextUp,
    required int? limit,
  }) {
    if (limit != null && limit <= 0) return const [];

    final merged = <MediaItem>[];
    final seenIds = <String>{};
    final seenSeriesIds = <String>{};

    // Resume first: first-wins dedup makes an in-progress episode beat the same
    // series' Next Up entry.
    for (final item in [...resume, ...nextUp]) {
      if (!seenIds.add(item.id)) continue;
      final seriesId = item.kind == MediaKind.episode ? item.grandparentId : null;
      if (seriesId != null && !seenSeriesIds.add(seriesId)) continue;
      merged.add(item);
    }

    // Stable sort by recency: Dart's List.sort isn't stable, so break ties on the
    // insertion index to keep ordering deterministic across refreshes.
    final ordered = [for (var i = 0; i < merged.length; i++) (item: merged[i], index: i)];
    ordered.sort((a, b) {
      final byRecency = b.item.recencySortKey.compareTo(a.item.recencySortKey);
      return byRecency != 0 ? byRecency : a.index.compareTo(b.index);
    });
    final result = [for (final entry in ordered) entry.item];

    if (limit != null && result.length > limit) return result.sublist(0, limit);
    return result;
  }

  /// GET [path], optionally under a hub-surface transport policy ([retry]):
  /// bounded transient retries with per-attempt timeouts and **no endpoint
  /// failover** — a slow hub row must not move the whole client off an
  /// otherwise working endpoint (same policy as Plex's three hub fetches;
  /// see [retryTransientMediaServerCall] / [FailoverHttpClient]).
  Future<MediaServerResponse> _getItemsResponse(
    String path,
    Map<String, dynamic> queryParameters,
    _HubRetryPolicy? retry,
  ) {
    if (retry == null) return _http.get(path, queryParameters: queryParameters);
    return retryTransientMediaServerCall(
      operation: retry.operation,
      attemptTimeouts: retry.attemptTimeouts,
      call: (timeout, abort) => _http.get(
        path,
        queryParameters: queryParameters,
        timeout: timeout,
        abort: abort,
        allowEndpointFailover: false,
      ),
    );
  }

  Future<List<Map<String, dynamic>>> _fetchItemsArray(
    String path,
    Map<String, dynamic> queryParameters, {
    _HubRetryPolicy? retry,
  }) async {
    final response = await _getItemsResponse(path, queryParameters, retry);
    throwIfHttpError(response);
    return _itemsArray(response.data);
  }

  Future<List<Map<String, dynamic>>> _safeFetchItemsArray(
    String path,
    Map<String, dynamic> queryParameters, {
    _HubRetryPolicy? retry,
  }) async {
    try {
      final response = await _getItemsResponse(path, queryParameters, retry);
      throwIfHttpError(response);
      final data = response.data;
      if (data is List) {
        return data.whereType<Map<String, dynamic>>().toList();
      }
      return _itemsArray(data);
    } catch (e, st) {
      // A cancelled request says nothing about the endpoint's contents — let
      // it propagate so the caller classifies the fetch as disrupted, not
      // empty.
      if (e is MediaServerHttpException && e.isCancellation) rethrow;
      appLogger.w('JellyfinClient: $path failed (treating as empty)', error: e, stackTrace: st);
      return const [];
    }
  }

  @override
  /// Feature 47 / BACKLOG-AA30: titles carrying any of [tags], server-wide —
  /// the server's tags include TMDB keywords (NFO Manager's "Tags (TMDB
  /// keywords)" enrichment), so "halloween" finds Halloween-themed titles.
  /// `Tags` is OR when pipe-delimited. `ProviderIds` and `Genres` ride along
  /// for de-duping against Seerr and the phrase's genre filter.
  Future<List<MediaItem>> fetchItemsByTags(
    List<String> tags, {
    required bool movies,
    required bool shows,
    bool byRating = false,
    int limit = 100,
  }) async {
    if (tags.isEmpty || (!movies && !shows)) return const [];
    final response = await _http.get(
      '/Items',
      queryParameters: {
        'userId': connection.userId,
        'Tags': tags.join('|'),
        'Recursive': 'true',
        'IncludeItemTypes': [if (movies) 'Movie', if (shows) 'Series'].join(','),
        'SortBy': byRating ? 'CommunityRating,SortName' : 'SortName',
        'SortOrder': byRating ? 'Descending,Ascending' : 'Ascending',
        'Limit': limit.toString(),
        'Fields': '$_browseFields,ProviderIds,Genres',
        ...jellyfinImageQueryParameters,
      },
    );
    throwIfHttpError(response);
    return _mapItems(_itemsArray(response.data));
  }

  /// Feature 47: the library copies of [tmdbIds], as full browse items (the
  /// [findByTmdbId] index only carries ids), in the order given. Ids with no
  /// library copy are left out.
  Future<List<MediaItem>> fetchItemsByTmdbIds(List<int> tmdbIds, {required bool isShow}) async {
    if (tmdbIds.isEmpty) return const [];
    final index = await _tmdbIndexFor(isShow);
    final ids = [
      for (final tmdbId in tmdbIds)
        if (index[tmdbId] case final item?) item.id,
    ];
    if (ids.isEmpty) return const [];
    final response = await _http.get(
      '/Items',
      queryParameters: {
        'userId': connection.userId,
        'Ids': ids.join(','),
        'Fields': '$_browseFields,ProviderIds,Genres',
        ...jellyfinImageQueryParameters,
      },
    );
    throwIfHttpError(response);
    final byId = {for (final item in _mapItems(_itemsArray(response.data))) item.id: item};
    return [
      for (final id in ids)
        if (byId[id] case final item?) item,
    ];
  }

  Future<MediaItem?> findByTmdbId(int tmdbId, {required bool isShow}) async {
    final index = await _tmdbIndexFor(isShow);
    return index[tmdbId];
  }

  Future<Set<int>> libraryTmdbIds({required bool isShow}) async => (await _tmdbIndexFor(isShow)).keys.toSet();

  /// Builds (once) a `tmdbId -> MediaItem` index for one media kind by
  /// fetching the whole library with `Fields=ProviderIds` and matching
  /// client-side — see [TmdbLookupClient]'s doc comment for why this can't
  /// just be a server-side filter. `ProviderIds` are read off each mapped
  /// item's own `raw` JSON via [ExternalIds.fromJellyfinProviderIds] — the
  /// same helper the Trakt path already uses per-item.
  Future<Map<int, MediaItem>> _tmdbIndexFor(bool isShow) {
    final cached = isShow ? _showTmdbIndex : _movieTmdbIndex;
    if (cached != null) return cached;
    final future = _buildTmdbIndex(isShow);
    if (isShow) {
      _showTmdbIndex = future;
    } else {
      _movieTmdbIndex = future;
    }
    future.catchError((Object _) {
      if (isShow) {
        if (identical(_showTmdbIndex, future)) _showTmdbIndex = null;
      } else if (identical(_movieTmdbIndex, future)) {
        _movieTmdbIndex = null;
      }
      return const <int, MediaItem>{};
    });
    return future;
  }

  Future<Map<int, MediaItem>> _buildTmdbIndex(bool isShow) async {
    final response = await _http.get(
      '/Items',
      queryParameters: {
        'userId': connection.userId,
        'Recursive': 'true',
        'IncludeItemTypes': isShow ? 'Series' : 'Movie',
        'Fields': 'ProviderIds',
      },
    );
    throwIfHttpError(response);
    final items = _mapItems(_itemsArray(response.data));

    final index = <int, MediaItem>{};
    for (final item in items) {
      final providerIds = item.raw?['ProviderIds'];
      if (providerIds is! Map<String, Object?>) continue;
      final tmdbId = ExternalIds.fromJellyfinProviderIds(providerIds).tmdb;
      if (tmdbId != null) index[tmdbId] = item;
    }
    return index;
  }
}
