import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../focus/focusable_action_bar.dart';
import '../focus/input_mode_tracker.dart';
import '../i18n/strings.g.dart';
import '../media/discover_grid_query.dart';
import '../media/discover_media_item.dart';
import '../media/ids.dart';
import '../media/library_filter_result.dart';
import '../media/library_query.dart';
import '../media/media_backend.dart';
import '../media/media_hub.dart';
import '../media/media_filter.dart';
import '../media/media_item.dart';
import '../media/media_kind.dart';
import '../media/media_server_client.dart';
import '../media/media_sort.dart';
import '../media/row_grid_filters.dart';
import '../mixins/grid_focus_node_mixin.dart';
import '../mixins/paginated_item_loader.dart';
import '../providers/discover_watched_cache.dart';
import '../providers/seerr_provider.dart';
import '../services/library_query_translator.dart';
import '../services/plex_client.dart';
import '../services/settings_service.dart';
import '../services/watch_state/watch_state_service.dart';
import '../utils/app_logger.dart';
import '../utils/media_server_http_client.dart';
import '../utils/provider_extensions.dart';
import '../widgets/desktop_app_bar.dart';
import '../widgets/focusable_media_card.dart';
import '../widgets/media_poster_grid.dart';
import '../widgets/overlay_sheet.dart';
import '../widgets/settings_builder.dart';
import 'base_media_list_detail_screen.dart';
import 'focusable_detail_screen_mixin.dart';
import 'libraries/filters_bottom_sheet.dart';
import 'libraries/library_filter_sort_loader.dart';
import 'libraries/sort_bottom_sheet.dart';

/// Where a [CategoryBrowseScreen]'s items come from — BACKLOG-Y12: this
/// screen used to be two separate implementations (`LibraryFilterBrowseScreen`
/// for a genre/studio chip in Library, `DiscoveryCategoryScreen` for the same
/// kind of tap in Discovery), on two entirely different grid engines
/// (`buildSparseFocusableGrid` vs. a standalone `GenericMediaGrid`). Merged
/// per the same "shared component, pluggable source" principle `BACKLOG-Y8`/
/// `BACKLOG-Y11` already established for this session's other paired
/// screens.
sealed class CategoryBrowseSource {
  const CategoryBrowseSource();
}

/// A genre/studio-filtered slice of the user's own library — real, owned
/// [MediaItem]s via [MediaServerClient.fetchLibraryPagedContent], the exact
/// same sparse start/size paging every other Library grid screen uses.
class LibraryCategorySource extends CategoryBrowseSource {
  final String libraryId;
  final String serverId;
  final String? serverName;
  final MediaBackend backend;
  final LibraryQuery baseQuery;
  final MediaKind? libraryKind;

  /// Feature 49: set for a cast member's "In your library" — their titles
  /// across every library ([libraryId] is empty).
  final String? personId;

  const LibraryCategorySource({
    required this.libraryId,
    required this.serverId,
    this.serverName,
    required this.backend,
    required this.baseQuery,
    this.libraryKind,
  }) : personId = null;

  /// A person's titles on the server, newest first. Jellyfin narrows a
  /// library query by person, so Library Browse's Filters and Sort apply;
  /// Plex lists them from its person endpoint and the grid sorts them on
  /// the device (Sort only).
  LibraryCategorySource.person({
    required String this.personId,
    required this.serverId,
    this.serverName,
    required this.backend,
  }) : libraryId = '',
       libraryKind = null,
       baseQuery = LibraryQuery(
         sort: const LibrarySort(field: 'originallyAvailableAt'),
         filters: [
           LibraryFilter(field: personFilterField, values: [personId]),
         ],
       );

  /// A person on a server whose library query can't filter by person.
  bool get usesPersonEndpoint => personId != null && backend != MediaBackend.jellyfin;
}

/// A genre/studio/company (or My Requests) slice of Seerr/TMDB's catalog.
/// [initialItems] is always already-fetched page 1; [fetchPage] (null for
/// My Requests, which has nothing further to paginate) fetches subsequent
/// TMDB-numbered pages — converted to synthetic [MediaItem]s via
/// [DiscoverMediaItem.toMediaItem] and fed into the same sparse-loader shape
/// [LibraryCategorySource] uses natively, see [_CategoryBrowseScreenState.fetchPage].
class DiscoveryCategorySource extends CategoryBrowseSource {
  final List<DiscoverMediaItem> initialItems;
  final Future<List<DiscoverMediaItem>> Function(int page)? fetchPage;

