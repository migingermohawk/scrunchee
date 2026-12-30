import 'dart:async';

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:scrunchee/widgets/app_icon.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:rate_limiter/rate_limiter.dart';

import '../focus/focusable_text_field.dart';
import '../focus/focusable_wrapper.dart';
import '../focus/input_mode_tracker.dart';
import '../i18n/strings.g.dart';
import '../media/discover_media_item.dart';
import '../media/media_item.dart';
import '../media/media_hub.dart';
import '../media/media_library.dart';
import '../media/media_kind.dart';
import '../media/seerr_media_detail.dart';
import '../mixins/controller_disposer_mixin.dart';
import '../mixins/mounted_set_state_mixin.dart';
import '../mixins/refreshable.dart';
import '../profiles/active_profile_provider.dart';
import '../providers/discover_watched_cache.dart';
import '../providers/hidden_libraries_provider.dart';
import '../providers/libraries_provider.dart';
import '../providers/multi_server_provider.dart';
import '../providers/seerr_provider.dart';
import '../services/search/library_theme_search.dart';
import '../services/search/phrase_query.dart';
import '../services/search/recent_searches.dart';
import '../services/search/result_library_names.dart';
import '../services/search/theme_search.dart';
import '../services/search/voice_search.dart';
import '../services/search/search_page_settings.dart';
import '../services/search/new_in_library.dart';
import '../services/data_aggregation_service.dart';
import '../services/row_item_limit.dart';
import '../services/settings_service.dart';
import '../services/watch_state/library_match_finder.dart';
import '../theme/mono_tokens.dart';
import '../utils/app_logger.dart';
import '../utils/media_server_http_client.dart';
import '../utils/platform_detector.dart';
import '../utils/formatters.dart';
import '../utils/search_relevance.dart';
import '../utils/snackbar_helper.dart';
import '../widgets/desktop_app_bar.dart';
import '../widgets/focusable_tab_chip.dart';
import '../widgets/hub_row_list.dart';
import '../widgets/sidebar_bleed.dart';
import '../widgets/swipe_tab_switcher.dart';
import '../widgets/loading_indicator_box.dart';
import '../widgets/media_card_list_layout.dart';
import '../widgets/pill_input_decoration.dart';
import '../widgets/focusable_media_card.dart';
import '../utils/focus_utils.dart';
import 'discovery/request_detail_screen.dart';
import '../widgets/discovery_media_card.dart';
import 'category_browse_screen.dart';
import 'context_landing_screen.dart';
import '../media/landing_context.dart';
import 'libraries/state_messages.dart';
import 'media_detail_screen.dart';
import 'main_screen.dart';
import 'package:scrunchee/widgets/tmdb_image.dart';

const _tmdbProfileImageBase = 'https://image.tmdb.org/t/p/w185';
const _tmdbPosterThumbBase = 'https://image.tmdb.org/t/p/w185';

/// The category pills shown across the top of search results (BACKLOG-X1
/// follow-up, 2026-09-12 real-device testing feedback) — supersedes the
/// original "every section inline on one page" design now that there's a
/// way to jump straight to one category instead of scrolling past the
/// others. [all] is every non-empty section stacked as before; the rest
/// filter down to just that one category's full results.
enum SearchCategory {
  all,
  movies,
  tv,
  people,
  discover;

  String get label => switch (this) {
    SearchCategory.all => t.search.categoryAll,
    SearchCategory.movies => t.search.categoryMovies,
    SearchCategory.tv => t.search.categoryTv,
    SearchCategory.people => t.search.people,
    SearchCategory.discover => t.search.categoryDiscover,
  };
}

