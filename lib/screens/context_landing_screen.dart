import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../focus/input_mode_tracker.dart';
import '../i18n/strings.g.dart';
import '../media/discover_media_item.dart';
import '../media/genre_blurbs.dart';
import '../media/ids.dart';
import '../media/landing_context.dart';
import '../media/media_backend.dart';
import '../media/media_hub.dart';
import '../media/media_item.dart';
import '../media/media_kind.dart';
import '../media/media_server_client.dart';
import '../media/platform_blurbs.dart';
import '../media/seerr_curated_catalog.dart';
import '../media/seerr_media_detail.dart';
import '../providers/discover_watched_cache.dart';
import '../providers/seerr_provider.dart';
import '../services/row_item_limit.dart';
import '../services/tmdb_client.dart';
import '../utils/app_logger.dart';
import '../utils/layout_constants.dart';
import '../utils/media_image_helper.dart';
import '../utils/platform_detector.dart';
import '../utils/provider_extensions.dart';
import '../widgets/app_bar_back_button.dart';
import '../widgets/desktop_app_bar.dart';
import '../widgets/hub_row_list.dart';
import '../widgets/loading_indicator_box.dart';
import '../widgets/optimized_media_image.dart';
import '../widgets/tv_spotlight_background.dart';
import 'category_browse_screen.dart';
import 'package:scrunchee/widgets/tmdb_image.dart';

const _tmdbProfileBase = 'https://image.tmdb.org/t/p/w185';
const _tmdbLogoBase = 'https://image.tmdb.org/t/p/w300';

/// One loaded row: its items as cards, and where View All goes.
class _LoadedRow {
  final List<MediaItem> items;
  final VoidCallback? viewAll;

  const _LoadedRow(this.items, this.viewAll);
}

/// Feature 44 / BACKLOG-AA21: the one landing page behind every genre /
/// studio / network / platform / cast tap, in Library and Discovery. The
/// page builds its row list ONCE ([_hubs]); TV renders it as the spotlight
/// rail over a pinned background, phone/desktop as plain rows — the same
/// [HubRowList] either way, so a row can't exist on one and not the other
/// (the BACKLOG-Y40 bug class).
///
/// Rows come from [LandingContext.rows]; each loads on its own and appears
/// as it lands. Discovery rows go through the usual Discovery filtering
/// (owned/requested, restrictions, watched); every row's View All opens the
/// full paged grid ([CategoryBrowseScreen]).
class ContextLandingScreen extends StatefulWidget {
  final LandingContext landing;

  const ContextLandingScreen({super.key, required this.landing});

  static Future<void> open(BuildContext context, LandingContext landing) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ContextLandingScreen(landing: landing)));

  @override
  State<ContextLandingScreen> createState() => _ContextLandingScreenState();
}

class _ContextLandingScreenState extends State<ContextLandingScreen> {
  /// Fewer New releases than this in 120 days widens the row to the last year.
  static const _fewNewReleases = 6;

  final _railKey = GlobalKey<HubRowListState>();
  final _backNode = FocusNode(debugLabel: 'landing_back');

  final Map<LandingRow, _LoadedRow> _rows = {};
  int _pending = 0;
  bool _autofocused = false;

  /// Hero text: a genre/platform blurb, a studio/network summary, or the
  /// person's biography.
  String? _summary;
  SeerrPersonDetail? _person;

  /// TV backdrop: the first loaded title's art, kept once chosen so rows
  /// landing later don't swap it.
  String? _tvBackdrop;
  double _tvHeroContentHeight = 230.0;

  /// [ContextLandingScreen.landing], with any Library-chip lookups filled in
  /// once they resolve.
  late LandingContext _landing = widget.landing;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _backNode.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Loading
  // ---------------------------------------------------------------------

  List<DiscoverMediaItem> _prepare(List<DiscoverMediaItem> items) {
    final prepared = context.read<SeerrProvider>().prepareForDiscovery(items);
    final watched = Provider.of<DiscoverWatchedCache?>(context, listen: false);
    return watched == null ? prepared : filterWatchedDiscoverItems(prepared, watched);
  }