  /// False only for lists whose whole point is already-requested titles
  /// (My Requests "View All") — BACKLOG-AA1.
  final bool hideOwnedOrRequested;

  /// Feature 49: the Seerr query behind this grid (a landing-page row). Set,
  /// the grid offers Filters and Sort and re-queries with them; pages come
  /// from it, so [fetchPage] isn't needed.
  final DiscoverGridQuery? query;

  /// Feature 49: Filters and Sort over [initialItems] on the device — a
  /// whole list with no query behind it (a cast member's credits).
  final bool localFilters;

  const DiscoveryCategorySource({
    required this.initialItems,
    this.fetchPage,
    this.hideOwnedOrRequested = true,
    this.query,
    this.localFilters = false,
  });

  bool get filterable => query != null || localFilters;
}

/// Feature 51 / BACKLOG-AA45: a row's own list — a library row's View All
/// (Recently Added, Continue Watching, a tag / collection / playlist row) or
/// a detail page's More Like This / Extras. With no Filters or Sort chosen
/// it pages in from the server where the row can ([MediaHub.more]); once
/// either is chosen, the whole row is loaded once and narrowed / ordered on
/// the device ([RowGridFilters]), as a cast member's credits are.
class RowCategorySource extends CategoryBrowseSource {
  final MediaHub hub;

  /// The row's own loader (Continue Watching, or a row that has every item
  /// already) — wins over paging [hub] in from the server.
  final Future<List<MediaItem>> Function()? loadItems;

  /// Continue Watching: cards play straight away and can be removed.
  final bool isInContinueWatching;
  final bool usesContinueWatchingAction;
  final VoidCallback? onRemoveFromContinueWatching;

  const RowCategorySource({
    required this.hub,
    this.loadItems,
    this.isInContinueWatching = false,
    bool? usesContinueWatchingAction,
    this.onRemoveFromContinueWatching,
  }) : usesContinueWatchingAction = usesContinueWatchingAction ?? isInContinueWatching;
}

/// The app's one View All grid (Feature 51: every View All opens it) — see
/// [CategoryBrowseSource] for the data sources it can be opened with.
class CategoryBrowseScreen extends StatefulWidget {
  final String title;
  final CategoryBrowseSource source;

  const CategoryBrowseScreen({super.key, required this.title, required this.source});

  @override
  State<CategoryBrowseScreen> createState() => _CategoryBrowseScreenState();
}