/// All poster/avatar imagery on the search results page renders at this
/// fraction of its normal size (2026-09-12 user feedback, after the
/// category-pills rework above landed: the previous sizes read too large
/// once results are the page's sole focus rather than one among several
/// destinations).
const _searchImageScale = 0.7;

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen>
    with
        Refreshable,
        FullRefreshable,
        SearchInputFocusable,
        FocusableTab,
        ControllerDisposerMixin,
        MountedSetStateMixin {
  late final _searchController = createTextEditingController();
  final _searchFocusNode = FocusNode(debugLabel: 'SearchInput');
  final _firstResultFocusNode = FocusNode(debugLabel: 'SearchFirstResult');
  final _firstPeopleFocusNode = FocusNode(debugLabel: 'SearchFirstPerson');
  final _firstDiscoverFocusNode = FocusNode(debugLabel: 'SearchFirstDiscover');
  final _firstThemeFocusNode = FocusNode(debugLabel: 'SearchFirstTheme');
  final _micFocusNode = FocusNode(debugLabel: 'SearchMic');

  /// Feature 47: the mic button is listening; its words go into the field.
  bool _isListening = false;

  // Category pills (2026-09-12 real-device testing follow-up) — see
  // SearchCategory's own doc for why this replaced the original
  // everything-on-one-page design.
  SearchCategory _selectedCategory = SearchCategory.all;
  final _categoryFocusNodes = {for (final c in SearchCategory.values) c: FocusNode(debugLabel: 'SearchCategory_$c')};

  List<MediaItem> _searchResults = [];
  bool _isSearching = false;
  bool _hasSearched = false;
  late final Debounce _searchDebounce;
  String _lastSearchedQuery = '';
  String? _focusResultsForQuery;

  // BACKLOG-B5: "load more" pagination state. [_loadedResultKeys] guards
  // against Plex's searchItemsPage re-returning the same top results on
  // every page (see DataAggregationService.searchAcrossServersPage) — a
  // page yielding zero new keys after dedup is what actually ends
  // [_hasMoreResults], not a claimed total count (none exists cross-server).
  bool _isLoadingMore = false;
  bool _hasMoreResults = false;
  final Set<String> _loadedResultKeys = {};

  // UI-20, the empty box: a chip per recent search then "Clear", and the
  // trending rows. [_waitingFocusNode] holds focus while a chip's search runs,
  // the chip having gone with the empty box (focusing the field instead would
  // open the TV keyboard).
  final _recentFocusNodes = [for (var i = 0; i <= maxRecentSearches; i++) FocusNode(debugLabel: 'SearchRecent_$i')];
  final _emptyRowsKey = GlobalKey<HubRowListState>();
  final _waitingFocusNode = FocusNode(debugLabel: 'SearchWaiting');

  // AB30: the "New in library" row, kept for [_newInLibraryMaxAge] and per
  // [_newInLibraryKey] (profile, servers and hidden libraries).
  static const _newInLibraryRowId = 'search_new_in_library';
  static const _newInLibraryMaxAge = Duration(minutes: 10);
  List<MediaItem> _newInLibrary = const [];
  String? _newInLibraryKey;
  DateTime? _newInLibraryAt;

  /// The empty box's settings, listened to so it follows a change made in
  /// Settings or by a sync while this tab stays loaded.
  Listenable? _emptyBoxSettings;
  String? _emptyBoxSettingsProfile;

  /// What each trending row holds, for its View all.
  final Map<String, List<DiscoverMediaItem>> _trendingTitles = {};

  // UI-20: which library each result is in, asked for after the results show
  // (see findResultLibraries). All of it belongs to [_libraryNamesQuery].
  final Map<String, String> _libraryNames = {};
  final Set<String> _libraryNamesAsked = {};
  String _libraryNamesQuery = '';
  AbortController _libraryNamesAbort = AbortController();

  // BACKLOG-D6: Seerr results load independently of the on-server search
  // above — a slow/failed Seerr instance must never block or blank out
  // library results, and vice versa.
  List<DiscoverMediaItem> _seerrResults = [];

  /// [_seerrResults] minus what the profile hides everywhere (BACKLOG-AA28:
  /// "Not interested" when locked, watched when the hide-watched scope covers
  /// Discovery). Unfiltered by default — Search is the way back.
  List<DiscoverMediaItem> get _visibleSeerrResults {
    final cache = Provider.of<DiscoverWatchedCache?>(context, listen: false);
    return cache == null ? _seerrResults : filterDiscoverSearchResults(_seerrResults, cache);
  }

  bool _isSeerrSearching = false;

  // BACKLOG-X1: person (actor/director) results, same independent-fetch
  // shape as the Seerr title results above — a slow/failed Seerr instance
  // shouldn't block library or Discover results, and vice versa.
  List<SeerrCastMember> _peopleResults = [];
  bool _isPeopleSearching = false;

  // Feature 47 / BACKLOG-AA30: what a phrase ("show me Halloween movies")
  // found in Discover, split in library / to request. Fetched independently
  // like the Seerr/People results above; null when the query isn't a phrase.
  ThemeSearchResult? _themeResult;
  bool _isThemeSearching = false;

  /// The phrase the theme groups are for (their headings).
  PhraseQuery? _themePhrase;

  // Feature 47 (user, 2026-10-15): the library's own answer — collections
  // named after the theme, titles tagged with it (TMDB keywords from the NFO
  // Manager's enrichment) — and Seerr's in-library titles resolved to their
  // library copies, so "in your library" is all library rows. Titles no
  // server had a copy of stay Seerr rows ([_themeUnresolved]).
  LibraryThemeResult? _libraryTheme;
  List<MediaItem> _themeLibraryCopies = const [];
  List<DiscoverMediaItem> _themeUnresolved = const [];

  // BACKLOG-X1: categorized views over _searchResults — derived rather than
  // stored separately so every existing _searchResults mutation (initial
  // fetch, load-more append, refresh) stays the single source of truth.
  // Episodes (2026-09-12 follow-up, after seeing them dropped entirely on
  // a real device) are back, but deliberately have no pill of their own —
  // they only ever show under All or TV, folded into the same list as
  // shows since an episode is conceptually a TV result, not a 3rd
  // top-level media type alongside Movies/TV.
  List<MediaItem> get _movieResults => _searchResults.where((i) => i.kind == MediaKind.movie).toList();
  List<MediaItem> get _tvResults =>
      _searchResults.where((i) => i.kind == MediaKind.show || i.kind == MediaKind.episode).toList();

  /// Feature 47: theme groups go through the same watched / Not interested
  /// filter as Discovery rows (AA30: "apply as in Discovery").
  List<DiscoverMediaItem> _visibleTheme(List<DiscoverMediaItem> items) {
    final cache = Provider.of<DiscoverWatchedCache?>(context, listen: false);
    return cache == null ? items : filterWatchedDiscoverItems(items, cache);
  }

  /// Library rows of the kinds the active pill shows: All both, Movies /
  /// TV their kind (user, 2026-10-14: Movies and TV are library-only, title
  /// + theme), People / Discover none.
  bool _pillShowsLibraryItem(MediaItem item) => switch (_selectedCategory) {
    SearchCategory.all => item.kind == MediaKind.movie || item.kind == MediaKind.show,
    SearchCategory.movies => item.kind == MediaKind.movie,
    SearchCategory.tv => item.kind == MediaKind.show,
    SearchCategory.people || SearchCategory.discover => false,
  };

  /// Same watched / Not interested filter as the Seerr rows, by TMDB id.
  bool _visibleLibraryThemeItem(MediaItem item) {
    if (!_pillShowsLibraryItem(item)) return false;
    final cache = Provider.of<DiscoverWatchedCache?>(context, listen: false);
    final tmdbId = libraryItemTmdbId(item);
    if (cache == null || tmdbId == null) return true;
    return !isHiddenInDiscoveryRows(cache, tmdbId, isShow: item.kind == MediaKind.show);
  }

  /// Collections named after the theme, first (AA30: "Halloween collection").
  List<LibraryThemeCollection> get _themeCollections => [
    for (final c in _libraryTheme?.collections ?? const <LibraryThemeCollection>[])
      if (c.items.where(_visibleLibraryThemeItem).toList() case final items when items.isNotEmpty)
        LibraryThemeCollection(c.collection, items),
  ];

  /// "… in your library" as library rows: Seerr's in-library titles (TMDB
  /// order), then titles only the tags found. Titles a collection group
  /// already shows aren't repeated.
  List<MediaItem> get _themeLibraryRows {
    final shown = {
      for (final c in _libraryTheme?.collections ?? const <LibraryThemeCollection>[])
        for (final i in c.items) i.globalKey,
    };
    return [
      for (final item in [..._themeLibraryCopies, ...?_libraryTheme?.tagged])
        if (shown.add(item.globalKey) && _visibleLibraryThemeItem(item)) item,
    ];
  }

  /// Seerr's in-library titles with no library copy found — still shown,
  /// as Seerr rows, under the same pills.
  List<DiscoverMediaItem> get _themeInLibraryUnresolved {
    final items = _visibleTheme(_themeUnresolved);
    return switch (_selectedCategory) {
      SearchCategory.all => items,
      SearchCategory.movies => items.where((i) => i.mediaType == DiscoverMediaKind.movie).toList(),
      SearchCategory.tv => items.where((i) => i.mediaType == DiscoverMediaKind.tv).toList(),
      SearchCategory.people || SearchCategory.discover => const [],
    };
  }

  bool get _hasThemeLibrary =>
      _themeCollections.isNotEmpty || _themeLibraryRows.isNotEmpty || _themeInLibraryUnresolved.isNotEmpty;

  bool get _hasThemeResults => _themeResult != null || _libraryTheme != null;

  /// "… to request" — under All and Discover only. A title the Discover
  /// title results already show (e.g. the *Halloween* films) isn't repeated.
  List<DiscoverMediaItem> get _themeToRequest {
    final result = _themeResult;
    if (result == null) return const [];
    if (_selectedCategory != SearchCategory.all && _selectedCategory != SearchCategory.discover) return const [];
    final titleMatches = {for (final i in _visibleSeerrResults) (i.mediaType, i.tmdbId)};
    return _visibleTheme(result.toRequest).where((i) => !titleMatches.contains((i.mediaType, i.tmdbId))).toList();
  }

  /// "Halloween movies", "Christmas shows", "Halloween" — for the kinds the
  /// active pill shows.
  String _themeHeading() {
    final query = _themePhrase!;
    final kinds = switch (_selectedCategory) {
      SearchCategory.movies => PhraseKinds.movies,
      SearchCategory.tv => PhraseKinds.tv,
      _ => query.kinds,
    };
    return switch (kinds) {
      PhraseKinds.movies => t.search.themeMovies(theme: query.label),
      PhraseKinds.tv => t.search.themeShows(theme: query.label),
      PhraseKinds.both => query.label,
    };
  }

  @override
  void initState() {
    super.initState();
    _searchDebounce = debounce(_performSearch, const Duration(milliseconds: 500));
    _searchController.addListener(_onSearchChanged);
    FocusUtils.requestFocusAfterBuild(this, _searchFocusNode);
  }

  /// Drops the library names and stops asking for them: the query changed.
  void _resetLibraryNames([String query = '']) {
    _libraryNamesAbort.abort();
    _libraryNamesAbort = AbortController();
    _libraryNamesQuery = query;
    _libraryNames.clear();
    _libraryNamesAsked.clear();
  }

  /// Asks which library each of [items], results for [query], is in. Never
  /// awaited by the search itself, so it can't hold the results back.
  Future<void> _lookUpLibraryNames(String query, List<MediaItem> items, {required int limit}) async {
    if (!mounted || query != _libraryNamesQuery) return;
    final libraries = context.read<LibrariesProvider?>()?.libraries ?? const <MediaLibrary>[];
    final multiServer = context.read<MultiServerProvider?>();
    if (libraries.isEmpty || multiServer == null) return;
    final hidden = context.read<HiddenLibrariesProvider?>()?.hiddenLibraryKeys ?? const <String>{};
    final wanted = items.where((i) => !_libraryNamesAsked.contains(i.globalKey)).toList();
    if (wanted.isEmpty) return;
    final keys = [for (final item in wanted) item.globalKey];
    _libraryNamesAsked.addAll(keys);
    final abort = _libraryNamesAbort;
    final complete = await findResultLibraries(
      items: wanted,
      libraries: libraries.where((l) => !l.hidden && !hidden.contains(l.globalKey)).toList(),
      query: query,
      limit: limit,
      clientFor: multiServer.serverManager.getClient,
      abort: abort,
      onNames: (names) {
        if (!mounted || abort.isAborted) return;
        setState(() => _libraryNames.addAll(names));
      },
    );
    // A later refresh asks again for what didn't get an answer.
    if (!complete && !abort.isAborted) _libraryNamesAsked.removeAll(keys);
  }

  @override
  void dispose() {
    _libraryNamesAbort.abort();
    _emptyBoxSettings?.removeListener(_onEmptyBoxSettingChanged);
    _searchDebounce.cancel();
    _searchController.removeListener(_onSearchChanged);
    _searchFocusNode.dispose();
    _firstResultFocusNode.dispose();
    _firstPeopleFocusNode.dispose();
    _firstDiscoverFocusNode.dispose();
    _firstThemeFocusNode.dispose();
    _micFocusNode.dispose();
    _waitingFocusNode.dispose();
    for (final node in _recentFocusNodes) {
      node.dispose();
    }
    if (_isListening) VoiceSearch.instance.stop();
    for (final node in _categoryFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _onSearchChanged() {
    if (!mounted) return;

    final query = _searchController.text;

    if (query.trim().isEmpty) {
      _searchDebounce.cancel();
      _focusResultsForQuery = null;
      _resetLibraryNames();
      setStateIfMounted(() {
        _searchResults = [];
        _hasSearched = false;
        _isSearching = false;
        _lastSearchedQuery = '';
        _hasMoreResults = false;
        _loadedResultKeys.clear();
        _seerrResults = [];
        _isSeerrSearching = false;
        _peopleResults = [];
        _isPeopleSearching = false;
        _clearTheme();
      });
      return;
    }

    // Only search if the query has actually changed
    if (query.trim() == _lastSearchedQuery.trim()) {
      return;
    }

    _searchDebounce([query]);
  }

  Future<void> _performSearch(String query) async {
    if (!mounted) return;

    if (query.trim().isEmpty) {
      setStateIfMounted(() {
        _searchResults = [];
        _hasSearched = false;
      });
      return;
    }

    // Feature 47: a phrase searches titles by its words without the lead-in
    // and kind words ("Halloween movies" → "halloween", which still finds
    // the Halloween films), and its theme separately.
    final phrase = PhraseQuery.parse(query);
    final titleQuery = phrase.titleQuery;
    unawaited(_performSeerrSearch(titleQuery));
    unawaited(_performPeopleSearch(titleQuery));
    unawaited(_performThemeSearch(phrase));

    if (titleQuery != _libraryNamesQuery) _resetLibraryNames(titleQuery);
    setStateIfMounted(() {
      _isSearching = true;
      _hasSearched = true;
    });

    try {
      if (!mounted) return;
      final multiServerProvider = Provider.of<MultiServerProvider>(context, listen: false);

      if (!multiServerProvider.hasConnectedServers) {
        throw Exception('No servers available');
      }

      final neutral = await multiServerProvider.aggregationService.searchAcrossServers(titleQuery);
      if (mounted) {
        setStateIfMounted(() {
          _searchResults = neutral;
          _isSearching = false;
          _lastSearchedQuery = query.trim();
          _loadedResultKeys
            ..clear()
            ..addAll(neutral.map((item) => item.globalKey));
          // searchAcrossServers truncates to defaultMediaSearchLimit, so
          // hitting that count is the only signal (short of a real
          // cross-server total, which doesn't exist) that a "load more"
          // page is worth offering.
          _hasMoreResults = neutral.length >= defaultMediaSearchLimit;
        });
        _maybeFocusResultsAfterSubmit(query, neutral);
        unawaited(_lookUpLibraryNames(titleQuery, neutral, limit: defaultMediaSearchLimit));
      }
    } catch (e) {
      _focusResultsForQuery = null;
      if (mounted) {
        _leaveWaitingFocus();
        setStateIfMounted(() {
          _isSearching = false;
        });
        showErrorSnackBar(context, t.errors.searchFailed(error: e));
      }
    }
  }

  /// BACKLOG-D6: independent of [_performSearch] above — a slow/unreachable
  /// Seerr instance must not delay or fail the on-server search. Titles
  /// already fully available (verified via Seerr's own `mediaInfo.status`)
  /// are dropped since the on-server search above already surfaces those.
  Future<void> _performSeerrSearch(String query) async {
    if (!mounted) return;
    final seerr = context.read<SeerrProvider>();
    if (!seerr.isConfigured) return;

    setStateIfMounted(() => _isSeerrSearching = true);
    try {
      final results = await seerr.search(query);
      if (!mounted) return;
      setStateIfMounted(() {
        _seerrResults = results.where((item) => item.requestStatus != RequestStatus.available).toList();
        _isSeerrSearching = false;
      });
    } catch (e, st) {
      appLogger.w('Seerr search failed', error: e, stackTrace: st);
      if (!mounted) return;
      setStateIfMounted(() {
        _seerrResults = [];
        _isSeerrSearching = false;
      });
    }
  }

  /// Feature 47 / BACKLOG-AA30: the theme half of a phrase search — same
  /// independence as [_performSeerrSearch]. A result for text the user has
  /// since changed is dropped.
  Future<void> _performThemeSearch(PhraseQuery phrase) async {
    if (!mounted) return;
    if (!phrase.hasTheme) {
      setStateIfMounted(_clearTheme);
      return;
    }
    final seerr = context.read<SeerrProvider?>();
    final multiServer = context.read<MultiServerProvider?>();
    setStateIfMounted(() {
      _clearTheme();
      _themePhrase = phrase;
      _isThemeSearching = true;
    });
    bool stillCurrent() => mounted && _searchController.text.trim() == phrase.raw;

    // Library and Seerr land independently; neither waits for the other.
    final library = multiServer == null
        ? Future<void>.value()
        : searchLibraryTheme(multiServer, phrase, includeCollections: false).then((result) {
            if (stillCurrent()) setState(() => _libraryTheme = result.isEmpty ? null : result);
          });
    if (seerr != null && seerr.isConfigured) {
      final result = await seerr.searchTheme(phrase);
      final (copies, unresolved) = multiServer == null
          ? (const <MediaItem>[], result.inLibrary)
          : await resolveLibraryCopies(multiServer, result.inLibrary);
      if (!stillCurrent()) return;
      setState(() {
        _themeResult = result.isEmpty ? null : result;
        _themeLibraryCopies = copies;
        _themeUnresolved = unresolved;
      });
    }
    await library;
    if (stillCurrent()) setState(() => _isThemeSearching = false);
  }

  void _clearTheme() {
    _themeResult = null;
    _themePhrase = null;
    _libraryTheme = null;
    _themeLibraryCopies = const [];
    _themeUnresolved = const [];
    _isThemeSearching = false;
  }

  /// BACKLOG-X1: the People category — same independence guarantees as
  /// [_performSeerrSearch] above, just a separate Seerr call
  /// ([SeerrProvider.searchPeople]/[SeerrClient.searchPeople]'s own doc
  /// explains why it's not folded into that one).
  Future<void> _performPeopleSearch(String query) async {
    if (!mounted) return;
    final seerr = context.read<SeerrProvider>();
    if (!seerr.isConfigured) return;

    setStateIfMounted(() => _isPeopleSearching = true);
    try {
      final results = await seerr.searchPeople(query);
      if (!mounted) return;
      setStateIfMounted(() {
        _peopleResults = results;
        _isPeopleSearching = false;
      });
    } catch (e, st) {
      appLogger.w('Seerr people search failed', error: e, stackTrace: st);
      if (!mounted) return;
      setStateIfMounted(() {
        _peopleResults = [];
        _isPeopleSearching = false;
      });
    }
  }

  /// BACKLOG-B5: fetch the next page and append only genuinely new items
  /// (deduped by [MediaItem.globalKey] — see [_loadedResultKeys]'s doc
  /// comment for why that, not a page-size check, is what ends pagination).
  Future<void> _loadMoreResults() async {
    if (_isLoadingMore || !_hasMoreResults || !mounted) return;
    if (_lastSearchedQuery.isEmpty) return;
    final query = PhraseQuery.parse(_lastSearchedQuery).titleQuery;

    setStateIfMounted(() => _isLoadingMore = true);
    try {
      final multiServerProvider = Provider.of<MultiServerProvider>(context, listen: false);
      final start = _searchResults.length;
      final page = await multiServerProvider.aggregationService.searchAcrossServersPage(query, start: start);
      final newItems = page.where((item) => _loadedResultKeys.add(item.globalKey)).toList();
      if (!mounted) return;
      setStateIfMounted(() {
        _searchResults = [..._searchResults, ...newItems];
        _hasMoreResults = newItems.isNotEmpty;
        _isLoadingMore = false;
      });
      // A library's own offsets differ from the combined page's, so it is
      // asked from the top, far enough to cover this page.
      unawaited(_lookUpLibraryNames(query, newItems, limit: start + defaultMediaSearchLimit));
    } catch (e) {
      if (!mounted) return;
      setStateIfMounted(() => _isLoadingMore = false);
      showErrorSnackBar(context, t.errors.searchFailed(error: e));
    }
  }

  /// OSK "Search" / hardware Enter on TV: jump to results, or force the
  /// search to run now and focus results when it lands.
  void _handleSearchSubmit() {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;
    _rememberSearch(query);

    if (_searchResults.isNotEmpty && !_isSearching && query == _lastSearchedQuery.trim()) {
      _firstResultFocusNode.requestFocus();
      return;
    }

    _focusResultsForQuery = query;
    if (_searchDebounce.isPending || !_isSearching) {
      _searchDebounce.cancel();
      _performSearch(query);
    }
    // else: the in-flight search already covers the current text; its
    // completion focuses the results.
  }

  void _maybeFocusResultsAfterSubmit(String query, List<MediaItem> results) {
    if (_focusResultsForQuery == null || _focusResultsForQuery != query.trim()) return;
    _focusResultsForQuery = null;
    if (results.isEmpty) {
      _leaveWaitingFocus();
      return;
    }
    if (_searchController.text.trim() != query.trim()) return; // user kept editing
    FocusUtils.requestFocusAfterBuild(this, _firstResultFocusNode);
  }

  /// A chip's search found no library titles: move on from the holding spot to
  /// the pills, or to the field when there is nothing at all to show.
  void _leaveWaitingFocus() {
    if (!_waitingFocusNode.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pill = _categoryFocusNodes[_selectedCategory]!;
      (pill.context != null ? pill : _searchFocusNode).requestFocus();
    });
  }

  String? get _profileId => context.read<ActiveProfileProvider?>()?.activeId;

  EmptySearchRows get _emptyRowsChoice =>
      SettingsService.instanceOrNull?.read(SearchPageSettings.rowsPref(_profileId)) ?? EmptySearchRows.both;

  bool get _keepsRecentSearches =>
      SettingsService.instanceOrNull?.read(SearchPageSettings.recentPref(_profileId)) ?? true;

  void _onEmptyBoxSettingChanged() => setStateIfMounted(() {});

  void _followEmptyBoxSettings() {
    final settings = SettingsService.instanceOrNull;
    final id = _profileId;
    if (settings == null || (_emptyBoxSettings != null && _emptyBoxSettingsProfile == id)) return;
    _emptyBoxSettings?.removeListener(_onEmptyBoxSettingChanged);
    _emptyBoxSettingsProfile = id;
    _emptyBoxSettings = Listenable.merge([
      settings.listenable(SearchPageSettings.rowsPref(id)),
      settings.listenable(SearchPageSettings.recentPref(id)),
    ])..addListener(_onEmptyBoxSettingChanged);
  }

  /// The "New in library" row: what was added last to each library you can
  /// see, a title from each in turn. Asked for once the page shows it, then
  /// kept for [_newInLibraryMaxAge].
  MediaHub? _newInLibraryHub() {
    final multiServer = context.watch<MultiServerProvider?>();
    if (multiServer == null || multiServer.onlineServerIds.isEmpty) return null;
    final hidden = context.watch<HiddenLibrariesProvider?>()?.hiddenLibraryKeys ?? const <String>{};
    final key = [_profileId, ...multiServer.onlineServerIds, '|', ...hidden].join(' ');
    final sameKey = key == _newInLibraryKey;
    if (!sameKey || DateTime.now().difference(_newInLibraryAt!) > _newInLibraryMaxAge) {
      if (!sameKey) _newInLibrary = const [];
      _newInLibraryKey = key;
      _newInLibraryAt = DateTime.now();
      unawaited(_loadNewInLibrary(key, multiServer.aggregationService, hidden));
    }
    if (_newInLibrary.isEmpty) return null;
    return MediaHub(id: _newInLibraryRowId, title: t.search.newInLibrary, type: 'mixed', items: _newInLibrary);
  }

  Future<void> _loadNewInLibrary(String key, DataAggregationService servers, Set<String> hidden) async {
    // Not during the build that asked for it.
    await Future<void>.delayed(Duration.zero);
    final result = await servers.getHubsFromAllServers(
      hiddenLibraryKeys: hidden,
      useGlobalHubs: false,
      includePlaybackHubs: false,
    );
    if (!mounted || key != _newInLibraryKey) return;
    // Every server failed: keep what is there, and ask again in a minute.
    if (result.succeededServerIds.isEmpty) {
      _newInLibraryAt = DateTime.now().subtract(_newInLibraryMaxAge - const Duration(minutes: 1));
      return;
    }
    final items = newInLibraryItems(result.hubs, limit: RowItemLimit.fetchSize());
    setState(() => _newInLibrary = items);
  }

  List<String> get _recentSearches {
    final id = _profileId;
    final settings = SettingsService.instanceOrNull;
    if (id == null || settings == null || !_keepsRecentSearches) return const [];
    return settings.read(SettingsService.recentSearchesForProfile(id));
  }

  /// Keeps [query] as this profile's latest search. Called on submit, on
  /// opening a result and on choosing a chip, never while typing.
  void _rememberSearch(String query) {
    final id = _profileId;
    final settings = SettingsService.instanceOrNull;
    if (id == null || settings == null || !_keepsRecentSearches) return;
    final pref = SettingsService.recentSearchesForProfile(id);
    final recent = settings.read(pref);
    final next = withRecentSearch(recent, query);
    if (identical(next, recent)) return;
    unawaited(settings.write(pref, next));
    setStateIfMounted(() {});
  }

  /// A result of the search on screen is being opened.
  void _rememberOpened() => _rememberSearch(_lastSearchedQuery);

  void _runRecentSearch(String term) {
    _rememberSearch(term);
    // With a remote or keyboard, focus follows to the results.
    final followFocus = PlatformDetector.isTV() || InputModeTracker.isKeyboardMode(context);
    if (!followFocus) FocusManager.instance.primaryFocus?.unfocus();
    _searchController.text = term;
    _searchDebounce.cancel();
    _focusResultsForQuery = followFocus ? term : null;
    setStateIfMounted(() => _selectedCategory = SearchCategory.all);
    unawaited(_performSearch(term));
    if (followFocus) FocusUtils.requestFocusAfterBuild(this, _waitingFocusNode);
  }

  void _clearRecentSearches() {
    final id = _profileId;
    if (id == null) return;
    final hadFocus = _recentFocusNodes.any((n) => n.hasFocus);
    unawaited(SettingsService.instance.write(SettingsService.recentSearchesForProfile(id), const <String>[]));
    setStateIfMounted(() {});
    if (!hadFocus) return;
    // Not the field on TV if there is a row to go to: it would open the keyboard.
    final rows = _emptyRowsKey.currentState;
    rows != null ? rows.requestFocusAtStart() : focusSearchInput();
  }

  /// The empty box's "Trending movies" and "Trending TV": what Discovery's
  /// Trending rows hold, with the same filters, and nothing fetched for it.
  List<MediaHub> _trendingHubs() {
    final seerr = context.watch<SeerrProvider?>();
    if (seerr == null) return const [];
    final cache = context.watch<DiscoverWatchedCache?>();
    _trendingTitles.clear();
    MediaHub? hub(String id, String title, String type, List<DiscoverMediaItem> trending) {
      var items = seerr.prepareForDiscovery(trending);
      if (cache != null) items = filterWatchedDiscoverItems(items, cache);
      if (items.isEmpty) return null;
      _trendingTitles[id] = items;
      return MediaHub(id: id, title: title, type: type, items: items.map((i) => i.toMediaItem()).toList());
    }

    return [
      ?hub(_trendingMoviesRowId, t.search.trendingMovies, 'movie', seerr.trendingMovies),
      ?hub(_trendingTvRowId, t.search.trendingTv, 'show', seerr.trendingTv),
    ];
  }

  static const _trendingMoviesRowId = 'search_trending_movies';
  static const _trendingTvRowId = 'search_trending_tv';

  /// The same grid Discovery's Trending row opens, paging on from the row.
  VoidCallback? _trendingViewAll(MediaHub hub) {
    final items = _trendingTitles[hub.id];
    final seerr = context.read<SeerrProvider?>();
    if (items == null || seerr == null) return null;
    final kind = hub.id == _trendingMoviesRowId ? DiscoverMediaKind.movie : DiscoverMediaKind.tv;
    return () => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CategoryBrowseScreen(
          title: hub.title,
          source: DiscoveryCategorySource(
            initialItems: items,
            fetchPage: (page) async => (await seerr.fetchTrendingPage(page)).where((i) => i.mediaType == kind).toList(),
          ),
        ),
      ),
    );
  }

  /// Down from the field while the box is empty: the chips, else the rows.
  VoidCallback? _navigateDownFromEmptyField(List<String> recent, List<MediaHub> rows) {
    if (recent.isNotEmpty) return _recentFocusNodes.first.requestFocus;
    if (rows.isNotEmpty) return () => _emptyRowsKey.currentState?.requestFocusAtStart();
    return null;
  }

  Widget _buildRecentSearches(List<String> recent, {required bool hasRows}) {
    final theme = Theme.of(context);
    Widget chip(int index, String label, VoidCallback onSelect) {
      final node = _recentFocusNodes[index];
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Builder(
          // The chips are one scrolling line: keep the focused one on screen.
          builder: (chipContext) => Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: (focused) {
              if (focused) unawaited(Scrollable.ensureVisible(chipContext, alignment: 0.5));
            },
            child: FocusableTabChip(
              label: label,
              isSelected: false,
              focusNode: node,
              onSelect: onSelect,
              onNavigateLeft: index > 0 ? _recentFocusNodes[index - 1].requestFocus : _navigateToSidebar,
              onNavigateRight: index < recent.length ? _recentFocusNodes[index + 1].requestFocus : null,
              onNavigateUp: focusSearchInput,
              onNavigateDown: hasRows ? () => _emptyRowsKey.currentState?.requestFocusAtStart() : null,
              onBack: _navigateToSidebar,
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: .start,
      mainAxisSize: .min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(t.search.recentSearches, style: theme.textTheme.titleMedium?.copyWith(fontWeight: .w600)),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          // Room above and below for the focus ring.
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Row(
            children: [
              for (final (index, term) in recent.indexed) chip(index, term, () => _runRecentSearch(term)),
              chip(recent.length, t.common.clear, _clearRecentSearches),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildEmptyBox(List<String> recent, List<MediaHub> rows) {
    if (recent.isEmpty && rows.isEmpty) {
      return [
        SliverFillRemaining(
          child: StateMessageWidget(
            message: t.search.searchYourMedia,
            subtitle: t.search.enterTitleActorOrKeyword,
            icon: Symbols.search_rounded,
            iconSize: 80,
          ),
        ),
      ];
    }
    return [
      if (recent.isNotEmpty) SliverToBoxAdapter(child: _buildRecentSearches(recent, hasRows: rows.isNotEmpty)),
      if (rows.isNotEmpty)
        SliverToBoxAdapter(
          child: SidebarBleedInset(
            child: HubRowList(
              key: _emptyRowsKey,
              hubs: rows,
              // Rows sit flush, like Discovery's and Home's, at their TV size.
              rowGap: 0,
              tvCardScale: 0.625,
              iconForHub: (hub, _) =>
                  hub.id == _newInLibraryRowId ? Symbols.new_releases_rounded : Symbols.trending_up_rounded,
              onViewAllForHub: _trendingViewAll,
              onNavigateUp: recent.isNotEmpty ? _recentFocusNodes.first.requestFocus : focusSearchInput,
              onNavigateToSidebar: _navigateToSidebar,
            ),
          ),
        ),
    ];
  }

  @override
  void refresh() {
    if (!mounted) return;
    if (_searchController.text.isNotEmpty) {
      // Cancel any pending debounced search first (matches _handleSearchSubmit's
      // existing pattern) — otherwise a stale debounce armed by an earlier
      // keystroke can fire later, after this immediate search has already
      // completed, redundantly re-running _performSearch and silently
      // resetting any load-more pagination progress made in between
      // (BACKLOG-E23: this is what caused the "Load more" button to
      // reappear after a page that should have ended pagination).
      _searchDebounce.cancel();
      _performSearch(_searchController.text);
    }
  }

  /// Focus the search input field
  @override
  void focusSearchInput() {
    if (!mounted) return;
    _searchFocusNode.requestFocus();
  }

  @override
  void focusActiveTabIfReady() {
    if (!mounted) return;
    _searchFocusNode.requestFocus();
  }

  /// Set the search query externally (e.g. from companion remote)
  @override
  void setSearchQuery(String query) {
    if (!mounted) return;
    _searchController.text = query;
  }

  // Public method to fully reload all content (for profile switches)
  @override
  void fullRefresh() {
    if (!mounted) return;
    appLogger.d('SearchScreen.fullRefresh() called - clearing search and reloading');
    // Clear search results and search text for new profile
    _searchController.clear();
    _focusResultsForQuery = null;
    _resetLibraryNames();
    setStateIfMounted(() {
      _searchResults.clear();
      _isSearching = false;
      _hasSearched = false;
      _lastSearchedQuery = '';
      _hasMoreResults = false;
      _loadedResultKeys.clear();
      _seerrResults = [];
      _isSeerrSearching = false;
      _peopleResults = [];
      _isPeopleSearching = false;
      _clearTheme();
      _selectedCategory = SearchCategory.all;
    });
  }

  void updateItem(String _) {
    if (!mounted) return;
    // Trigger a refresh of the search to get updated metadata. Cancel any
    // pending debounced search first — see refresh()'s matching comment.
    if (_searchController.text.isNotEmpty) {
      _searchDebounce.cancel();
      _performSearch(_searchController.text);
    }
  }

  /// Navigate focus to the sidebar
  /// Feature 47: mic button. Spoken words replace the field's text as they
  /// arrive, so the usual debounced search runs on them; tapping again stops.
  Future<void> _toggleVoiceSearch() async {
    if (_isListening) {
      await VoiceSearch.instance.stop();
      return;
    }
    setState(() => _isListening = true);
    await VoiceSearch.instance.start(
      prompt: t.search.voiceSearch,
      onWords: (words, isFinal) {
        if (!mounted || words.isEmpty) return;
        _searchController.value = TextEditingValue(
          text: words,
          selection: TextSelection.collapsed(offset: words.length),
        );
      },
      onDone: () => setStateIfMounted(() => _isListening = false),
      onUnavailable: () {
        if (mounted) showAppSnackBar(context, t.search.voiceUnavailable);
      },
    );
  }

  Widget? _buildSearchSuffix() {
    final clear = _searchController.text.isNotEmpty
        ? IconButton(
            icon: const AppIcon(Symbols.clear_rounded, fill: 1),
            onPressed: () {
              _searchController.clear();
            },
          )
        : null;
    if (!VoiceSearch.platformSupported) return clear;
    final mic = FocusableWrapper(
      focusNode: _micFocusNode,
      onSelect: _toggleVoiceSearch,
      onNavigateLeft: () => _searchFocusNode.requestFocus(),
      onBack: () => _searchFocusNode.requestFocus(),
      useFocusGlow: true,
      borderRadius: 20,
      child: IconButton(
        icon: AppIcon(
          _isListening ? Symbols.mic_rounded : Symbols.mic_none_rounded,
          fill: 1,
          color: _isListening ? Theme.of(context).colorScheme.error : null,
        ),
        tooltip: t.search.voiceSearch,
        onPressed: _toggleVoiceSearch,
      ),
    );
    return Row(mainAxisSize: MainAxisSize.min, children: [?clear, mic]);
  }

  void _navigateToSidebar() {
    MainScreenFocusScope.of(context, listen: false)?.focusSidebar();
  }

  /// BACKLOG-X1: same destination `RequestDetailScreen`'s own cast row opens
  /// — the person's landing page (Feature 44).
  void _openPerson(SeerrCastMember person) {
    _rememberOpened();
    unawaited(
      ContextLandingScreen.open(
        context,
        PersonLanding(title: person.name, tmdbPersonId: person.id, profilePath: person.profilePath),
      ),
    );
  }

  /// BACKLOG-X1 (2026-09-12 category-pills follow-up): Movies/TV, native
  /// library results grouped by [MediaKind] — each section rendered only
  /// when it has results **and** the active [_selectedCategory] includes it
  /// ([SearchCategory.all] includes everything; a specific category shows
  /// only itself). The very first visible card gets [_firstResultFocusNode]
  /// and jumps back up to the search field on UP — same behavior as before
  /// pills existed, just resolved against whichever section actually ends
  /// up first under the active category.
  Widget _buildCategorizedResults(BuildContext context) {
    final multiServer = context.watch<MultiServerProvider>();
    final showServerName = multiServer.totalServerCount > 1;
    var firstCardAssigned = false;

    Widget buildSection(List<MediaItem> items) {
      final isFirstSection = !firstCardAssigned;
      if (items.isNotEmpty) firstCardAssigned = true;
      return SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final item = items[index];
            final isFirstCard = isFirstSection && index == 0;
            return _buildLibraryRow(
              item,
              focusNode: isFirstCard ? _firstResultFocusNode : null,
              onNavigateUp: isFirstCard ? focusSearchInput : null,
              showServerName: showServerName,
            );
          },
          childCount: items.length,
          addAutomaticKeepAlives: false,
          addSemanticIndexes: false,
        ),
      );
    }

    final showMovies = _selectedCategory == SearchCategory.all || _selectedCategory == SearchCategory.movies;
    final showTv = _selectedCategory == SearchCategory.all || _selectedCategory == SearchCategory.tv;
    // "Load more" pages the raw combined native search, so it only makes
    // sense while a native-library category (or "all") is active — People/
    // Discover are separate, independently-fetched, already-complete lists.
    final showLoadMore =
        _hasMoreResults && _selectedCategory != SearchCategory.people && _selectedCategory != SearchCategory.discover;

    // No per-category headers (2026-09-12 feedback: match Plex's own
    // unified, ungrouped results list) - movies/shows/episodes just flow
    // together as one list of cards, distinguished only by each row's own
    // metadata line (e.g. "S1 E3 • Episode").
    final categorySlivers = <Widget>[
      if (showMovies && _movieResults.isNotEmpty) buildSection(_movieResults),
      if (showTv && _tvResults.isNotEmpty) buildSection(_tvResults),
    ];

    if (categorySlivers.isEmpty && !showLoadMore) return const SliverToBoxAdapter(child: SizedBox.shrink());

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverMainAxisGroup(
        slivers: [
          ...categorySlivers,
          if (showLoadMore) SliverToBoxAdapter(child: _buildLoadMoreButton()),
        ],
      ),
    );
  }

  /// One library result row — title matches and Feature 47's theme groups.
  Widget _buildLibraryRow(
    MediaItem item, {
    FocusNode? focusNode,
    VoidCallback? onNavigateUp,
    required bool showServerName,
    String keyPrefix = '',
  }) {
    return _SearchResultCard(
      child: FocusableMediaCard(
        key: Key('$keyPrefix${item.globalKey}'),
        item: item,
        forceListMode: true,
        disableScale: true,
        focusNode: focusNode,
        onRefresh: updateItem,
        onListRefresh: () => updateItem(item.id),
        onNavigateLeft: _navigateToSidebar,
        onNavigateUp: onNavigateUp,
        showServerName: showServerName,
        libraryName: _libraryNames[item.globalKey],
        onOpen: _rememberOpened,
        // 2026-09-12 user feedback: search's list rows read too
        // large at the normal density-driven size.
        imageScale: _searchImageScale,
        // Same feedback round: no synopsis text on this page, and
        // episodes render with their show's poster (portrait,
        // matching movies) rather than a landscape episode
        // thumbnail, so every row type reads as one unified style.
        showSummary: false,
        episodePosterModeOverride: EpisodePosterMode.seriesPoster,
      ),
    );
  }

  void _selectCategory(SearchCategory category) {
    if (_selectedCategory == category) return;
    setStateIfMounted(() => _selectedCategory = category);
  }

  void _focusAndSelectCategory(SearchCategory category) {
    _categoryFocusNodes[category]?.requestFocus();
    _selectCategory(category);
  }

  /// Where pressing DOWN from a category pill should land — People/Discover
  /// render as plain vertical lists with no `_firstResultFocusNode` wiring
  /// of their own (see `_SearchListRow`'s doc), so jumping straight to
  /// [_firstResultFocusNode] regardless of category left DOWN doing nothing
  /// whenever People or Discover was the exclusively-selected category
  /// (real Android TV report, 2026-09-14 follow-up to BACKLOG-Z4). Falls
  /// through in render order for [SearchCategory.all], matching
  /// `_buildCategorizedResults`' own doc ("whichever section actually ends
  /// up first").
  VoidCallback? get _navigateDownFromPills {
    switch (_selectedCategory) {
      case SearchCategory.people:
        return _peopleResults.isNotEmpty ? _firstPeopleFocusNode.requestFocus : null;
      case SearchCategory.discover:
        if (_themeToRequest.isNotEmpty) return _firstThemeFocusNode.requestFocus;
        return _visibleSeerrResults.isNotEmpty ? _firstDiscoverFocusNode.requestFocus : null;
      case SearchCategory.all:
      case SearchCategory.movies:
      case SearchCategory.tv:
        if (_movieResults.isNotEmpty || _tvResults.isNotEmpty) return _firstResultFocusNode.requestFocus;
        if (_hasThemeLibrary || _themeToRequest.isNotEmpty) return _firstThemeFocusNode.requestFocus;
        if (_peopleResults.isNotEmpty) return _firstPeopleFocusNode.requestFocus;
        if (_visibleSeerrResults.isNotEmpty) return _firstDiscoverFocusNode.requestFocus;
        return null;
    }
  }

  Widget _buildCategoryChip(SearchCategory category) {
    final categories = SearchCategory.values;
    final index = categories.indexOf(category);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FocusableTabChip(
        label: category.label,
        isSelected: _selectedCategory == category,
        focusNode: _categoryFocusNodes[category],
        onSelect: () => _selectCategory(category),
        onNavigateLeft: index > 0 ? () => _focusAndSelectCategory(categories[index - 1]) : _navigateToSidebar,
        onNavigateRight: index < categories.length - 1 ? () => _focusAndSelectCategory(categories[index + 1]) : null,
        onNavigateUp: focusSearchInput,
        onNavigateDown: _navigateDownFromPills,
        onBack: _navigateToSidebar,
      ),
    );
  }

  Widget _buildCategoryChips(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 12),
      child: Row(children: SearchCategory.values.map(_buildCategoryChip).toList()),
    );
  }

  Widget _buildLoadMoreButton() {
    if (_isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: LoadingIndicatorBox()),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: TextButton(onPressed: _loadMoreResults, child: Text(t.search.loadMoreResults)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // BACKLOG-AA28: the Discover results shrink as watched state resolves.
    Provider.of<DiscoverWatchedCache?>(context);
    const categories = SearchCategory.values;
    final categoryIndex = categories.indexOf(_selectedCategory);
    // A profile switch brings that profile's recent searches.
    context.watch<ActiveProfileProvider?>();
    final showEmptyBox = !_isSearching && !_hasSearched;
    final recent = showEmptyBox ? _recentSearches : const <String>[];
    _followEmptyBoxSettings();
    final rows = _emptyRowsChoice;
    final emptyRows = showEmptyBox
        ? [if (rows.hasLibrary) ?_newInLibraryHub(), if (rows.hasTrending) ..._trendingHubs()]
        : const <MediaHub>[];
    return Scaffold(
      body: SafeArea(
        child: SwipeTabSwitcher(
          // Swiping only moves between pills once there are pills to show.
          onPrevious: _hasSearched && categoryIndex > 0 ? () => _selectCategory(categories[categoryIndex - 1]) : null,
          onNext: _hasSearched && categoryIndex < categories.length - 1
              ? () => _selectCategory(categories[categoryIndex + 1])
              : null,
          child: CustomScrollView(
            primary: false,
            slivers: [
              DesktopSliverAppBar(title: Text(t.common.search), floating: true),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
                  child: FocusableTextField(
                    controller: _searchController,
                    focusNode: _searchFocusNode,
                    textInputAction: TextInputAction.search,
                    onNavigateLeft: _navigateToSidebar,
                    onNavigateRight: VoiceSearch.platformSupported ? () => _micFocusNode.requestFocus() : null,
                    onNavigateDown: showEmptyBox
                        ? _navigateDownFromEmptyField(recent, emptyRows)
                        : (_searchResults.isNotEmpty ||
                                  _visibleSeerrResults.isNotEmpty ||
                                  _peopleResults.isNotEmpty ||
                                  _hasThemeResults) &&
                              !_isSearching
                        ? () => _categoryFocusNodes[_selectedCategory]?.requestFocus()
                        : null,
                    onEditingComplete: PlatformDetector.isTV() ? _handleSearchSubmit : null,
                    // Phone and desktop search as you type; the key only
                    // keeps the term.
                    onSubmitted: PlatformDetector.isTV() ? null : _rememberSearch,
                    onBack: () {
                      if (_searchController.text.isNotEmpty) {
                        _searchController.clear();
                      } else {
                        _navigateToSidebar();
                      }
                    },
                    decoration: pillInputDecoration(
                      context,
                      prefixIcon: const AppIcon(Symbols.search_rounded, fill: 1),
                      hintText: _isListening ? t.search.listening : t.search.hint,
                      suffixIcon: _buildSearchSuffix(),
                    ),
                  ),
                ),
              ),
              if (_isSearching)
                SliverFillRemaining(
                  child: Focus(
                    focusNode: _waitingFocusNode,
                    child: const Center(child: CircularProgressIndicator()),
                  ),
                )
              else if (!_hasSearched)
                ..._buildEmptyBox(recent, emptyRows)
              else if (_searchResults.isEmpty &&
                  _visibleSeerrResults.isEmpty &&
                  !_isSeerrSearching &&
                  _peopleResults.isEmpty &&
                  !_isPeopleSearching &&
                  !_hasThemeResults &&
                  !_isThemeSearching)
                SliverFillRemaining(
                  child: StateMessageWidget(
                    message: t.messages.noResultsFound,
                    subtitle: t.search.tryDifferentTerm,
                    icon: Symbols.search_off_rounded,
                    iconSize: 80,
                  ),
                )
              else ...[
                SliverToBoxAdapter(child: _buildCategoryChips(context)),
                _buildCategorizedResults(context),
                ..._buildThemeSections(context),
                if (_peopleResults.isNotEmpty &&
                    (_selectedCategory == SearchCategory.all || _selectedCategory == SearchCategory.people))
                  SliverToBoxAdapter(child: _buildPeopleSection(context)),
                if (_visibleSeerrResults.isNotEmpty &&
                    (_selectedCategory == SearchCategory.all || _selectedCategory == SearchCategory.discover))
                  SliverToBoxAdapter(child: _buildDiscoverSection(context)),
                // The People and Discover pills on their own were a blank page when nothing matched.
                if ((_selectedCategory == SearchCategory.people && !_isPeopleSearching && _peopleResults.isEmpty) ||
                    (_selectedCategory == SearchCategory.discover &&
                        !_isSeerrSearching &&
                        _visibleSeerrResults.isEmpty))
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: StateMessageWidget(
                      message: _selectedCategory == SearchCategory.people
                          ? t.search.noPeopleFound
                          : t.search.noDiscoverFound,
                      subtitle: t.search.tryDifferentTerm,
                      icon: Symbols.search_off_rounded,
                      iconSize: 64,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Same poster box native Movies/TV rows render at (`_MediaCardList`'s own
  /// sizing, scaled the same way via [_searchImageScale]) — the Discover
  /// section's rectangular thumbnails match this exactly so poster-shaped
  /// results read as one unified style. People's circular avatar is
  /// deliberately smaller — see [_peopleAvatarSize].
  (double, double) get _searchPosterSize {
    final density = SettingsService.instance.read(SettingsService.libraryDensity);
    final width = MediaCardListLayout.posterWidth(density: density, usesWideAspectRatio: false) * _searchImageScale;
    final height = MediaCardListLayout.posterHeight(density: density, usesWideAspectRatio: false) * _searchImageScale;
    return (width, height);
  }

  /// 2026-09-12 feedback (Plex comparison screenshots): Plex's own People
  /// avatars are noticeably smaller than its poster thumbnails, not the same
  /// height — matching a poster's height made ours read oversized next to
  /// Movies/TV rows. Sized independently instead of off [_searchPosterSize].
  double get _peopleAvatarSize => 44;

  /// People, as a vertical list (2026-09-12 user feedback — was a
  /// horizontal `SeerrPeopleRow`; both People and Discover switched to
  /// vertical to match Movies/TV's own list rows, now that pills mean this
  /// section can be viewed on its own rather than always sharing the page).
  /// No section header (same feedback round): the pills already say what's
  /// being viewed, and results now read as one flat unified list.
  Widget _buildPeopleSection(BuildContext context) {
    final avatarSize = _peopleAvatarSize;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: .start,
        mainAxisSize: .min,
        children: [
          for (final (index, person) in _peopleResults.indexed)
            _SearchResultCard(
              child: _SearchListRow(
                key: ValueKey('person_${person.id}'),
                focusNode: index == 0 ? _firstPeopleFocusNode : null,
                onNavigateUp: index == 0 ? () => _categoryFocusNodes[_selectedCategory]?.requestFocus() : null,
                leading: _SearchListAvatar(
                  imageUrl: person.profilePath != null ? '$_tmdbProfileImageBase${person.profilePath}' : null,
                  size: avatarSize,
                  shape: BoxShape.circle,
                  fallbackIcon: Symbols.person_rounded,
                ),
                title: person.name,
                onTap: () => _openPerson(person),
              ),
            ),
        ],
      ),
    );
  }

  /// Discover & Request results, as a vertical list — same reasoning as
  /// [_buildPeopleSection] above. _seerrResults is a one-off fetch, never
  /// auto-refreshed like Discover's own rows — overlay
  /// SeerrProvider.myRequests (refreshed after every request) so a title
  /// just requested from its own detail screen shows the right status here
  /// too, however the user navigates back.
  Widget _buildDiscoverSection(BuildContext context) {
    final myRequests = context.watch<SeerrProvider>().myRequests;
    return _buildDiscoverRows(
      context,
      overlayRequestStatus(_visibleSeerrResults, myRequests),
      firstFocusNode: _firstDiscoverFocusNode,
    );
  }

  /// Feature 47 / BACKLOG-AA30: the phrase's theme as two headed groups —
  /// "Halloween movies in your library", "Halloween movies to request" —
  /// below the library title matches (user, 2026-10-14: grouped like Plex,
  /// alongside normal title results, not instead of them).
  List<Widget> _buildThemeSections(BuildContext context) {
    if (!_hasThemeResults || _themePhrase == null) return const [];
    final myRequests = context.watch<SeerrProvider>().myRequests;
    final showServerName = context.watch<MultiServerProvider>().totalServerCount > 1;
    final collections = _themeCollections;
    final libraryRows = _themeLibraryRows;
    final unresolved = _themeInLibraryUnresolved;
    final toRequest = overlayRequestStatus(_themeToRequest, myRequests);
    final heading = _themeHeading();

    // The very first theme row takes [_firstThemeFocusNode], whichever group.
    var firstTaken = false;
    FocusNode? takeFirst() {
      if (firstTaken) return null;
      firstTaken = true;
      return _firstThemeFocusNode;
    }

    Widget libraryRowsColumn(List<MediaItem> items, String keyPrefix) {
      final first = takeFirst();
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: .start,
          mainAxisSize: .min,
          children: [
            for (final (index, item) in items.indexed)
              _buildLibraryRow(
                item,
                focusNode: index == 0 ? first : null,
                onNavigateUp: index == 0 ? () => _categoryFocusNodes[_selectedCategory]?.requestFocus() : null,
                showServerName: showServerName,
                keyPrefix: keyPrefix,
              ),
          ],
        ),
      );
    }

    return [
      for (final c in collections)
        SliverToBoxAdapter(
          child: _buildThemeHeadedGroup(context, c.collection.title ?? heading, [
            libraryRowsColumn(c.items, 'theme_collection_${c.collection.id}_'),
          ]),
        ),
      if (libraryRows.isNotEmpty || unresolved.isNotEmpty)
        SliverToBoxAdapter(
          child: _buildThemeHeadedGroup(context, t.search.themeInLibrary(theme: heading), [
            if (libraryRows.isNotEmpty) libraryRowsColumn(libraryRows, 'theme_library_'),
            if (unresolved.isNotEmpty)
              _buildDiscoverRows(context, unresolved, firstFocusNode: takeFirst(), onTap: _openLibraryCopy),
          ]),
        ),
      if (toRequest.isNotEmpty)
        SliverToBoxAdapter(
          child: _buildThemeHeadedGroup(context, t.search.themeToRequest(theme: heading), [
            _buildDiscoverRows(context, toRequest, firstFocusNode: takeFirst()),
          ]),
        ),
    ];
  }

  Widget _buildThemeHeadedGroup(BuildContext context, String heading, List<Widget> children) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: .start,
      mainAxisSize: .min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Text(heading, style: theme.textTheme.titleMedium?.copyWith(fontWeight: .w600)),
        ),
        ...children,
      ],
    );
  }

  /// An "in your library" theme result opens the library's own copy (play,
  /// watched state, the library detail page); Seerr's page if the lookup
  /// finds nothing.
  Future<void> _openLibraryCopy(DiscoverMediaItem item) async {
    _rememberOpened();
    final match = await findLibraryMatch(
      context.read<MultiServerProvider>(),
      item.tmdbId,
      isShow: item.mediaType == DiscoverMediaKind.tv,
    );
    if (!mounted) return;
    await Navigator.push(
      context,
      match != null
          ? mediaDetailRoute(metadata: match.$1)
          : MaterialPageRoute(builder: (_) => RequestDetailScreen(item: item)),
    );
  }

  Widget _buildDiscoverRows(
    BuildContext context,
    List<DiscoverMediaItem> items, {
    FocusNode? firstFocusNode,
    void Function(DiscoverMediaItem item)? onTap,
  }) {
    final (posterWidth, posterHeight) = _searchPosterSize;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: .start,
        mainAxisSize: .min,
        children: [
          for (final (index, item) in items.indexed)
            _SearchResultCard(
              child: _SearchListRow(
                key: ValueKey('discover_${firstFocusNode?.debugLabel}_${item.mediaType.id}_${item.tmdbId}'),
                focusNode: index == 0 ? firstFocusNode : null,
                // Same as People / Discover always did: UP from a group's
                // first row goes back to the pills.
                onNavigateUp: index == 0 ? () => _categoryFocusNodes[_selectedCategory]?.requestFocus() : null,
                // Feature 41: watched titles stay searchable (Discovery rows
                // drop them), so the poster carries the watched check.
                leading: Stack(
                  children: [
                    _SearchListAvatar(
                      imageUrl: item.posterPath != null ? '$_tmdbPosterThumbBase${item.posterPath}' : null,
                      width: posterWidth,
                      height: posterHeight,
                      shape: BoxShape.rectangle,
                      fallbackIcon: Symbols.movie_rounded,
                    ),
                    Positioned(
                      top: 3,
                      left: 3,
                      child: DiscoveryWatchedBadge(
                        tmdbId: item.tmdbId,
                        isShow: item.mediaType == DiscoverMediaKind.tv,
                        iconSize: 12,
                        padding: 2,
                      ),
                    ),
                    // UI-04: Search shows titles on purpose, so one the library has keeps its
                    // place here with the green "available" tick (Discovery's rows hide it).
                    Positioned(
                      top: 3,
                      right: 3,
                      child: DiscoveryStatusBadge(
                        status: item.requestStatus,
                        tmdbId: item.tmdbId,
                        isShow: item.mediaType == DiscoverMediaKind.tv,
                        iconSize: 12,
                        padding: 2,
                      ),
                    ),
                  ],
                ),
                title: item.title,
                // Star rating (free on this response) + year - certification
                // and runtime deliberately aren't here: TMDB's search/discover
                // shape genuinely doesn't carry them (confirmed against TMDB's
                // own API docs, see BACKLOG-X4's certification research) -
                // only the full per-title detail call does, which this list
                // can't afford to fetch for every row. Native Movies/TV/
                // Episode rows above already show certification/rating/
                // runtime, since Jellyfin/Plex's own library metadata has all
                // three for free.
                subtitle: [
                  if (item.voteAverage != null && item.voteAverage! > 0) '${formatRating(item.voteAverage!)}★',
                  if (item.year != null) '${item.year}',
                ].join(' • '),
                onTap: onTap != null
                    ? () => onTap(item)
                    : () {
                        _rememberOpened();
                        Navigator.push(context, MaterialPageRoute(builder: (_) => RequestDetailScreen(item: item)));
                      },
              ),
            ),
        ],
      ),
    );
  }
}