  /// Runs one row's load; a failure just leaves that row out.
  Future<void> _track(LandingRow row, Future<_LoadedRow?> Function() load) async {
    _pending++;
    try {
      final loaded = await load();
      if (!mounted) return;
      setState(() {
        if (loaded != null && loaded.items.isNotEmpty) _rows[row] = loaded;
      });
    } catch (e, st) {
      appLogger.w('ContextLandingScreen: ${row.name} for "${_landing.title}" failed', error: e, stackTrace: st);
    } finally {
      _pending--;
      if (mounted) setState(() {});
    }
  }

  Future<void> _load() async {
    switch (_landing) {
      case final CatalogLanding original:
        final landing = await _resolve(original);
        if (!mounted) return;
        setState(() => _landing = landing);
        unawaited(_loadSummary(landing));
        final library = landing.library;
        await Future.wait([
          if (library != null) _track(LandingRow.inLibrary, () => _loadLibrarySlice(landing, library)),
          for (final row in landing.rows.where((r) => r != LandingRow.inLibrary))
            _track(row, () => _loadCatalogRow(landing, row)),
        ]);
      case final PersonLanding landing:
        await Future.wait([
          if (landing.libraryPersonId != null) _track(LandingRow.inLibrary, () => _loadLibraryPerson(landing)),
          _loadPersonCredits(landing),
        ]);
    }
  }

  /// Fills in what a Library chip's name maps to on TMDB (exact names only).
  Future<CatalogLanding> _resolve(CatalogLanding landing) async {
    final seerr = context.read<SeerrProvider>();
    _pending++;
    try {
      var resolved = landing;
      switch (landing.lookup) {
        case LandingLookup.genre:
          resolved = resolved.resolved(genreId: await seerr.findGenreId(landing.kind, landing.title));
        case LandingLookup.company when landing.kind == DiscoverMediaKind.movie:
          final company = await seerr.findCompany(landing.title);
          resolved = resolved.resolved(studioId: company?.id, logoPath: company?.logoPath);
        case LandingLookup.company:
          // TMDB has no network search; the curated networks cover the
          // ones Discovery shows.
          final wanted = landing.title.trim().toLowerCase();
          resolved = resolved.resolved(
            networkId: curatedNetworks.firstWhereOrNull((n) => n.fallbackName.toLowerCase() == wanted)?.id,
          );
        case null:
          break;
      }
      return resolved;
    } catch (e) {
      appLogger.d('ContextLandingScreen: lookup for "${landing.title}" failed: $e');
      return landing;
    } finally {
      _pending--;
    }
  }

  Future<void> _loadSummary(CatalogLanding landing) async {
    final blurb = landing.genreId != null
        ? genreBlurbs[landing.genreId]
        : landing.watchProviderId != null
        ? platformBlurbs[landing.watchProviderId]
        : null;
    if (blurb != null) {
      setState(() => _summary = blurb);
      return;
    }
    final companyId = landing.studioId ?? landing.networkId;
    final tmdb = TmdbClient.current();
    if (companyId == null || tmdb == null) return;
    final summary = await tmdb.fetchCompanySummary(id: companyId, isNetwork: landing.networkId != null);
    if (mounted && summary != null) setState(() => _summary = summary);
  }