class _CategoryBrowseScreenState extends BaseMediaListDetailScreen<CategoryBrowseScreen>
    with
        GridFocusNodeMixin<CategoryBrowseScreen>,
        FocusableDetailScreenMixin<CategoryBrowseScreen>,
        PaginatedItemLoader<MediaItem, CategoryBrowseScreen> {
  static const int _pageSize = 200;
  static const int _discoveryPageSizeEstimate = 20;

  // Discovery source only — TMDB-page-numbered items converted and appended
  // here as they're fetched; sliced locally to answer this mixin's sparse
  // start/size fetchPage contract. Seeded once from the source's
  // initialItems (already page 1).
  final List<MediaItem> _discoveryItems = [];
  int _discoveryNextPage = 2;
  bool _discoveryHasMore = true;
  bool _discoverySeeded = false;

  /// Bumped when Filters/Sort reset the list, so a page fetched for the old
  /// choices is dropped rather than appended.
  int _discoveryGeneration = 0;

  // Feature 49: the grid's Filters and Sort (Discovery sources that offer
  // them). Null sort = the row's own order. Kept in this state, so opening
  // a title and coming back keeps them.
  MediaSort? _sort;
  bool _sortDescending = true;
  Map<String, String> _filters = const {};

  /// Key for a context below the sheet host.
  final GlobalKey _sheetChildKey = GlobalKey();

  /// An "In your library" grid's Filters and Sort, from its server (null
  /// until loaded, or if the server has none).
  LoadedFiltersAndSorts? _libraryOptions;

  bool get _hasChoices => _sort != null || _filters.isNotEmpty;

  @override
  MediaItem get mediaItem {
    final source = widget.source;
    final hub = source is RowCategorySource ? source.hub : null;
    return MediaItem(
      id: '',
      backend: source is LibraryCategorySource
          ? source.backend
          : (hub?.items.firstOrNull?.backend ?? MediaBackend.plex),
      kind: MediaKind.unknown,
      serverId: source is LibraryCategorySource ? source.serverId : hub?.serverId,
      serverName: source is LibraryCategorySource ? source.serverName : hub?.serverName,
    );
  }

  @override
  String? get itemServerId => switch (widget.source) {
    LibraryCategorySource(:final serverId) => serverId,
    RowCategorySource(:final hub) => hub.serverId,
    DiscoveryCategorySource() => null,
  };

  @override
  String get title => widget.title;

  @override
  String get emptyMessage => _filters.isNotEmpty ? t.discoverGrid.noMatches : t.discover.noContentAvailable;

  @override
  bool get hasItems => totalSize > 0;

  StreamSubscription<WatchMark>? _watchMarks;

  @override
  void initState() {
    super.initState();
    // Feature 41: a title marked watched from this grid (long-press menu or
    // its detail page) drops out straight away, same as Discovery's rows.
    if (widget.source case DiscoveryCategorySource(hideOwnedOrRequested: true)) {
      _watchMarks = WatchStateService.instance.marks.listen(_onWatchMark);
    }
    if (widget.source case final LibraryCategorySource source when !source.usesPersonEndpoint) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_loadLibraryOptions(source)));
    }
  }

  /// Library Browse's own Filters and Sort for this grid's library.
  Future<void> _loadLibraryOptions(LibraryCategorySource source) async {
    final client = _mediaClient;
    if (!mounted || client == null) return;
    try {
      final results = await Future.wait([
        client.fetchLibraryFiltersWithValues(source.libraryId),
        client.fetchSortOptions(source.libraryId, libraryType: source.libraryKind?.id),
      ]);
      final filters = results[0] as LibraryFilterResult;
      final sorts = results[1] as List<MediaSort>;
      if (!mounted) return;
      setState(() {
        _libraryOptions = LoadedFiltersAndSorts(
          filters: filters.filters,
          sorts: sorts,
          cachedValues: filters.cachedValues,
        );
      });
    } catch (e) {
      appLogger.d('CategoryBrowseScreen: no library filters/sorts for "${widget.title}": $e');
    }
  }

  /// A Plex person's titles, all fetched once (one person's list is short)
  /// and sorted here, since the person endpoint takes no sort.
  List<MediaItem>? _personItems;

  Future<LibraryPage<MediaItem>> _fetchPersonPage(
    LibraryCategorySource source,
    int start,
    int size,
    AbortController? abort,
  ) async {
    var all = _personItems;
    if (all == null) {
      final client = _mediaClient!;
      all = <MediaItem>[];
      while (true) {
        final page = await client.fetchPersonMediaPage(source.personId!, start: all.length, size: 200, abort: abort);
        all.addAll(page.items);
        if (page.items.isEmpty || all.length >= page.totalCount) break;
      }
      _personItems = all;
    }
    final sorted = _sortPersonItems(all);
    final end = (start + size).clamp(0, sorted.length);
    return LibraryPage<MediaItem>(
      items: start >= sorted.length ? const [] : sorted.sublist(start, end),
      totalCount: sorted.length,
      offset: start,
    );
  }

  List<MediaSort> get _personSorts => [
    MediaSort(key: 'title', title: t.libraries.sortLabels.title, defaultDirection: 'asc'),
    MediaSort(key: 'originallyAvailableAt', title: t.libraries.sortLabels.releaseDate, defaultDirection: 'desc'),
    MediaSort(key: 'addedAt', title: t.libraries.sortLabels.dateAdded, defaultDirection: 'desc'),
    MediaSort(key: 'rating', title: t.libraries.sortLabels.rating, defaultDirection: 'desc'),
  ];

  List<MediaItem> _sortPersonItems(List<MediaItem> items) =>
      sortLibraryItemsLocally(items, sortKey: _sort?.key, descending: _sortDescending);

  /// [base] (the grid's genre/studio slice) with the chosen Filters and Sort
  /// on top, see [libraryQueryWithChoices].
  LibraryQuery _withLibraryChoices(LibraryQuery base, MediaKind? libraryKind) => !_hasChoices
      ? base
      : libraryQueryWithChoices(
          base,
          filters: _filters,
          sortKey: _sort?.getSortKey(descending: _sortDescending),
          libraryKind: libraryKind,
        );

  void _onWatchMark(WatchMark mark) {
    if (!mark.watched || !mounted) return;
    final id = 'discover:${mark.isShow ? DiscoverMediaKind.tv.id : DiscoverMediaKind.movie.id}:${mark.tmdbId}';
    final before = _discoveryItems.length;
    _discoveryItems.removeWhere((item) => item.id == id);
    if (_discoveryItems.length == before) return;
    // Discovery items all live in _discoveryItems already, so the sparse
    // map can simply be re-indexed from it.
    setState(() {
      loadedItems
        ..clear()
        ..addAll(_discoveryItems.asMap());
      totalSize = _discoveryItems.length + (_discoveryHasMore ? _discoveryPageSizeEstimate : 0);
      items = loadedItems.values.toList();
    });
  }

  /// Rows already filter marked-watched titles; the grid's later TMDB pages
  /// need the same pass. My Requests (hideOwnedOrRequested false) is a
  /// record of the user's own requests, so it's left whole.
  List<DiscoverMediaItem> _prepareDiscovery(DiscoveryCategorySource source, List<DiscoverMediaItem> page) {
    final seerr = context.read<SeerrProvider>();
    if (!source.hideOwnedOrRequested) return overlayRequestStatus(page, seerr.myRequests);
    final prepared = seerr.prepareForDiscovery(page);
    final watchedCache = Provider.of<DiscoverWatchedCache?>(context, listen: false);
    return watchedCache == null ? prepared : filterWatchedDiscoverItems(prepared, watchedCache);
  }

  @override
  void dispose() {
    unawaited(_watchMarks?.cancel());
    disposePagination();
    disposeFocusResources();
    super.dispose();
  }

  MediaServerClient? get _mediaClient => switch (widget.source) {
    LibraryCategorySource(:final serverId) => context.getMediaClientForServer(ServerId(serverId)),
    RowCategorySource(:final hub) => context.tryGetMediaClientForServer(serverIdOrNull(hub.serverId)),
    DiscoveryCategorySource() => null,
  };

  /// A row's whole list, once loaded (Filters / Sort chosen, or a row that
  /// can't page) — see [RowCategorySource].
  List<MediaItem>? _rowItems;

  /// Plex library hubs carry their section; their items are kept to it.
  List<MediaItem> _rowSectionFilter(RowCategorySource source, List<MediaItem> items) {
    final section = int.tryParse(source.hub.libraryId ?? '');
    if (section == null) return items;
    return items.where((item) => int.tryParse(item.libraryId ?? '') == section).toList();
  }

  /// Whether this row pages in from the server as the grid scrolls: a
  /// server hub with more than its preview, no loader of its own, no Plex
  /// section to keep to (Plex lists a hub in one go), and no Filters/Sort.
  bool _rowPagesFromServer(RowCategorySource source) =>
      !_hasChoices &&
      source.loadItems == null &&
      source.hub.more &&
      int.tryParse(source.hub.libraryId ?? '') == null &&
      _mediaClient?.backend != MediaBackend.plex &&
      _mediaClient != null;

  Future<List<MediaItem>> _loadWholeRow(RowCategorySource source, AbortController? abort) async {
    final loader = source.loadItems;
    if (loader != null) return _rowSectionFilter(source, await loader());
    final client = _mediaClient;
    if (!source.hub.more || client == null) return _rowSectionFilter(source, source.hub.items);
    if (client.backend == MediaBackend.plex) {
      return _rowSectionFilter(source, await client.fetchMoreHubItems(source.hub.id));
    }
    final all = <MediaItem>[];
    while (true) {
      final page = await client.fetchMoreHubItemsPage(source.hub.id, start: all.length, size: _pageSize, abort: abort);
      all.addAll(page.items);
      if (page.items.isEmpty || all.length >= page.totalCount) break;
    }
    return _rowSectionFilter(source, all);
  }

  Future<LibraryPage<MediaItem>> _fetchRowPage(
    RowCategorySource source,
    int start,
    int size,
    AbortController? abort,
  ) async {
    if (_rowPagesFromServer(source)) {
      return _mediaClient!.fetchMoreHubItemsPage(source.hub.id, start: start, size: size, abort: abort);
    }
    final all = _rowItems ??= await _loadWholeRow(source, abort);
    final chosen = sortLibraryItemsLocally(
      RowGridFilters.apply(all, _filters),
      sortKey: _sort?.key,
      descending: _sortDescending,
    );
    final end = (start + size).clamp(0, chosen.length);
    return LibraryPage<MediaItem>(
      items: start >= chosen.length ? const [] : chosen.sublist(start, end),
      totalCount: chosen.length,
      offset: start,
    );
  }

  void _seedDiscoveryItemsIfNeeded(DiscoveryCategorySource source) {
    if (_discoverySeeded) return;
    _discoverySeeded = true;
    // A query grid with Filters/Sort chosen starts from page 1 of the new
    // query; the row's own first page no longer applies.
    if (source.query != null && _hasChoices) {
      _discoveryNextPage = 1;
      _discoveryHasMore = true;
      return;
    }
    final initial = source.localFilters
        ? DiscoverGridFilters.applyLocally(
            source.initialItems,
            sort: _sort,
            descending: _sortDescending,
            filters: _filters,
          )
        : source.initialItems;
    _discoveryItems.addAll(_prepareDiscovery(source, initial).map((d) => d.toMediaItem()));
    _discoveryHasMore = _pageFetcher(source) != null;
  }

  /// Where the grid's later pages come from: its query (with the current
  /// Filters/Sort) when it has one, else the source's own [fetchPage].
  Future<List<DiscoverMediaItem>> Function(int page)? _pageFetcher(DiscoveryCategorySource source) {
    final query = source.query;
    if (query == null) return source.fetchPage;
    final applied = query.applying(sort: _sort, descending: _sortDescending, filters: _filters);
    final seerr = context.read<SeerrProvider>();
    return (page) => seerr.fetchDiscoverQuery(applied, page: page);
  }

  /// Fetches at most one more TMDB-numbered page — just enough to have
  /// *something* at [start], not the whole [start, start+size) range a
  /// Library fetch would satisfy in one call. Discovery's real per-page
  /// yield (~20 items) is far smaller than the sparse loader's usual
  /// request size (200), so satisfying a whole request eagerly here would
  /// mean fetching 5-10 TMDB pages in one burst on first load instead of
  /// paging in lazily as the grid actually scrolls — [PaginatedItemLoader]
  /// already tolerates a partial result (it merges however many items came
  /// back and re-asks for whatever's still missing once [totalSize] grows
  /// enough to cover it), so one page per call is enough.
  ///
  /// [PaginatedItemLoader] can call [fetchPage] for two different, possibly
  /// non-overlapping ranges concurrently (`ensureRangeLoaded`'s viewport
  /// fetch and `prefetchAhead`'s lookahead fetch both call it independently)
  /// — [_discoveryFetchInFlight] serializes actual page fetches so two
  /// concurrent callers can't both race on [_discoveryNextPage] and fetch
  /// (or skip) the same TMDB page.
  Future<void>? _discoveryFetchInFlight;

  Future<void> _ensureDiscoveryItemHere(int start, DiscoveryCategorySource source) async {
    final fetchPage = _pageFetcher(source);
    if (fetchPage == null) return;
    while (_discoveryFetchInFlight != null) {
      await _discoveryFetchInFlight;
    }
    if (!_discoveryHasMore || _discoveryItems.length > start) return;
    final future = _fetchDiscoveryPagesUntil(start, source, fetchPage);
    _discoveryFetchInFlight = future;
    try {
      await future;
    } finally {
      _discoveryFetchInFlight = null;
    }
  }

  /// Keeps fetching while the hide-owned filter (BACKLOG-AA1) leaves a page
  /// empty/short, so the grid doesn't stall with more TMDB pages available.
  Future<void> _fetchDiscoveryPagesUntil(
    int start,
    DiscoveryCategorySource source,
    Future<List<DiscoverMediaItem>> Function(int page) fetchPage,
  ) async {
    final generation = _discoveryGeneration;
    do {
      await _fetchOneDiscoveryPage(source, fetchPage);
    } while (mounted && generation == _discoveryGeneration && _discoveryHasMore && _discoveryItems.length <= start);
  }

  Future<void> _fetchOneDiscoveryPage(
    DiscoveryCategorySource source,
    Future<List<DiscoverMediaItem>> Function(int page) fetchPage,
  ) async {
    final generation = _discoveryGeneration;
    final page = await fetchPage(_discoveryNextPage);
    if (generation != _discoveryGeneration) return;
    _discoveryNextPage++;
    if (page.isEmpty) {
      _discoveryHasMore = false;
      return;
    }
    if (!mounted) return;
    // The row may have opened this grid with more than its first page
    // (BACKLOG-AA39), so a later page can repeat titles already here.
    final seen = {for (final item in _discoveryItems) item.id};
    _discoveryItems.addAll(
      _prepareDiscovery(source, page).map((d) => d.toMediaItem()).where((item) => seen.add(item.id)),
    );
  }

  @override
  Future<LibraryPage<MediaItem>> fetchPage(int start, int size, AbortController? abort) async {
    switch (widget.source) {
      case final LibraryCategorySource source when source.usesPersonEndpoint:
        return _fetchPersonPage(source, start, size, abort);
      case LibraryCategorySource(:final libraryId, :final baseQuery, :final libraryKind):
        return _mediaClient!.fetchLibraryPagedContent(
          libraryId,
          query: _withLibraryChoices(baseQuery, libraryKind).copyWith(offset: start, limit: size),
          libraryKind: libraryKind,
          abort: abort,
        );
      case RowCategorySource source:
        return _fetchRowPage(source, start, size, abort);
      case DiscoveryCategorySource source:
        _seedDiscoveryItemsIfNeeded(source);
        // The loader asks for a whole range starting at its page boundary
        // (usually 0), not at the skeleton that's actually visible — so
        // when the hide-owned filter (BACKLOG-AA1) left page 1 short (e.g.
        // 4 of 20 survive), "is there an item at `start`?" is already true
        // and nothing would ever fetch page 2, leaving the grid's phantom
        // placeholder cells stuck forever. Target the first index we're
        // missing instead whenever the requested range reaches past it.
        final firstMissing = _discoveryItems.length;
        await _ensureDiscoveryItemHere(start + size > firstMissing ? firstMissing : start, source);
        final end = (start + size).clamp(0, _discoveryItems.length);
        final slice = start >= _discoveryItems.length ? const <MediaItem>[] : _discoveryItems.sublist(start, end);
        // Growth estimate deliberately small (a real TMDB page's rough
        // size, not `size` — Library's own 200-item page-size request,
        // which would otherwise claim ~200 phantom "might exist" items
        // after fetching a single ~20-item Discovery page) so the grid
        // doesn't reserve/skeleton far more cells than there's any real
        // page in flight for.
        final totalCount = _discoveryItems.length + (_discoveryHasMore ? _discoveryPageSizeEstimate : 0);
        return LibraryPage<MediaItem>(items: slice, totalCount: totalCount, offset: start);
    }
  }

  @override
  void updateItemInLists(String itemId, MediaItem updatedItem) {
    for (final entry in loadedItems.entries) {
      if (entry.value.id == itemId) {
        loadedItems[entry.key] = updatedItem;
        return;
      }
    }
  }

  @override
  Future<void> loadItems() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
      items = [];
      resetPaginationState();
    });

    try {
      final initialPage = await loadInitialPageWithStatus(_pageSize);
      if (!initialPage.applied || !mounted) return;
      setState(() {
        items = loadedItems.values.toList();
        isLoading = false;
      });
      appLogger.d('Loaded ${loadedItems.length} of $totalSize items for "${widget.title}"');
      autoFocusFirstItemAfterLoad();
    } catch (e, st) {
      appLogger.e('Failed to load category browse (${widget.title})', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        errorMessage = t.messages.errorLoading(error: e.toString());
        isLoading = false;
      });
    }
  }

  /// What this grid's Filters and Sort sheets offer, or null for none
  /// (Feature 49): a Discovery query/cast grid's own options, or — for an
  /// "In your library" grid — the library's own Filters and Sort, as
  /// Library Browse has them, once loaded from the server.
  _GridSheets? get _sheets {
    switch (widget.source) {
      case final DiscoveryCategorySource source when source.filterable:
        final kind = source.query?.kind ?? DiscoverMediaKind.movie;
        final capRank = context.read<SeerrProvider>().restrictions.capRank;
        final local = source.query == null;
        return _GridSheets(
          filters: DiscoverGridFilters.filters(local: local),
          sorts: DiscoverGridSorts.options(local: local),
          serverId: 'discover',
          libraryKey: kind.id,
          loadValues: (filter) async => DiscoverGridFilters.values(filter.filter, kind, capRank: capRank),
        );
      case final LibraryCategorySource source when source.usesPersonEndpoint:
        return _GridSheets(
          filters: const [],
          sorts: _personSorts,
          serverId: source.serverId,
          libraryKey: 'person:${source.personId}',
          loadValues: (_) async => const <MediaFilterValue>[],
        );
      case LibraryCategorySource(:final serverId, :final libraryId):
        final options = _libraryOptions;
        if (options == null) return null;
        return _GridSheets(
          filters: options.filters,
          sorts: options.sorts,
          serverId: serverId,
          libraryKey: '$serverId:$libraryId',
          cachedValues: options.cachedValues.isEmpty ? null : options.cachedValues,
          // Plex lists a category's values lazily; Jellyfin's came with the
          // categories (cachedValues), as in Library Browse.
          loadValues: (filter) async {
            final client = _mediaClient;
            return client is PlexClient ? client.getFilterValues(filter.key) : const <MediaFilterValue>[];
          },
        );
      case RowCategorySource(:final hub):
        // A genre's values come from the titles, so the sheet works on the
        // whole row (loaded on first open, see _showFilters).
        final items = _rowItems ?? hub.items;
        return _GridSheets(
          filters: RowGridFilters.filters(items),
          sorts: _personSorts,
          serverId: hub.serverId ?? 'row',
          libraryKey: 'row:${hub.id}',
          loadValues: (filter) async => RowGridFilters.values(filter.filter, _rowItems ?? hub.items),
        );
      case DiscoveryCategorySource():
        return null;
    }
  }

  /// Whether this grid can ever offer Filters/Sort — decides the sheet host
  /// up front, before a library's options have loaded.
  bool get _hostsSheets => switch (widget.source) {
    final DiscoveryCategorySource source => source.filterable,
    LibraryCategorySource() || RowCategorySource() => true,
  };

  @override
  List<FocusableAction> getAppBarActions() {
    final sheets = _sheets;
    if (sheets == null) return const [];
    final active = Theme.of(context).colorScheme.primary;
    return [
      if (sheets.filters.isNotEmpty)
        FocusableAction(
          icon: Symbols.filter_alt_rounded,
          iconColor: _filters.isNotEmpty ? active : null,
          tooltip: _filters.isEmpty ? t.libraries.filters : t.libraries.filtersWithCount(count: _filters.length),
          onPressed: () => unawaited(_showFilters(sheets)),
        ),
      if (sheets.sorts.isNotEmpty)
        FocusableAction(
          icon: Symbols.swap_vert_rounded,
          iconColor: _sort != null ? active : null,
          tooltip: _sort?.title ?? t.libraries.sort,
          onPressed: () => _showSort(sheets),
        ),
    ];
  }

  /// Touch leaves on the first Back; with a remote/keyboard Back goes to
  /// the Filters/Sort buttons first, as on other detail grids.
  @override
  bool handleBackNavigation() {
    if (_sheets != null && !InputModeTracker.isKeyboardMode(context)) {
      backHandledByKeyEvent = false;
      return true;
    }
    return super.handleBackNavigation();
  }

  /// Starts the grid over with the current Filters/Sort.
  void _reload() {
    _discoveryGeneration++;
    _discoveryItems.clear();
    _discoveryNextPage = 2;
    _discoveryHasMore = true;
    _discoverySeeded = false;
    _discoveryFetchInFlight = null;
    unawaited(loadItems());
  }

  BuildContext get _sheetContext => _sheetChildKey.currentContext ?? context;

  void _showSort(_GridSheets sheets) {
    // Pending values, applied once the sheet closes so the grid doesn't
    // reload (and steal focus) under the open sheet — as Library does.
    var pendingSort = _sort;
    var pendingDescending = _sortDescending;
    unawaited(
      OverlaySheetController.of(_sheetContext)
          .show(
            builder: (context) => SortBottomSheet(
              sortOptions: sheets.sorts,
              selectedSort: _sort,
              isSortDescending: _sortDescending,
              onSortChanged: (sort, descending) {
                pendingSort = sort;
                pendingDescending = descending;
              },
              onClear: () {
                pendingSort = null;
                pendingDescending = true;
              },
            ),
          )
          .then((_) {
            if (!mounted) return;
            if (pendingSort?.key == _sort?.key && pendingDescending == _sortDescending) return;
            setState(() {
              _sort = pendingSort;
              _sortDescending = pendingDescending;
            });
            _reload();
          }),
    );
  }

  Future<void> _showFilters(_GridSheets sheets) async {
    // A row's genres are only known once its whole list is in.
    if (widget.source case final RowCategorySource source when _rowItems == null) {
      try {
        _rowItems = await _loadWholeRow(source, null);
      } catch (e) {
        appLogger.d('CategoryBrowseScreen: row list for filters failed: $e');
      }
      if (!mounted) return;
      sheets = _sheets ?? sheets;
    }
    if (!mounted) return;
    var pending = _filters;
    unawaited(
      OverlaySheetController.of(_sheetContext)
          .show(
            builder: (context) => FiltersBottomSheet(
              filters: sheets.filters,
              selectedFilters: _filters,
              onFiltersChanged: (filters) => pending = Map.of(filters),
              serverId: sheets.serverId,
              libraryKey: sheets.libraryKey,
              loadFilterValues: sheets.loadValues,
              cachedValues: sheets.cachedValues,
            ),
          )
          .then((_) {
            if (!mounted || _sameFilters(pending, _filters)) return;
            setState(() => _filters = pending);
            _reload();
          }),
    );
  }

  static bool _sameFilters(Map<String, String> a, Map<String, String> b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

  @override
  Widget build(BuildContext context) {
    return buildDetailScaffold(
      sheetHostChildKey: _hostsSheets ? _sheetChildKey : null,
      slivers: [
        CustomAppBar(title: Text(widget.title), pinned: true, actions: buildFocusableAppBarActions()),
        ...buildStateSlivers(),
        if (hasItems)
          if (widget.source case final RowCategorySource source)
            _buildRowGrid(source)
          else
            buildSparseFocusableGrid(
              totalItems: totalSize,
              itemAt: (index) => loadedItems[index],
              onRefresh: updateItem,
              onSkeletonVisible: (index) => ensureIndexLoaded(index, pageSize: _pageSize),
            ),
      ],
    );
  }

  /// A row's grid keeps the row's own cards: Continue Watching's play-
  /// straight-away and remove, and episode thumbnails as the row had them.
  Widget _buildRowGrid(RowCategorySource source) {
    return SettingsBuilder(
      prefs: const [SettingsService.episodePosterMode],
      builder: (context) {
        final mode = SettingsService.instance.read(SettingsService.episodePosterMode);
        final loaded = loadedItems.values;
        final hasEpisodes = loaded.any((item) => item.usesWideAspectRatio(mode));
        final hasOthers = loaded.any((item) => !item.usesWideAspectRatio(mode));
        return MediaPosterGrid(
          totalItems: totalSize,
          itemAt: (index) => loadedItems[index],
          onSkeletonVisible: (index) => ensureIndexLoaded(index, pageSize: _pageSize),
          useWideAspectRatio: mode == EpisodePosterMode.episodeThumbnail && hasEpisodes,
          cardBuilder: (context, item, tile) => FocusableMediaCard(
            key: Key((item as MediaItem).id),
            focusNode: tile.index == 0
                ? firstItemFocusNode
                : getGridItemFocusNode(tile.index, prefix: 'detail_grid_item'),
            item: item,
            disableScale: tile.disableScale,
            onRefresh: updateItem,
            onRemoveFromContinueWatching: source.isInContinueWatching
                ? () => _removeFromContinueWatching(source)
                : null,
            isInContinueWatching: source.isInContinueWatching,
            usesContinueWatchingAction: source.usesContinueWatchingAction,
            onNavigateUp: tile.inFirstRow ? navigateToAppBar : null,
            onBack: handleBackFromContent,
            onFocusChange: (hasFocus) => trackGridItemFocus(tile.index, hasFocus),
            mixedHubContext: hasEpisodes && hasOthers,
            fullBleedImage: tile.fullBleedImage,
            glowSize: tile.glowSize,
          ),
        );
      },
    );
  }

  /// Continue Watching: the row drops the title, and so does this grid.
  void _removeFromContinueWatching(RowCategorySource source) {
    source.onRemoveFromContinueWatching?.call();
    _rowItems = null;
    _reload();
  }
}