/// Per-result card background — the app's own visual separator between rows
/// now that section headers are gone (2026-09-12 feedback, matching Plex's
/// reference screenshot: each result sits on its own faint card rather than
/// being divided by a heading). Applied uniformly to native Movies/TV/
/// Episode rows and the custom People/Discover rows so every result type
/// reads as one consistent list.
class _SearchResultCard extends StatelessWidget {
  final Widget child;

  const _SearchResultCard({required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          // 0.07 read as "no background at all" against most themes
          // (2026-09-12 follow-up) - bumped until it's clearly a card, per
          // the original Plex screenshot's own visibly-tinted rows.
          color: theme.colorScheme.primary.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(tokens(context).radiusSm),
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(tokens(context).radiusSm), child: child),
      ),
    );
  }
}

/// One row shared by [_SearchScreenState._buildPeopleSection] and
/// [_SearchScreenState._buildDiscoverSection] — thumbnail/avatar + title
/// (+ optional metadata line), tappable, focusable for D-pad/keyboard use.
/// Typography/spacing deliberately mirrors `_MediaCardList`'s own list row
/// (bold title, muted metadata line, same radius) rather than a generic
/// `ListTile` look, per 2026-09-12 feedback that every result type should
/// read as one unified style. No inter-row UP/DOWN chaining of its own
/// (relies on default focus traversal within the column) — these lists are
/// short (Seerr search results, not a paginated browse grid), so the
/// simpler behavior is an acceptable trade rather than wiring per-row
/// explicit navigation like the Movies/TV sections above need for their
/// much longer lists.
class _SearchListRow extends StatelessWidget {
  final Widget leading;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final FocusNode? focusNode;