  Future<_LoadedRow?> _loadCatalogRow(CatalogLanding landing, LandingRow row) async {
    final seerr = context.read<SeerrProvider>();
    var query = seerr.landingRowQuery(landing, row);
    if (query == null) return null;
    // Page until enough titles are left AFTER the owned / requested / watched
    // filters: filtering only page 1 left studio rows with a single card while
    // View All (which pages) had plenty (Windows test, 2026-10-23).
    final want = RowItemLimit.read();
    Future<List<DiscoverMediaItem>> load({required bool widened}) async {
      final items = <DiscoverMediaItem>[];
      for (var page = 1; page <= 6 && items.length < want; page++) {
        final fetched = await seerr.fetchLandingRow(landing, row, page: page, widened: widened);
        final seen = {for (final i in items) i.tmdbId};
        final fresh = _prepare(fetched).where((i) => !seen.contains(i.tmdbId)).toList();
        if (fetched.isEmpty || (page > 1 && fresh.isEmpty && fetched.length < 20)) break;
        items.addAll(fresh);
      }
      return items;
    }

    var items = await load(widened: false);
    // New releases with only a handful in 120 days (a small studio or network): look back a year.
    if (row == LandingRow.newReleases && items.length < _fewNewReleases) {
      final wider = await load(widened: true);
      if (wider.length > items.length) {
        items = wider;
        query = seerr.landingRowQuery(landing, row, widened: true) ?? query;
      }
    }
    final gridQuery = query;
    return _LoadedRow(
      items.map((i) => i.toMediaItem()).toList(),
      // The grid pages through (and filters/sorts) the row's own query.
      () => _openGrid(_rowTitle(row), DiscoveryCategorySource(initialItems: items, query: gridQuery)),
    );
  }

  Future<_LoadedRow?> _loadLibrarySlice(CatalogLanding landing, LandingLibrarySlice library) async {
    final client = context.getMediaClientForServer(ServerId(library.serverId));
    if (client == null) return null;
    final page = await client.fetchLibraryPagedContent(
      library.libraryId,
      query: library.baseQuery.copyWith(offset: 0, limit: RowItemLimit.fetchSize(atLeast: 24)),
      libraryKind: library.libraryKind,
    );
    return _LoadedRow(
      page.items,
      () => _openGrid(
        _rowTitle(LandingRow.inLibrary),
        LibraryCategorySource(
          libraryId: library.libraryId,
          serverId: library.serverId,
          serverName: library.serverName,
          backend: library.backend,
          baseQuery: library.baseQuery,
          libraryKind: library.libraryKind,
        ),
      ),
    );
  }

  Future<_LoadedRow?> _loadLibraryPerson(PersonLanding landing) async {
    final serverId = landing.serverId;
    final personId = landing.libraryPersonId;
    if (serverId == null || personId == null) return null;
    final client = context.getMediaClientForServer(ServerId(serverId));
    if (client == null) return null;
    final page = await client.fetchPersonMediaPage(personId, start: 0, size: RowItemLimit.fetchSize(atLeast: 24));
    return _LoadedRow(
      page.items,
      // The shared View All grid across every library (Feature 49): Library
      // Browse's Filters and Sort on Jellyfin, Sort on Plex.
      () => _openGrid(
        _rowTitle(LandingRow.inLibrary),
        LibraryCategorySource.person(
          personId: personId,
          serverId: serverId,
          serverName: landing.serverName,
          backend: landing.backend ?? MediaBackend.jellyfin,
        ),
      ),
    );
  }