/// What a grid's Filters and Sort sheets show (see `_sheets`).
class _GridSheets {
  final List<MediaFilter> filters;
  final List<MediaSort> sorts;
  final String serverId;
  final String libraryKey;
  final Map<String, List<MediaFilterValue>>? cachedValues;
  final FilterValuesLoader loadValues;

  const _GridSheets({
    required this.filters,
    required this.sorts,
    required this.serverId,
    required this.libraryKey,
    required this.loadValues,
    this.cachedValues,
  });
}

/// Feature 49: a Plex person's titles sorted on the device (its person
/// endpoint takes no sort) — by `title`, `originallyAvailableAt`, `addedAt`
/// or `rating`. Any other key (or null) keeps the server's order.
@visibleForTesting
List<MediaItem> sortLibraryItemsLocally(List<MediaItem> items, {String? sortKey, bool descending = true}) {
  final int Function(MediaItem, MediaItem)? compare = switch (sortKey) {
    'title' => (a, b) => (a.titleSort ?? a.title ?? '').toLowerCase().compareTo(
      (b.titleSort ?? b.title ?? '').toLowerCase(),
    ),
    'addedAt' => (a, b) => (a.addedAt ?? 0).compareTo(b.addedAt ?? 0),
    'rating' => (a, b) => (a.rating ?? 0).compareTo(b.rating ?? 0),
    'originallyAvailableAt' => (a, b) => (a.originallyAvailableAt ?? '${a.year ?? ''}').compareTo(
      b.originallyAvailableAt ?? '${b.year ?? ''}',
    ),
    _ => null,
  };
  if (compare == null) return items;
  return items.toList()..sort((a, b) => descending ? compare(b, a) : compare(a, b));
}