  /// Wired only on the first row (2026-09-19 fix, BACKLOG-Z4 follow-up):
  /// without it, UP from here fell through to Flutter's default focus
  /// traversal instead of a real navigation target, which landed on
  /// whichever pill happens to be last in the row's traversal order
  /// (Discover) regardless of which category is actually selected —
  /// found via real Android TV testing (search → open a Person → back →
  /// UP always highlighted Discover, not the pill you were on).
  final VoidCallback? onNavigateUp;

  const _SearchListRow({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    required this.onTap,
    this.focusNode,
    this.onNavigateUp,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FocusableWrapper(
      focusNode: focusNode,
      onSelect: onTap,
      onNavigateUp: onNavigateUp,
      borderRadius: tokens(context).radiusSm,
      autoScroll: true,
      // A list row: ring inside the row and no grow, like the library results above it.
      insetFocusRing: true,
      disableScale: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(tokens(context).radiusSm),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            crossAxisAlignment: .start,
            children: [
              leading,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: .start,
                  mainAxisAlignment: .center,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: .w600, fontSize: 15, height: 1.2),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: tokens(context).textMuted.withValues(alpha: 0.9),
                          fontWeight: .w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared thumbnail for [_SearchListRow] — circular (people) or rounded-
/// rect (posters), with a fallback icon when [imageUrl] is null or fails
/// to load, matching every other avatar/thumbnail treatment in the app.
/// Deliberately not clipped here (the caller wraps it in `ClipRRect`/circle
/// shape via [shape] on the fallback only) — kept simple since the image
/// itself is always rectangular pixels regardless of [shape].
class _SearchListAvatar extends StatelessWidget {
  final String? imageUrl;
  final double? size;
  final double? width;
  final double? height;
  final BoxShape shape;
  final IconData fallbackIcon;

  const _SearchListAvatar({
    this.imageUrl,
    this.size,
    this.width,
    this.height,
    required this.shape,
    required this.fallbackIcon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final w = size ?? width!;
    final h = size ?? height!;
    final fallback = Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest, shape: shape),
      child: AppIcon(fallbackIcon, size: w * 0.5),
    );
    if (imageUrl == null) return fallback;
    final image = TmdbImage(
      url: imageUrl!,
      width: w,
      height: h,
      fit: BoxFit.cover,
      placeholder: (context, url) => fallback,
      errorWidget: (context, url, error) => fallback,
    );
    return shape == BoxShape.circle
        ? ClipRRect(borderRadius: BorderRadius.circular(w / 2), child: image)
        : ClipRRect(borderRadius: BorderRadius.circular(tokens(context).radiusSm), child: image);
  }
}