  /// A Library person has no TMDB id of their own: ask the server for the
  /// person's external ids, else take Seerr's exact-name person match.
  Future<int?> _tmdbPersonId(PersonLanding landing) async {
    if (landing.tmdbPersonId != null) return landing.tmdbPersonId;
    final serverId = landing.serverId;
    final personId = landing.libraryPersonId;
    if (serverId != null && personId != null) {
      try {
        final ids = await context.getMediaClientForServer(ServerId(serverId))?.fetchExternalIds(personId);
        if (ids?.tmdb != null) return ids!.tmdb;
      } catch (e) {
        appLogger.d('ContextLandingScreen: no external ids for person $personId: $e');
      }
    }
    if (!mounted) return null;
    try {
      final wanted = landing.title.trim().toLowerCase();
      final people = await context.read<SeerrProvider>().searchPeople(landing.title);
      return people.firstWhereOrNull((p) => p.name.trim().toLowerCase() == wanted)?.id;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadPersonCredits(PersonLanding landing) async {
    _pending++;
    try {
      final tmdbId = await _tmdbPersonId(landing);
      if (tmdbId == null || !mounted) return;
      final seerr = context.read<SeerrProvider>();
      final results = await Future.wait([seerr.getPerson(tmdbId), seerr.fetchPersonCombinedCredits(tmdbId)]);
      if (!mounted) return;
      final person = results[0] as SeerrPersonDetail?;
      final credits = results[1]! as SeerrPersonCredits;

      List<DiscoverMediaItem> newestFirst(Iterable<DiscoverMediaItem> items) =>
          items.toList()..sort((a, b) => (b.releaseDate ?? DateTime(0)).compareTo(a.releaseDate ?? DateTime(0)));

      final knownFor = _prepare(
        (credits.cast.toList()..sort((a, b) => b.voteCount.compareTo(a.voteCount))).map((c) => c.item).toList(),
      ).take(RowItemLimit.fetchSize()).toList();
      final movies = _prepare(
        newestFirst(credits.cast.map((c) => c.item).where((i) => i.mediaType == DiscoverMediaKind.movie)),
      );
      final shows = _prepare(
        newestFirst(credits.cast.map((c) => c.item).where((i) => i.mediaType == DiscoverMediaKind.tv)),
      );
      // Directing first, then everything else behind the camera, best known
      // first.
      final crewSorted = credits.crew.toList()
        ..sort((a, b) {
          final aDirector = a.job == 'Director' ? 0 : 1;
          final bDirector = b.job == 'Director' ? 0 : 1;
          return aDirector != bDirector ? aDirector - bDirector : b.voteCount.compareTo(a.voteCount);
        });
      final crew = _prepare(crewSorted.map((c) => c.item).toList());

      _LoadedRow loaded(LandingRow row, List<DiscoverMediaItem> items) => _LoadedRow(
        items.map((i) => i.toMediaItem()).toList(),
        () => _openGrid(_rowTitle(row), DiscoveryCategorySource(initialItems: items, localFilters: true)),
      );

      setState(() {
        _person = person;
        _summary = person?.biography;
        for (final (row, items) in [
          (LandingRow.knownFor, knownFor),
          (LandingRow.movies, movies),
          (LandingRow.tv, shows),
          (LandingRow.crew, crew),
        ]) {
          if (items.isNotEmpty) _rows[row] = loaded(row, items);
        }
      });
    } catch (e, st) {
      appLogger.w('ContextLandingScreen: credits for "${landing.title}" failed', error: e, stackTrace: st);
    } finally {
      _pending--;
      if (mounted) setState(() {});
    }
  }

  // ---------------------------------------------------------------------
  // Rows
  // ---------------------------------------------------------------------

  bool get _isMovie => switch (_landing) {
    CatalogLanding(:final kind) => kind == DiscoverMediaKind.movie,
    PersonLanding() => true,
  };

  String _rowTitle(LandingRow row) => switch (row) {
    LandingRow.inLibrary => t.landing.inLibrary,
    LandingRow.popular => t.landing.popular,
    LandingRow.topRated => t.landing.topRated,
    LandingRow.newReleases => t.landing.newReleases,
    LandingRow.comingSoon => t.landing.comingSoon,
    LandingRow.knownFor => t.landing.knownFor,
    LandingRow.movies => t.landing.movies,
    LandingRow.tv => t.landing.tv,
    LandingRow.crew => t.landing.crew,
  };

  IconData _rowIcon(LandingRow row) => switch (row) {
    LandingRow.inLibrary => Symbols.video_library_rounded,
    LandingRow.popular => Symbols.local_fire_department_rounded,
    LandingRow.topRated => Symbols.star_rounded,
    LandingRow.newReleases => Symbols.new_releases_rounded,
    LandingRow.comingSoon => Symbols.event_upcoming_rounded,
    LandingRow.knownFor => Symbols.recommend_rounded,
    LandingRow.movies => Symbols.movie_rounded,
    LandingRow.tv => Symbols.tv_rounded,
    LandingRow.crew => Symbols.videocam_rounded,
  };

  /// The page's one row list, in [LandingContext.rows] order — both layouts
  /// render exactly this.
  List<MediaHub> get _hubs => [
    for (final row in _landing.rows)
      if (_rows[row] case final loaded?)
        MediaHub(
          id: 'landing:${row.name}',
          title: _rowTitle(row),
          type: row == LandingRow.inLibrary ? 'mixed' : (_isMovie ? 'movie' : 'show'),
          items: loaded.items,
          size: loaded.items.length,
        ),
  ];

  LandingRow? _rowOf(MediaHub hub) => LandingRow.values.firstWhereOrNull((r) => hub.id == 'landing:${r.name}');

  void _openGrid(String rowTitle, CategoryBrowseSource source) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => CategoryBrowseScreen(
        title: t.landing.rowOf(row: rowTitle, name: _landing.title),
        source: source,
      ),
    ),
  );

  /// D-pad focus on the first poster of the first row — once that row is
  /// in (or nothing is still loading). Rows land one by one; focusing
  /// whichever came first lost focus when an earlier row arrived above it
  /// (Feature 49 TV, 2026-10-17).
  void _autofocus(List<MediaHub> hubs) {
    final firstRow = _landing.rows.firstOrNull;
    final ready = _pending == 0 || (firstRow != null && _rows.containsKey(firstRow));
    if (_autofocused || hubs.isEmpty || !ready) return;
    _autofocused = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (InputModeTracker.isKeyboardMode(context)) _railKey.currentState?.requestFocusAtStart();
    });
  }

  @override
  Widget build(BuildContext context) {
    final hubs = _hubs;
    _autofocus(hubs);
    // BACKLOG-AA50 (2026-10-19): TV pins the page's info over its rows; desktop
    // scrolls, but with the same look (info top-left over a backdrop that stays
    // put). Phone keeps the centred header.
    if (PlatformDetector.isTV()) return _buildTv(hubs);
    return PlatformDetector.shouldUseSideNavigation(context) ? _buildDesktop(hubs) : _buildScrolling(hubs);
  }

  // ---------------------------------------------------------------------
  // Phone
  // ---------------------------------------------------------------------

  Widget _buildScrolling(List<MediaHub> hubs) {
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          CustomAppBar(title: Text(_landing.title), pinned: true),
          SliverToBoxAdapter(child: _buildHeader()),
          if (hubs.isEmpty)
            _pending > 0
                ? LoadingIndicatorBox.sliver
                : SliverFillRemaining(hasScrollBody: false, child: Center(child: Text(t.landing.empty)))
          else
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: HubRowList(
                  key: _railKey,
                  hubs: hubs,
                  inset: true,
                  iconForHub: (hub, _) => _rowIcon(_rowOf(hub) ?? LandingRow.popular),
                  onViewAllForHub: (hub) => _rows[_rowOf(hub)]?.viewAll,
                  onBack: () => Navigator.maybePop(context),
                ),
              ),
            ),
          if (hubs.isNotEmpty && _pending > 0)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: LoadingIndicatorBox()),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Desktop
  // ---------------------------------------------------------------------

  /// A scrolling page with the TV look (BACKLOG-AA50): the backdrop stays put
  /// behind the content, and the name, text and photo sit top-left and scroll
  /// away with the page, as on Plex and Jellyfin web.
  Widget _buildDesktop(List<MediaHub> hubs) {
    final scale = TvLayoutConstants.scaleOf(context);
    final left = (24 * scale).clamp(18.0, 40.0).toDouble();
    return Scaffold(
      body: Stack(
        // The backdrop reaches under the sidebar on a page inside a tab (Feature 76).
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: TvSpotlightBackground(
              item: _contextHeroItem(hubs),
              client: null,
              showInfo: false,
              rasterizeGradients: false,
              fadeRampStart: 0.3,
              fadeRampEnd: 0.75,
            ),
          ),
          CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _buildDesktopHeader(left)),
              if (hubs.isEmpty)
                _pending > 0
                    ? LoadingIndicatorBox.sliver
                    : SliverFillRemaining(hasScrollBody: false, child: Center(child: Text(t.landing.empty)))
              else
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: left),
                    child: HubRowList(
                      key: _railKey,
                      hubs: hubs,
                      inset: true,
                      iconForHub: (hub, _) => _rowIcon(_rowOf(hub) ?? LandingRow.popular),
                      onViewAllForHub: (hub) => _rows[_rowOf(hub)]?.viewAll,
                      onBack: () => Navigator.maybePop(context),
                    ),
                  ),
                ),
              if (hubs.isNotEmpty && _pending > 0)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: LoadingIndicatorBox()),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
          Positioned(
            top: 0,
            left: 0,
            child: AppBarBackButton(
              style: BackButtonStyle.circular,
              focusNode: _backNode,
              onNavigateDown: hubs.isEmpty ? null : () => _railKey.currentState?.requestFocusAtStart(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopHeader(double left) {
    final theme = Theme.of(context);
    final summary = _summary;
    final avatar = _avatar();
    final logo = switch (_landing) {
      CatalogLanding(:final logoPath) => logoPath,
      PersonLanding() => null,
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(left, 72, left, 32),
      child: Row(
        crossAxisAlignment: .start,
        children: [
          if (avatar != null) ...[
            ClipOval(
              child: OptimizedMediaImage(
                client: avatar.$2,
                imagePath: avatar.$1,
                width: 120,
                height: 120,
                fit: BoxFit.cover,
                imageType: ImageType.avatar,
                fallbackIcon: Symbols.person_rounded,
              ),
            ),
            const SizedBox(width: 24),
          ] else if (logo != null) ...[
            TmdbImage(
              url: '$_tmdbLogoBase$logo',
              width: 96,
              height: 48,
              fit: BoxFit.contain,
              errorWidget: (_, _, _) => const SizedBox.shrink(),
            ),
            const SizedBox(width: 24),
          ],
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: TvLayoutConstants.heroContentMaxWidth),
              child: Column(
                crossAxisAlignment: .start,
                children: [
                  Text(
                    _landing.title,
                    style: theme.textTheme.displaySmall?.copyWith(fontWeight: .bold),
                    maxLines: 2,
                    overflow: .ellipsis,
                  ),
                  if (summary != null && summary.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(summary, style: theme.textTheme.bodyLarge, maxLines: 5, overflow: .ellipsis),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// A person's photo and the client that loads it; null for anything else.
  /// The TMDB photo once the bio has loaded; until then (or with no TMDB
  /// match) a Library person's own server photo, which needs that server's
  /// client to load.
  (String, MediaServerClient?)? _avatar() {
    final tmdbPhoto = _person?.profilePath;
    return switch (_landing) {
      PersonLanding() when tmdbPhoto != null => ('$_tmdbProfileBase$tmdbPhoto', null),
      PersonLanding(:final profilePath?, :final serverId?, libraryPersonId: _?) => (
        profilePath,
        context.getMediaClientForServer(ServerId(serverId)),
      ),
      PersonLanding(:final profilePath?) => ('$_tmdbProfileBase$profilePath', null),
      _ => null,
    };
  }

  Widget _buildHeader() {
    final theme = Theme.of(context);
    final landing = _landing;
    final summary = _summary;
    final (String? avatar, MediaServerClient? avatarClient) = _avatar() ?? (null, null);
    final logo = switch (landing) {
      CatalogLanding(:final logoPath) => logoPath,
      PersonLanding() => null,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Row(
        crossAxisAlignment: .start,
        children: [
          if (landing is PersonLanding) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(40),
              child: OptimizedMediaImage(
                client: avatarClient,
                imagePath: avatar,
                width: 80,
                height: 80,
                fit: BoxFit.cover,
                imageType: ImageType.avatar,
                fallbackIcon: Symbols.person_rounded,
              ),
            ),
            const SizedBox(width: 16),
          ] else if (logo != null) ...[
            TmdbImage(
              url: '$_tmdbLogoBase$logo',
              width: 96,
              height: 48,
              fit: BoxFit.contain,
              errorWidget: (_, _, _) => const SizedBox.shrink(),
            ),
            const SizedBox(width: 16),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: .start,
              children: [
                Text(
                  landing.title,
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: .bold),
                  maxLines: 2,
                  overflow: .ellipsis,
                ),
                if (summary != null && summary.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(summary, style: theme.textTheme.bodyMedium, maxLines: 6, overflow: .ellipsis),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // TV
  // ---------------------------------------------------------------------

  /// The page itself as the hero — its name and text over the first loaded
  /// title's backdrop. It stays put while cards are focused, like the
  /// phone/desktop header (Feature 44 TV, 2026-10-17: following focus hid
  /// the cast/genre/studio info behind whichever title was focused).
  MediaItem _contextHeroItem(List<MediaHub> hubs) {
    _tvBackdrop ??= hubs.expand((h) => h.items).map((i) => i.artPath).nonNulls.firstOrNull;
    return MediaItem(
      id: 'landing-hero',
      backend: MediaBackend.plex,
      kind: MediaKind.unknown,
      title: _landing.title,
      summary: _summary,
      artPath: _tvBackdrop,
    );
  }

  Widget _buildTv(List<MediaHub> hubs) {
    final size = MediaQuery.sizeOf(context);
    final scale = TvLayoutConstants.scaleForSize(size);
    final spotlightTop = 64.0 * scale;
    final railTop = spotlightTop + _tvHeroContentHeight + TvLayoutConstants.railGap(scale);
    final spotlightLeft = (24 * scale).clamp(18.0, 40.0).toDouble();
    // A person's photo sits left of their name and bio, as on phone/desktop.
    final avatarSize = 120.0 * scale;
    final avatar = _avatar();
    final textLeft = avatar == null ? spotlightLeft : spotlightLeft + avatarSize + 24 * scale;
    void focusRail() => _railKey.currentState?.requestFocusAtStart();

    return Scaffold(
      body: Stack(
        // The backdrop reaches under the sidebar on a page inside a tab (Feature 76).
        clipBehavior: Clip.none,
        children: [
          TvSpotlightBackground(
            item: _contextHeroItem(hubs),
            client: null,
            hideSpoilers: false,
            contentTop: spotlightTop,
            contentBottom: (size.height - railTop).clamp(0.0, double.infinity).toDouble(),
            contentLeft: textLeft,
            contentAlignment: Alignment.topLeft,
            compact: true,
            showPrimaryAction: false,
            onContentHeightChanged: (height) {
              if (height == _tvHeroContentHeight) return;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => _tvHeroContentHeight = height);
              });
            },
          ),
          if (avatar != null)
            Positioned(
              top: spotlightTop,
              left: spotlightLeft,
              child: ClipOval(
                child: OptimizedMediaImage(
                  client: avatar.$2,
                  imagePath: avatar.$1,
                  width: avatarSize,
                  height: avatarSize,
                  fit: BoxFit.cover,
                  imageType: ImageType.avatar,
                  fallbackIcon: Symbols.person_rounded,
                ),
              ),
            ),
          Positioned(
            top: 0,
            left: 0,
            child: Row(
              mainAxisSize: .min,
              children: [
                AppBarBackButton(
                  style: BackButtonStyle.circular,
                  focusNode: _backNode,
                  onNavigateDown: hubs.isEmpty ? null : focusRail,
                ),
              ],
            ),
          ),
          if (hubs.isEmpty)
            Center(child: _pending > 0 ? const LoadingIndicatorBox(size: 32) : Text(t.landing.empty))
          else
            Positioned(
              left: 0,
              right: 0,
              top: railTop,
              bottom: TvLayoutConstants.railBottomSafeMargin(scale),
              // `Align` loosens the Positioned's tight height so HubRowList's
              // own height clamp applies (BACKLOG-Y24).
              child: Align(
                alignment: Alignment.topLeft,
                child: HubRowList(
                  key: _railKey,
                  spotlight: true,
                  hubs: hubs,
                  iconForHub: (hub, _) => _rowIcon(_rowOf(hub) ?? LandingRow.popular),
                  onViewAllForHub: (hub) => _rows[_rowOf(hub)]?.viewAll,
                  onNavigateUp: _backNode.requestFocus,
                  onBack: () => Navigator.maybePop(context),
                  tvCardScale: 0.625,
                  // The hero stays on the page's own info, so each poster
                  // carries its title (Feature 44 TV, 2026-10-17).
                  showsCaption: true,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
