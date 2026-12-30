import 'dart:async';

import 'package:flutter/foundation.dart';

import '../connection/connection.dart';
import '../connection/connection_registry.dart';
import '../connection/request_service_connection.dart';
import '../connection/request_service_registry.dart';
import '../media/discover_media_item.dart';
import '../media/discover_grid_query.dart';
import '../media/landing_context.dart';
import '../media/studio_or_network.dart';
import '../media/seerr_curated_catalog.dart';
import '../media/seerr_media_detail.dart';
import '../media/seerr_request_options.dart';
import '../mixins/disposable_change_notifier_mixin.dart';
import '../profiles/profile_request_service_registry.dart';
import '../services/search/phrase_query.dart';
import '../services/search/theme_search.dart';
import '../services/row_item_limit.dart';
import '../services/scrunch_sync_client.dart';
import '../services/seerr_auto_connect_service.dart';
import '../services/seerr_client.dart';
import '../services/settings_service.dart';
import '../utils/app_logger.dart';
import '../utils/future_extensions.dart';

/// Shown in Settings — see [SeerrProvider.connectionStatus].
enum SeerrConnectionStatus { notSet, notConnected, connected }

/// Owns the active profile's Seerr session: which base connection it's
/// bound to, the client logged in as that profile's own account, and the
/// Discover Movies/Discover TV/My Requests data shown on the Discover
/// screen (BACKLOG-D5) and search screen (BACKLOG-D6).
///
/// Rebinds on profile switch the same way `TraktAccountProvider` does — a
/// monotonic `_bindingGeneration` guards against a slow rebind from a
/// profile the user has since switched away from clobbering the new one's
/// state.
class SeerrProvider extends ChangeNotifier with DisposableChangeNotifierMixin {
  SeerrProvider({
    required RequestServiceRegistry registry,
    required ProfileRequestServiceRegistry profileRegistry,
    ConnectionRegistry? connections,
  }) : _registry = registry,
       _profileRegistry = profileRegistry,
       _connections = connections;

  final RequestServiceRegistry _registry;
  final ProfileRequestServiceRegistry _profileRegistry;

  /// Looks up the Jellyfin connection a plugin-proxied Seerr connection is
  /// linked to (see [SeerrAutoConnectService.connectViaPlugin]).
  final ConnectionRegistry? _connections;

  SeerrClient? _client;
  String _activeProfileId = '';
  int _bindingGeneration = 0;

  /// True once a base connection AND the active profile's own login both
  /// exist — independent of whether that login is currently succeeding
  /// (see [errorMessage] for that).
  bool _isConfigured = false;
  bool get isConfigured => _isConfigured;

  /// Exposed so callers with their own TMDB-id-keyed lookups (e.g. the
  /// detail page's trailer/rating fetch, #29) can reuse this connection's
  /// already-authenticated client instead of requiring a separate TMDB key.
  SeerrClient? get client => _client;

  String? _baseUrl;
  String? get baseUrl => _baseUrl;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  /// Three states shown in Settings — deliberately just these three, not a
  /// fourth "active"/"idle" split: `isLoading` flips on every background
  /// refresh (every profile switch, every request submitted), which would
  /// make a status label flicker distractingly rather than convey anything
  /// useful about the connection itself.
  SeerrConnectionStatus get connectionStatus {
    if (!_isConfigured) return SeerrConnectionStatus.notSet;
    return _errorMessage == null ? SeerrConnectionStatus.connected : SeerrConnectionStatus.notConnected;
  }

  List<DiscoverMediaItem> _discoverMovies = const [];
  List<DiscoverMediaItem> get discoverMovies => _discoverMovies;

  List<DiscoverMediaItem> _discoverTv = const [];
  List<DiscoverMediaItem> get discoverTv => _discoverTv;

  List<SeerrRequest> _myRequests = const [];
  List<SeerrRequest> get myRequests => _myRequests;

  List<SeerrRequest> _serverRequests = const [];

  /// Every person on the server's requests (not just the signed-in profile's) —
  /// drives both Discovery's "hide already requested" filter and the
  /// "Family current requests" section. Falls back to empty if the
  /// server-wide fetch fails, in which case callers should still use
  /// [myRequests] for the filter.
  List<SeerrRequest> get serverRequests => _serverRequests;

  /// Overlays own-request statuses, then drops owned/already-requested
  /// titles — the one entry point every Discovery row/grid should use
  /// (BACKLOG-AA1). Search deliberately does not (see `overlayRequestStatus`).
  ///
  /// UI-04: also drops titles a media server has that Seerr hasn't caught up
  /// on (its status still "unknown" or "not requested"), once the library
  /// index ([libraryIndex]) is in; see [loadLibraryIndex] for when.
  List<DiscoverMediaItem> prepareForDiscovery(List<DiscoverMediaItem> items) {
    final result = _filterForDiscovery(items);
    // Until the whole index applies, remember what Discovery has shown, so the index never takes
    // away a card that's already on screen.
    if (!_ownedFullyApplied) {
      for (final item in result) {
        (item.mediaType == DiscoverMediaKind.tv ? _shownShows : _shownMovies).add(item.tmdbId);
      }
    }
    return result;
  }

  /// [prepareForDiscovery]'s filtering alone, without noting what was shown.
  List<DiscoverMediaItem> _filterForDiscovery(List<DiscoverMediaItem> items) {
    final prepared = applyRestrictions(
      hideOwnedOrRequested(overlayRequestStatus(items, _myRequests), [..._serverRequests, ..._myRequests]),
    );
    final owned = _owned;
    return owned == null
        ? prepared
        : prepared
              .where((i) => !(i.mediaType == DiscoverMediaKind.tv ? owned.shows : owned.movies).contains(i.tmdbId))
              .toList();
  }

  /// Hides more from Discovery rows on top of [prepareForDiscovery]: the
  /// watched and "Not interested" titles, set by the session (it needs the
  /// watched cache). Only counted when topping rows up ([_topUpShortRows]);
  /// the rows apply it themselves, so the Hide watched setting keeps working
  /// as it does.
  List<DiscoverMediaItem> Function(List<DiscoverMediaItem> items)? rowFilter;

  /// Every TMDB id the media servers have, for one kind, set by the session
  /// (it needs the media servers). The same once-per-session library index
  /// [libraryLookup] and Discovery's "in your library" tick read. Throws
  /// while no server can answer, so the next [loadLibraryIndex] tries again.
  Future<Set<int>> Function({required bool isShow})? libraryIndex;

  /// The owned titles [prepareForDiscovery] hides (UI-04). When the index
  /// comes in it applies at once, except to titles Discovery has already
  /// shown (they wait for the next list [refresh]), so a card never
  /// disappears from under the focus.
  ({Set<int> movies, Set<int> shows})? _owned;
  ({Set<int> movies, Set<int> shows})? _ownedLoaded;
  Future<void>? _ownedLoad;
  bool _ownedFullyApplied = false;
  final Set<int> _shownMovies = {};
  final Set<int> _shownShows = {};
  int _libraryGeneration = 0;

  /// How long the first [refresh] waits for the library index before it
  /// shows its rows (measured on the test server: about a second alone, and
  /// about 4.6 s in the app's own start-up rush); later than that, the index
  /// applies when it comes in, as above.
  static const _libraryIndexWait = Duration(seconds: 3);

  /// Loads the library index (once; again after a failure). Started as soon
  /// as the profile binds, so it's usually in before the first rows.
  Future<void> loadLibraryIndex() {
    final load = libraryIndex;
    if (load == null || _ownedLoaded != null) return Future.value();
    return _ownedLoad ??= () async {
      final generation = _libraryGeneration;
      final stopwatch = Stopwatch()..start();
      try {
        final kinds = await Future.wait([load(isShow: false), load(isShow: true)]);
        if (isDisposed || generation != _libraryGeneration) return;
        final loaded = (movies: kinds[0], shows: kinds[1]);
        _ownedLoaded = loaded;
        _owned = (movies: loaded.movies.difference(_shownMovies), shows: loaded.shows.difference(_shownShows));
        _ownedFullyApplied =
            _owned!.movies.length == loaded.movies.length && _owned!.shows.length == loaded.shows.length;
        appLogger.i(
          'SeerrProvider: library index ready in ${stopwatch.elapsedMilliseconds} ms '
          '(${kinds[0].length} movies, ${kinds[1].length} shows; '
          '${loaded.movies.length - _owned!.movies.length + loaded.shows.length - _owned!.shows.length} '
          'already on screen wait for the next refresh)',
        );
        // Rows not built yet pick it up; rows on screen lose nothing.
        safeNotifyListeners();
      } catch (e) {
        appLogger.i('SeerrProvider: library index not available yet: $e');
      } finally {
        if (generation == _libraryGeneration) _ownedLoad = null;
      }
    }();
  }

  /// A list refresh lays the rows out again anyway: the whole index applies.
  void _applyWholeLibraryIndex() {
    final loaded = _ownedLoaded;
    if (loaded == null) return;
    _owned = loaded;
    _ownedFullyApplied = true;
    _shownMovies.clear();
    _shownShows.clear();
  }

  /// The active profile's synced content restrictions (BACKLOG-X4), read
  /// live so a sync that lands mid-session applies on the next filter call.
  DiscoveryRestrictions get restrictions {
    final svc = SettingsService.instance;
    final id = _activeProfileId;
    final enabled = svc.read(
      id.isEmpty
          ? SettingsService.discoveryRestrictionsEnabled
          : SettingsService.discoveryRestrictionsEnabledForProfile(id),
    );
    if (!enabled) return DiscoveryRestrictions.none;
    final cert = svc.read(
      id.isEmpty
          ? SettingsService.discoveryMaxMovieCertification
          : SettingsService.discoveryMaxMovieCertificationForProfile(id),
    );
    final genres = svc.read(
      id.isEmpty ? SettingsService.discoveryExcludedGenres : SettingsService.discoveryExcludedGenresForProfile(id),
    );
    return DiscoveryRestrictions(
      excludedGenreIds: DiscoveryRestrictions.parseGenreIds(genres),
      maxMovieCertification: cert,
    );
  }

  /// Drops items the active profile's restrictions disallow. Also used on
  /// the Server Requests list so a restricted profile can't see titles it
  /// couldn't discover.
  List<DiscoverMediaItem> applyRestrictions(List<DiscoverMediaItem> items) {
    final r = restrictions;
    return r.isEmpty ? items : items.where(r.allows).toList();
  }

  /// The UK `certificationLte` to send for [kind]'s server-side-filterable
  /// fetches, or null when uncapped (BACKLOG-X4 follow-up, UK strict).
  String? _ukCap(DiscoverMediaKind kind) => restrictions.ukCapFor(kind);

  /// UK certifications already looked up, keyed `kind:tmdbId` - ratings don't
  /// depend on the profile, so this survives profile switches.
  final _ukCertificationCache = <String, String?>{};

  Future<String?> _ukCertificationOf(DiscoverMediaItem item) async {
    final key = '${item.mediaType.id}:${item.tmdbId}';
    if (_ukCertificationCache.containsKey(key)) return _ukCertificationCache[key];
    final client = _client;
    if (client == null) return null;
    final detail = item.mediaType == DiscoverMediaKind.movie
        ? await client.getMovieDetail(item.tmdbId)
        : await client.getTvDetail(item.tmdbId);
    return _ukCertificationCache[key] = detail.ukCertification;
  }

  /// The rating cap for results Seerr can't filter server-side (trending,
  /// similar/recommendations, filmographies, search): each title's UK rating
  /// is looked up (cached) and checked strictly.
  Future<List<DiscoverMediaItem>> _restrictByRating(List<DiscoverMediaItem> items) =>
      restrictByUkRating(items, restrictions, ukCertificationOf: _ukCertificationOf);

  List<DiscoverMediaItem> _trending = const [];

  /// Trending movies, filtered client-side from a single combined fetch —
  /// used by both the Home page rows and the Discover Movies screen.
  List<DiscoverMediaItem> get trendingMovies => _trending.where((i) => i.mediaType == DiscoverMediaKind.movie).toList();

  /// Trending TV, filtered client-side — see [trendingMovies].
  List<DiscoverMediaItem> get trendingTv => _trending.where((i) => i.mediaType == DiscoverMediaKind.tv).toList();

  /// Called whenever the active profile changes (or on initial load), the
  /// same seam `TraktAccountProvider.onActiveProfileChanged` uses.
  Future<void> onActiveProfileChanged(String? profileId) async {
    if (isDisposed) return;
    final id = profileId ?? '';
    final generation = ++_bindingGeneration;
    if (id != _activeProfileId) {
      // Another profile is another library (UI-04).
      _libraryGeneration++;
      _owned = null;
      _ownedLoaded = null;
      _ownedLoad = null;
      _ownedFullyApplied = false;
      _shownMovies.clear();
      _shownShows.clear();
      _inLibrary.clear();
      _notInLibrary.clear();
    }
    _activeProfileId = id;
    await _rebind(id, generation);
  }

  /// Re-reads the registries (e.g. after the plugin sync adds/edits a
  /// connection) without waiting for a profile switch.
  Future<void> reloadConnection() => _rebind(_activeProfileId, ++_bindingGeneration);

  /// The retry card's action (UI-31): signs in again when that is what
  /// failed, else reloads the lists.
  Future<void> retry() => _client == null ? reloadConnection() : refresh();

  Future<void> _rebind(String profileId, int generation) async {
    appLogger.i('SeerrProvider: _rebind starting for profile "$profileId" (generation $generation)');
    // Start the library index now, before Seerr sign-in, so it's in before the first rows (UI-04).
    unawaited(loadLibraryIndex());
    final connections = await _registry.list();
    appLogger.i('SeerrProvider: found ${connections.length} base connection(s)');
    if (connections.isEmpty) {
      _setUnconfigured(profileId, generation);
      return;
    }
    final base = connections.firstWhere((c) => c.isDefault, orElse: () => connections.first);
    appLogger.i('SeerrProvider: using connection ${base.id} (baseUrl: ${base.baseUrl})');
    final profileConnection = await _profileRegistry.get(profileId, base.id);
    appLogger.i('SeerrProvider: profile connection row found: ${profileConnection != null}');
    final apiKey = base.apiKey;
    final seerrUserId = profileConnection?.seerrUserId;
    // Through the plugin's proxy (no key on the device), or BACKLOG-D1's
    // admin API key + Seerr user id typed in by hand. The old per-profile
    // email+password login was fully replaced, so a connection with neither
    // is simply unconfigured.
    final jellyfin = await _linkedJellyfin(base);
    final viaPlugin = jellyfin != null;
    if (seerrUserId == null || (!viaPlugin && (apiKey == null || apiKey.isEmpty))) {
      _setUnconfigured(profileId, generation);
      return;
    }
    if (!_isCurrentBinding(profileId, generation)) {
      appLogger.i('SeerrProvider: _rebind superseded before auth (profile/generation changed)');
      return;
    }

    final client = SeerrClient(baseUrl: viaPlugin ? seerrProxyBaseUrl(jellyfin.baseUrl) : base.baseUrl);
    try {
      if (viaPlugin) {
        await client.authenticateViaPlugin(
          jellyfinHeaders: scrunchSyncAuthHeaders(accessToken: jellyfin.accessToken, deviceId: jellyfin.deviceId),
        );
        appLogger.i('SeerrProvider: plugin proxy auth succeeded (seerrUserId $seerrUserId)');
      } else {
        await client.authenticateWithApiKey(apiKey: apiKey!, seerrUserId: seerrUserId);
        appLogger.i('SeerrProvider: API-key auth succeeded (seerrUserId $seerrUserId)');
      }
    } catch (e, st) {
      appLogger.w('SeerrProvider: API-key auth failed for profile $profileId', error: e, stackTrace: st);
      client.close();
      if (!_isCurrentBinding(profileId, generation)) return;
      _client = null;
      _isConfigured = true;
      _baseUrl = base.baseUrl;
      _errorMessage = 'Sign-in failed: $e';
      _discoverMovies = const [];
      _discoverTv = const [];
      _myRequests = const [];
      _serverRequests = const [];
      _trending = const [];
      safeNotifyListeners();
      return;
    }

    if (!_isCurrentBinding(profileId, generation)) {
      appLogger.i('SeerrProvider: _rebind superseded after auth (profile/generation changed)');
      client.close();
      return;
    }
    _catalogGenresCache.clear();
    _catalogCompanyPagesCache.clear();
    _client?.close();
    _client = client;
    _isConfigured = true;
    _baseUrl = base.baseUrl;
    _errorMessage = null;
    safeNotifyListeners();
    appLogger.i('SeerrProvider: isConfigured=true, starting refresh()');
    unawaited(refresh());
  }

  /// The Jellyfin connection [base] goes through, when it's a plugin-proxied
  /// connection whose Jellyfin connection still exists.
  Future<JellyfinConnection?> _linkedJellyfin(RequestServiceConnection base) async {
    final linkedId = base.linkedConnectionId;
    if (linkedId == null || _connections == null) return null;
    final connection = await _connections.get(linkedId);
    return connection is JellyfinConnection ? connection : null;
  }

  /// Binds [client] directly, skipping sign-in — for tests of calls that
  /// only need a client (e.g. [searchTheme]).
  @visibleForTesting
  void debugUseClient(SeerrClient client) {
    _client = client;
    _isConfigured = true;
  }

  void _setUnconfigured(String profileId, int generation) {
    appLogger.i('SeerrProvider: setting unconfigured for profile "$profileId"');
    if (!_isCurrentBinding(profileId, generation)) {
      appLogger.i('SeerrProvider: _setUnconfigured superseded (profile/generation changed)');
      return;
    }
    _client?.close();
    _client = null;
    _isConfigured = false;
    _baseUrl = null;
    _errorMessage = null;
    _discoverMovies = const [];
    _discoverTv = const [];
    _myRequests = const [];
    _serverRequests = const [];
    _trending = const [];
    _catalogGenresCache.clear();
    _catalogCompanyPagesCache.clear();
    safeNotifyListeners();
  }

  bool _isCurrentBinding(String profileId, int generation) =>
      !isDisposed && profileId == _activeProfileId && generation == _bindingGeneration;

  bool _polling = false;

  /// Whether a title is in the person's library, set by the session (it needs the media servers).
  /// Used to tell a request Seerr has not caught up on from one that is really still waiting.
  Future<bool> Function(DiscoverMediaItem item)? libraryLookup;
  final Set<int> _inLibrary = {};

  /// "Not in the library" answers, kept for the session like the yes ones
  /// (SP-14), so every refresh doesn't ask the servers about the same
  /// requests again. A failed lookup isn't kept.
  final Set<int> _notInLibrary = {};

  static const _libraryCheckConcurrency = 4;

  static int _libraryKey(SeerrRequest r) => r.media.tmdbId * 2 + (r.media.mediaType == DiscoverMediaKind.tv ? 1 : 0);

  static bool _awaitsLibraryCheck(SeerrRequest r) =>
      r.status == RequestStatus.notRequested && r.approvalStatus != RequestApprovalStatus.declined;

  /// A request Seerr still lists as "not requested" but whose title is already in the library is
  /// treated as available, so it leaves My Requests and the notifications call it available.
  ///
  /// SP-14: with the library index in ([loadLibraryIndex]) this asks no server at all; before
  /// that, four titles at a time instead of one after another.
  Future<List<SeerrRequest>> _reconcileWithLibrary(List<SeerrRequest> requests) async {
    final lookup = libraryLookup;
    if (lookup == null) return requests;
    final index = _ownedLoaded;
    bool? known(SeerrRequest r) {
      if (index != null) {
        return (r.media.mediaType == DiscoverMediaKind.tv ? index.shows : index.movies).contains(r.media.tmdbId);
      }
      final key = _libraryKey(r);
      if (_inLibrary.contains(key)) return true;
      if (_notInLibrary.contains(key)) return false;
      return null;
    }

    final unknown = <int, SeerrRequest>{
      for (final r in requests)
        if (_awaitsLibraryCheck(r) && known(r) == null) _libraryKey(r): r,
    };
    await collectInBatches(
      unknown.values.toList(),
      concurrency: _libraryCheckConcurrency,
      lookup: (r) async {
        try {
          (await lookup(r.media) ? _inLibrary : _notInLibrary).add(_libraryKey(r));
        } catch (_) {
          // Not kept: asked again on the next refresh.
        }
        return null;
      },
    );
    return [
      for (final r in requests)
        if (_awaitsLibraryCheck(r) && (known(r) ?? false)) r.withStatus(RequestStatus.available) else r,
    ];
  }

  /// Whether two request lists show the same thing: the same requests, in the same order, with
  /// the same status, progress and title details (SP-07).
  @visibleForTesting
  static bool sameRequests(List<SeerrRequest> a, List<SeerrRequest> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i], y = b[i];
      if (x.id != y.id ||
          x.status != y.status ||
          x.approvalStatus != y.approvalStatus ||
          x.requestedAt != y.requestedAt ||
          x.requestedByName != y.requestedByName ||
          x.progress != y.progress ||
          x.estimatedCompletion != y.estimatedCompletion ||
          x.media.tmdbId != y.media.tmdbId ||
          x.media.mediaType != y.media.mediaType ||
          x.media.requestStatus != y.media.requestStatus ||
          x.media.title != y.media.title ||
          x.media.posterPath != y.media.posterPath ||
          x.media.backdropPath != y.media.backdropPath ||
          x.media.year != y.media.year) {
        return false;
      }
    }
    return true;
  }

  /// What Home's rows read from this provider, as one value that changes only when they would
  /// look different: the Trending and request lists, and the library index behind
  /// [prepareForDiscovery]. Home rebuilds on a change to this (SP-07), not on every
  /// notification (a refresh starting, a Discovery-only list).
  Object get homeRowsKey => (_isConfigured, _trending, _myRequests, _serverRequests, _owned);

  /// Reloads only the profile's own requests (the light call the notifications poll with),
  /// without touching Discover. No-op when not connected, or while a poll is already running.
  Future<void> pollRequests() async {
    final client = _client;
    if (client == null || _polling || isDisposed) return;
    _polling = true;
    final profileId = _activeProfileId;
    final generation = _bindingGeneration;
    try {
      final requests = await _reconcileWithLibrary(await client.fetchMyRequests());
      if (!_isCurrentBinding(profileId, generation)) return;
      // SP-07: most polls find nothing new; announcing them rebuilt Home and Discovery every
      // five minutes, a hitch on a TV box.
      if (sameRequests(_myRequests, requests)) return;
      _myRequests = requests;
      safeNotifyListeners();
    } catch (e) {
      appLogger.w('SeerrProvider: request poll failed', error: e);
    } finally {
      _polling = false;
    }
  }

  int _requestsRound = 0;

  /// Reloads the own and server-wide request lists only (SP-17): after a
  /// request, a cancel or a refresh of one, Discover and Trending haven't
  /// changed, and a full [refresh] was 7–10 calls each time.
  ///
  /// [cancelled] is the title of a request just cancelled: once no request
  /// for it is left, its Discover cards stop carrying the old "requested"
  /// status (Seerr's own lists still say so until they are next fetched),
  /// so it can be suggested again. [mediaDeleted]: its files went too.
  Future<void> refreshRequests({DiscoverMediaItem? cancelled, bool mediaDeleted = false}) async {
    final client = _client;
    if (client == null || isDisposed) return;
    final profileId = _activeProfileId;
    final generation = _bindingGeneration;
    final round = ++_requestsRound;
    try {
      final mine = client.fetchMyRequests().then(_reconcileWithLibrary);
      final server = client
          .fetchServerRequests()
          .then((list) async => _reconcileWithLibrary(latestRequestPerTitle(await _restrictRequests(list))))
          .then<List<SeerrRequest>?>((list) => list)
          .catchError((Object e) {
            appLogger.w('SeerrProvider: server requests fetch failed, keeping the last list', error: e);
            return null;
          });
      final myRequests = await mine;
      final serverRequests = await server ?? _serverRequests;
      if (!_isCurrentBinding(profileId, generation) || round != _requestsRound) return;
      final cancelledChanged =
          cancelled != null && _forgetRequestedStatus(cancelled, myRequests, serverRequests, mediaDeleted);
      if (!cancelledChanged && sameRequests(_myRequests, myRequests) && sameRequests(_serverRequests, serverRequests)) {
        return;
      }
      _myRequests = myRequests;
      _serverRequests = serverRequests;
      safeNotifyListeners();
    } catch (e) {
      appLogger.w('SeerrProvider: requests refresh failed', error: e);
    }
  }

  /// Puts [title] back to "not requested" in the cached Discover and Trending
  /// lists once no request for it is left. True when a list changed.
  bool _forgetRequestedStatus(
    DiscoverMediaItem title,
    List<SeerrRequest> myRequests,
    List<SeerrRequest> serverRequests,
    bool mediaDeleted,
  ) {
    bool same(DiscoverMediaItem i) => i.tmdbId == title.tmdbId && i.mediaType == title.mediaType;
    if ([...myRequests, ...serverRequests].any((r) => same(r.media))) return false;
    const requested = {RequestStatus.pending, RequestStatus.approved, RequestStatus.processing};
    const owned = {RequestStatus.available, RequestStatus.partiallyAvailable};
    bool stale(DiscoverMediaItem i) =>
        same(i) && (requested.contains(i.requestStatus) || (mediaDeleted && owned.contains(i.requestStatus)));
    var changed = false;
    List<DiscoverMediaItem> reset(List<DiscoverMediaItem> items) {
      if (!items.any(stale)) return items;
      changed = true;
      return [for (final i in items) stale(i) ? i.copyWith(requestStatus: RequestStatus.notRequested) : i];
    }

    _discoverMovies = reset(_discoverMovies);
    _discoverTv = reset(_discoverTv);
    _trending = reset(_trending);
    return changed;
  }

  /// Reloads Discover Movies, Discover TV, and My Requests. No-op when not
  /// configured or not currently signed in.
  Future<void> refresh() async {
    final client = _client;
    if (client == null) {
      appLogger.i('SeerrProvider: refresh() no-op, _client is null');
      return;
    }
    appLogger.i('SeerrProvider: refresh() fetching movies/tv/requests');
    _isLoading = true;
    safeNotifyListeners();
    final libraryIndexLoad = loadLibraryIndex();
    final round = ++_refreshRound;
    try {
      final movies = _rowPages(
        (page) => client.fetchDiscoverMovies(page: page, maxCertification: _ukCap(DiscoverMediaKind.movie)),
      );
      final tv = _rowPages(
        (page) => client.fetchDiscoverTv(page: page, maxCertification: _ukCap(DiscoverMediaKind.tv)),
      );
      // The library check runs as each request list comes in, alongside the
      // Discover and Trending fetches, not after them (SP-14).
      final requests = client.fetchMyRequests().then(_reconcileWithLibrary);
      final serverWide = client
          .fetchServerRequests()
          .catchError((Object e) {
            appLogger.w('SeerrProvider: server requests fetch failed, falling back to own requests only', error: e);
            return const <SeerrRequest>[];
          })
          .then((list) async => _reconcileWithLibrary(latestRequestPerTitle(await _restrictRequests(list))));
      // Trending mixes movies and TV, so each kind's row gets about half.
      final trending = _rowPages((page) => client.fetchTrending(page: page), rowsSharingPage: 2);
      _moviesPages = await movies;
      _tvPages = await tv;
      _discoverMovies = _moviesPages!.items;
      _discoverTv = _tvPages!.items;
      _myRequests = await requests;
      _serverRequests = await serverWide;
      final trendingRead = await trending;
      _trending = await _restrictByRating(trendingRead.items);
      _trendingPages = _RowPages(_trending, pages: trendingRead.pages, ended: trendingRead.ended);
      // UI-04: the first rows wait (briefly) for the library index; titles
      // held back because they were on screen go now, with the new lists.
      if (_ownedLoaded == null && _shownMovies.isEmpty && _shownShows.isEmpty) {
        await libraryIndexLoad.timeout(_libraryIndexWait, onTimeout: () {});
      }
      _applyWholeLibraryIndex();
      _errorMessage = null;
      appLogger.i(
        'SeerrProvider: refresh() done — movies=${_discoverMovies.length} tv=${_discoverTv.length} '
        'requests=${_myRequests.length} server=${_serverRequests.length} trending=${_trending.length}',
      );
    } catch (e, st) {
      appLogger.w('SeerrProvider: refresh failed', error: e, stackTrace: st);
      _errorMessage = 'Failed to load Seerr content: $e';
    } finally {
      _isLoading = false;
      safeNotifyListeners();
    }
    if (_errorMessage == null) await _topUpShortRows(client, round);
  }

  /// BACKLOG-AA39: a row's first Seerr pages — page 1, plus more (up to 3)
  /// while that's fewer titles than the row length (Settings → Display)
  /// asks for. [rowsSharingPage] rows split one page between them.
  static Future<_RowPages> _rowPages(
    Future<List<DiscoverMediaItem>> Function(int page) fetch, {
    int rowsSharingPage = 1,
  }) async {
    final want = RowItemLimit.read() * rowsSharingPage;
    final items = [...await fetch(1)];
    var pages = 1;
    var ended = items.isEmpty;
    for (var page = 2; page <= 3 && !ended && items.length < want; page++) {
      final next = await fetch(page);
      if (next.isEmpty) {
        ended = true;
        break;
      }
      items.addAll(next);
      pages = page;
    }
    return _RowPages(items, pages: pages, ended: ended);
  }

  /// Pages read so far for the Popular movies, Popular TV and Trending rows.
  _RowPages? _moviesPages;
  _RowPages? _tvPages;
  _RowPages? _trendingPages;
  int _refreshRound = 0;

  /// The last page [_topUpShortRows] reads for a row.
  static const _topUpLastPage = 6;

  /// UI-16: with owned, requested and watched titles hidden, Trending and
  /// Popular came out short (TV: Trending 5, Popular 4). Reads further pages,
  /// up to [_topUpLastPage], until each row has its row length (Settings →
  /// Display) after the same filters - the View All grid's keep-fetching
  /// (AA1), for rows. Runs after the rows are up; cards only get added at the
  /// end, never taken away.
  Future<void> _topUpShortRows(SeerrClient client, int round) async {
    final want = RowItemLimit.read();
    int visible(List<DiscoverMediaItem> items, [DiscoverMediaKind? kind]) {
      final ofKind = kind == null ? items : items.where((i) => i.mediaType == kind).toList();
      final filtered = _filterForDiscovery(ofKind);
      return (rowFilter?.call(filtered) ?? filtered).length;
    }

    bool current() => !isDisposed && round == _refreshRound && identical(client, _client);

    Future<_RowPages?> topUp(
      _RowPages? read,
      bool Function(List<DiscoverMediaItem> items) short,
      Future<List<DiscoverMediaItem>> Function(int page) fetch,
    ) async {
      if (read == null || read.ended || !short(read.items)) return null;
      final items = [...read.items];
      var pages = read.pages;
      var ended = false;
      while (pages < _topUpLastPage && short(items) && current()) {
        final next = await fetch(pages + 1);
        if (next.isEmpty) {
          ended = true;
          break;
        }
        final seen = {for (final i in items) (i.mediaType, i.tmdbId)};
        items.addAll(next.where((i) => seen.add((i.mediaType, i.tmdbId))));
        pages++;
      }
      return pages == read.pages && !ended ? null : _RowPages(items, pages: pages, ended: ended);
    }

    try {
      final results = await Future.wait([
        topUp(
          _moviesPages,
          (items) => visible(items) < want,
          (page) => client.fetchDiscoverMovies(page: page, maxCertification: _ukCap(DiscoverMediaKind.movie)),
        ),
        topUp(
          _tvPages,
          (items) => visible(items) < want,
          (page) => client.fetchDiscoverTv(page: page, maxCertification: _ukCap(DiscoverMediaKind.tv)),
        ),
        topUp(
          _trendingPages,
          (items) => visible(items, DiscoverMediaKind.movie) < want || visible(items, DiscoverMediaKind.tv) < want,
          (page) async => _restrictByRating(await client.fetchTrending(page: page)),
        ),
      ]);
      if (!current()) return;
      final [movies, tv, trending] = results;
      if (movies == null && tv == null && trending == null) return;
      if (movies != null) _discoverMovies = (_moviesPages = movies).items;
      if (tv != null) _discoverTv = (_tvPages = tv).items;
      if (trending != null) _trending = (_trendingPages = trending).items;
      appLogger.d(
        'SeerrProvider: topped up short rows (pages: movies ${_moviesPages?.pages}, '
        'tv ${_tvPages?.pages}, trending ${_trendingPages?.pages})',
      );
      safeNotifyListeners();
    } catch (e) {
      appLogger.d('SeerrProvider: topping up short rows failed', error: e);
    }
  }

  /// Searches Discover Movies + TV together (BACKLOG-D6's unified search).
  /// Returns an empty list rather than throwing when not configured, so
  /// search screen callers don't need a separate `isConfigured` branch.
  Future<List<DiscoverMediaItem>> search(String query) async {
    final client = _client;
    if (client == null) return const [];
    return _restrictByRating(await client.search(query));
  }

  /// Server Requests shows other people's requests, so it gets the same cap
  /// (a restricted profile can't see titles it couldn't discover).
  Future<List<SeerrRequest>> _restrictRequests(List<SeerrRequest> requests) async {
    if (restrictions.capRank == null) return requests;
    final allowed = (await _restrictByRating(
      requests.map((r) => r.media).toList(),
    )).map((m) => (m.mediaType, m.tmdbId)).toSet();
    return requests.where((r) => allowed.contains((r.media.mediaType, r.media.tmdbId))).toList();
  }

  /// The person (actor/director) half of a search (BACKLOG-X1) — see
  /// [SeerrClient.searchPeople]'s own doc for why this is a separate call
  /// from [search] rather than one combined response.
  Future<List<SeerrCastMember>> searchPeople(String query) async {
    final client = _client;
    if (client == null) return const [];
    return client.searchPeople(query);
  }

  /// Feature 47 / BACKLOG-AA30: Discover titles for a phrase like "show me
  /// Halloween movies" — the theme as a TMDB keyword, any genres named, for
  /// each kind asked for — split into in-library and to-request. The
  /// profile's restrictions (X4 rating cap, excluded genres) apply as in
  /// Discovery; owned/requested titles are kept (owned ones are the
  /// "in your library" group). Empty, never throws, when Seerr isn't set up
  /// or nothing resolves.
  Future<ThemeSearchResult> searchTheme(PhraseQuery query) async {
    final client = _client;
    if (client == null || !query.hasTheme) return ThemeSearchResult.empty(query);
    try {
      final themeKeyword = query.theme == null ? null : await _keywordId(client, query.theme!);
      final kinds = [if (query.wantsMovies) DiscoverMediaKind.movie, if (query.wantsTv) DiscoverMediaKind.tv];
      final perKind = await Future.wait(kinds.map((kind) => _themeTitles(client, query, kind, themeKeyword)));
      return ThemeSearchResult.split(query, perKind);
    } catch (e, st) {
      appLogger.w('SeerrProvider: theme search failed', error: e, stackTrace: st);
      return ThemeSearchResult.empty(query);
    }
  }

  /// Pages fetched per kind — 40 titles, enough for both groups.
  static const _themePages = 2;

  /// Fewer than this with a genre + keyword ("action summer" → 8) falls back
  /// to the keyword alone, which is what the phrase is mostly about.
  static const _themeMinResults = 5;

  Future<List<DiscoverMediaItem>> _themeTitles(
    SeerrClient client,
    PhraseQuery query,
    DiscoverMediaKind kind,
    int? themeKeyword,
  ) async {
    final genreIds = <int>[];
    final keywords = <int>[if (themeKeyword != null) themeKeyword];
    final genreNames = await _genreIdsByName(client, kind);
    for (final genre in query.genres) {
      final name = kind == DiscoverMediaKind.movie ? genre.movieName : genre.tvName;
      final id = name == null ? null : genreNames[name.toLowerCase()];
      if (id != null) {
        genreIds.add(id);
      } else {
        // No such TV genre (Horror, Romance, …): TMDB keywords cover it.
        final keyword = await _keywordId(client, genre.word == 'scary' ? 'horror' : genre.word);
        if (keyword != null) keywords.add(keyword);
      }
    }
    if (keywords.isEmpty && genreIds.isEmpty) return const [];

    Future<List<DiscoverMediaItem>> fetch(List<int> k, List<int> g) async {
      final pages = await Future.wait([
        for (var page = 1; page <= _themePages; page++)
          client.discoverByTheme(
            kind,
            keywords: k,
            genres: g,
            rated: query.sort == PhraseSort.rated,
            maxCertification: _ukCap(kind),
            page: page,
          ),
      ]);
      return [for (final p in pages) ...p];
    }

    var items = await fetch(keywords, genreIds);
    if (items.length < _themeMinResults && keywords.isNotEmpty && genreIds.isNotEmpty) {
      items = await fetch(keywords, const []);
    }
    // The rating cap went to Seerr with the request (like the genre rows),
    // so only the excluded genres are left to apply — no per-title lookups.
    return applyRestrictions(overlayRequestStatus(items, _myRequests));
  }

  final _keywordCache = <String, int?>{};

  Future<int?> _keywordId(SeerrClient client, String text) async {
    final key = text.toLowerCase();
    if (_keywordCache.containsKey(key)) return _keywordCache[key];
    final matches = await client.searchKeywords(text);
    // Exact name first (see searchKeywords); otherwise TMDB's closest.
    final id = matches.isEmpty ? null : matches.first.id;
    _keywordCache[key] = id;
    return id;
  }

  final _genreIdCache = <DiscoverMediaKind, Map<String, int>>{};

  Future<Map<String, int>> _genreIdsByName(SeerrClient client, DiscoverMediaKind kind) async {
    final cached = _genreIdCache[kind];
    if (cached != null) return cached;
    final tiles = await client.fetchGenres(kind);
    final byName = {for (final g in tiles) g.name.toLowerCase(): g.id};
    if (byName.isNotEmpty) _genreIdCache[kind] = byName;
    return byName;
  }

  /// Fetches a specific page of Discover Movies — used by the "View All"
  /// screen to paginate beyond the first page shown in the Discover row.
  Future<List<DiscoverMediaItem>> fetchMoviesPage(int page) async {
    final client = _client;
    if (client == null) return const [];
    return client.fetchDiscoverMovies(page: page, maxCertification: _ukCap(DiscoverMediaKind.movie));
  }

  /// Fetches a specific page of Discover TV — see [fetchMoviesPage].
  Future<List<DiscoverMediaItem>> fetchTvPage(int page) async {
    final client = _client;
    if (client == null) return const [];
    return client.fetchDiscoverTv(page: page, maxCertification: _ukCap(DiscoverMediaKind.tv));
  }

  /// Fetches a specific page of the combined Trending feed — see
  /// [fetchMoviesPage].
  Future<List<DiscoverMediaItem>> fetchTrendingPage(int page) async {
    final client = _client;
    if (client == null) return const [];
    return _restrictByRating(await client.fetchTrending(page: page));
  }

  /// BACKLOG-AA2: the active profile's synced watch region (ISO country),
  /// falling back to GB when neither the plugin nor a profile sets one.
  String get watchRegion {
    final id = _activeProfileId;
    final region = SettingsService.instance
        .read(id.isEmpty ? SettingsService.discoveryWatchRegion : SettingsService.discoveryWatchRegionForProfile(id))
        .trim()
        .toUpperCase();
    return region.isEmpty ? 'GB' : region;
  }

  /// The active profile's picked provider ids; empty means show them all.
  Set<int> get streamingPlatformIds {
    final id = _activeProfileId;
    final raw = SettingsService.instance.read(
      id.isEmpty
          ? SettingsService.discoveryStreamingPlatforms
          : SettingsService.discoveryStreamingPlatformsForProfile(id),
    );
    return DiscoveryRestrictions.parseGenreIds(raw);
  }

  /// Streaming-platform tiles for the Discovery row, in TMDB's display
  /// order, narrowed to the profile's picked platforms. Never throws.
  final _watchProviderCache = <String, List<StudioOrNetwork>>{};
  Future<List<StudioOrNetwork>> fetchWatchProviders(DiscoverMediaKind kind) async {
    final client = _client;
    if (client == null) return const [];
    final region = watchRegion;
    final key = '${kind.name}:$region';
    var all = _watchProviderCache[key];
    if (all == null) {
      try {
        all = await client.fetchWatchProviders(kind, region);
        if (all.isNotEmpty) _watchProviderCache[key] = all;
      } catch (e) {
        appLogger.d('SeerrProvider: watch providers fetch failed: $e');
        return const [];
      }
    }
    final picked = streamingPlatformIds;
    return picked.isEmpty ? all : all.where((p) => picked.contains(p.tmdbCompanyId)).toList();
  }

  Future<List<DiscoverMediaItem>> fetchByWatchProvider(DiscoverMediaKind kind, int providerId, {int page = 1}) async {
    final client = _client;
    if (client == null) return const [];
    final region = watchRegion;
    return kind == DiscoverMediaKind.movie
        ? client.fetchDiscoverMovies(
            page: page,
            maxCertification: _ukCap(DiscoverMediaKind.movie),
            watchProvider: providerId,
            watchRegion: region,
          )
        : client.fetchDiscoverTv(
            page: page,
            maxCertification: _ukCap(DiscoverMediaKind.tv),
            watchProvider: providerId,
            watchRegion: region,
          );
  }

  // Raw genre lists per kind (Feature 44's name lookups ask repeatedly);
  // restrictions are applied on every read, so this is safe across profiles.
  final _genreListCache = <DiscoverMediaKind, List<SeerrGenreTile>>{};

  Future<List<SeerrGenreTile>> fetchGenres(DiscoverMediaKind kind) async {
    final client = _client;
    if (client == null) return const [];
    final genres = _genreListCache[kind] ??= await client.fetchGenres(kind);
    return _withoutExcludedGenres(genres);
  }

  /// BACKLOG-X4 follow-up (2026-10-12, real-device ask): an excluded genre's
  /// whole tile is hidden, not just emptied.
  List<SeerrGenreTile> _withoutExcludedGenres(List<SeerrGenreTile> genres) {
    final excluded = restrictions.excludedGenreIds;
    return excluded.isEmpty ? genres : genres.where((g) => !excluded.contains(g.id)).toList();
  }

  Future<List<DiscoverMediaItem>> fetchMoviesByGenre(int genreId, {int page = 1}) async {
    final client = _client;
    if (client == null) return const [];
    return client.fetchMoviesByGenre(genreId, page: page, maxCertification: _ukCap(DiscoverMediaKind.movie));
  }

  Future<List<DiscoverMediaItem>> fetchTvByGenre(int genreId, {int page = 1}) async {
    final client = _client;
    if (client == null) return const [];
    return client.fetchTvByGenre(genreId, page: page, maxCertification: _ukCap(DiscoverMediaKind.tv));
  }

  Future<SeerrCompanyPage?> fetchMoviesByStudio(int studioId, {int page = 1}) async {
    final client = _client;
    if (client == null) return null;
    return client.fetchMoviesByStudio(studioId, page: page, maxCertification: _ukCap(DiscoverMediaKind.movie));
  }

  Future<SeerrCompanyPage?> fetchTvByNetwork(int networkId, {int page = 1}) async {
    final client = _client;
    if (client == null) return null;
    return client.fetchTvByNetwork(networkId, page: page, maxCertification: _ukCap(DiscoverMediaKind.tv));
  }

  // Keyed by kind + the active restrictions (BACKLOG-X4 follow-up), so a
  // restricted profile never reuses an unrestricted profile's rows.
  final _catalogGenresCache = <String, List<SeerrGenreTile>>{};
  final _catalogCompanyPagesCache = <String, Map<int, SeerrCompanyPage>>{};

  /// Cached (per session, per kind) genres + first-page company data for the
  /// curated Discover Movies/TV catalog rows. `DiscoverKindScreen` remounts
  /// on every Movies/TV pill switch (deliberately — avoids a stale-data bug,
  /// see its own doc comment), which without this cache re-fetched genres
  /// and every studio/network's first page from scratch on every switch,
  /// showing a loading spinner each time instead of feeling instant the way
  /// the trending/popular rows already do (#29 follow-up).
  /// Drops the cached genre/studio/network catalog so the next
  /// [fetchDiscoverCatalog] fetches it fresh (Discovery's refresh, AA33).
  void clearDiscoverCatalogCache() {
    _catalogGenresCache.clear();
    _catalogCompanyPagesCache.clear();
  }

  Future<(List<SeerrGenreTile>, Map<int, SeerrCompanyPage>)> fetchDiscoverCatalog(
    DiscoverMediaKind kind,
    List<SeerrCatalogEntry> catalog,
  ) async {
    final key = '${kind.id}|${_ukCap(kind)}|${(restrictions.excludedGenreIds.toList()..sort()).join(',')}';
    final cachedGenres = _catalogGenresCache[key];
    final cachedPages = _catalogCompanyPagesCache[key];
    if (cachedGenres != null && cachedPages != null) return (cachedGenres, cachedPages);

    final genres = await fetchGenres(kind).catchError((_) => const <SeerrGenreTile>[]);
    final pages = await Future.wait(
      catalog.map(
        (entry) => (kind == DiscoverMediaKind.movie ? fetchMoviesByStudio(entry.id) : fetchTvByNetwork(entry.id))
            .catchError((_) => null),
      ),
    );
    final pageMap = {
      for (var i = 0; i < catalog.length; i++)
        if (pages[i] != null) catalog[i].id: pages[i]!,
    };
    // Only cache a genuinely successful fetch — caching an empty result from
    // a transient failure would hide genres/studios for the rest of the
    // session, since nothing else ever retries once cached (#29 follow-up:
    // reported as genres missing on the Movies tab specifically only — a
    // one-off failure on first load getting stuck fits exactly).
    if (genres.isNotEmpty) _catalogGenresCache[key] = genres;
    if (pageMap.isNotEmpty) _catalogCompanyPagesCache[key] = pageMap;
    return (genres, pageMap);
  }

  Future<SeerrMediaDetail?> getMovieDetail(int tmdbId) async {
    final client = _client;
    if (client == null) return null;
    return client.getMovieDetail(tmdbId);
  }

  Future<SeerrMediaDetail?> getTvDetail(int tmdbId) async {
    final client = _client;
    if (client == null) return null;
    return client.getTvDetail(tmdbId);
  }

  Future<List<DiscoverMediaItem>> fetchMovieSimilar(int tmdbId) async {
    final client = _client;
    if (client == null) return const [];
    return _restrictByRating(await client.fetchMovieSimilar(tmdbId));
  }

  Future<List<DiscoverMediaItem>> fetchMovieRecommendations(int tmdbId) async {
    final client = _client;
    if (client == null) return const [];
    return _restrictByRating(await client.fetchMovieRecommendations(tmdbId));
  }

  Future<List<DiscoverMediaItem>> fetchTvSimilar(int tmdbId) async {
    final client = _client;
    if (client == null) return const [];
    return _restrictByRating(await client.fetchTvSimilar(tmdbId));
  }

  Future<List<DiscoverMediaItem>> fetchTvRecommendations(int tmdbId) async {
    final client = _client;
    if (client == null) return const [];
    return _restrictByRating(await client.fetchTvRecommendations(tmdbId));
  }

  Future<SeerrPersonDetail?> getPerson(int personId) async {
    final client = _client;
    if (client == null) return null;
    return client.getPerson(personId);
  }

  Future<List<DiscoverMediaItem>> fetchPersonCredits(int personId) async {
    final client = _client;
    if (client == null) return const [];
    return _restrictByRating(await client.fetchPersonCredits(personId));
  }

  // ---------------------------------------------------------------------
  // Landing pages (Feature 44 / BACKLOG-AA21)
  // ---------------------------------------------------------------------

  /// Vote floor for a landing page's Top rated row — a genre or studio pool
  /// is smaller than a whole theme, so lower than [SeerrClient.
  /// themeRatedMinVotes], still high enough that 1-vote titles don't lead.
  static const landingTopRatedMinVotes = 200;

  /// One page of [row] for a genre / studio / network / platform page,
  /// through the profile's rating cap (server-side) and region. Callers run
  /// the items through [prepareForDiscovery] + the watched filter, like
  /// every Discovery row.
  /// A landing page's row: its first pages, as many as the row length needs
  /// (BACKLOG-AA39).
  ///
  /// With [page] it returns just that Seerr page, for callers that filter the
  /// result themselves and keep paging until enough is left.
  Future<List<DiscoverMediaItem>> fetchLandingRow(
    CatalogLanding landing,
    LandingRow row, {
    int? page,
    bool widened = false,
  }) async {
    final query = landingRowQuery(landing, row, widened: widened);
    if (query == null) return const [];
    if (page != null) return fetchDiscoverQuery(query, page: page);
    return (await _rowPages((p) => fetchDiscoverQuery(query, page: p))).items;
  }

  /// [row]'s Seerr query on a genre / studio / network / platform page —
  /// what its View All grid filters and sorts (Feature 49). Null without a
  /// catalog match. Carries the profile's rating cap.
  ///
  /// [widened]: New releases looks back a year instead of 120 days. A studio or network with few
  /// releases (Marvel Studios: two or three films a year) had a one-card row otherwise.
  DiscoverGridQuery? landingRowQuery(CatalogLanding landing, LandingRow row, {bool widened = false}) {
    if (!landing.hasCatalog) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final (String sortBy, DateTime? from, DateTime? to, int? votes) = switch (row) {
      LandingRow.topRated => ('vote_average.desc', null, null, landingTopRatedMinVotes),
      LandingRow.newReleases => ('popularity.desc', today.subtract(Duration(days: widened ? 365 : 120)), today, null),
      LandingRow.comingSoon => (
        'popularity.desc',
        today.add(const Duration(days: 1)),
        today.add(const Duration(days: 365)),
        null,
      ),
      _ => ('popularity.desc', null, null, null),
    };
    return DiscoverGridQuery(
      kind: landing.kind,
      genre: landing.genreId,
      studio: landing.studioId,
      network: landing.networkId,
      watchProvider: landing.watchProviderId,
      watchRegion: watchRegion,
      sortBy: sortBy,
      releasedFrom: from,
      releasedTo: to,
      voteCountGte: votes,
      maxCertification: _ukCap(landing.kind),
    );
  }

  /// One page of a Discovery grid's [query]. Callers run the items through
  /// [prepareForDiscovery] + the watched filter, like every Discovery row.
  Future<List<DiscoverMediaItem>> fetchDiscoverQuery(DiscoverGridQuery query, {int page = 1}) async {
    final client = _client;
    if (client == null) return const [];
    return client.discoverQuery(query, page: page);
  }

  /// A person's credits for their landing page, rating-capped like
  /// [fetchPersonCredits].
  Future<SeerrPersonCredits> fetchPersonCombinedCredits(int personId) async {
    final client = _client;
    if (client == null) return const SeerrPersonCredits();
    final credits = await client.fetchPersonCombinedCredits(personId);
    Future<List<SeerrPersonCredit>> keep(List<SeerrPersonCredit> list) async {
      final allowed = (await _restrictByRating(list.map((c) => c.item).toList())).toSet();
      return list.where((c) => allowed.contains(c.item)).toList();
    }

    return SeerrPersonCredits(cast: await keep(credits.cast), crew: await keep(credits.crew));
  }

  /// The TMDB genre id for a Library genre name on [kind]'s side, or null.
  /// Exact (case-insensitive) name match only — a Library chip with no
  /// match shows its library row alone rather than a guessed genre.
  Future<int?> findGenreId(DiscoverMediaKind kind, String name) async {
    final wanted = _normaliseName(name);
    return (await fetchGenres(kind)).where((g) => _normaliseName(g.name) == wanted).firstOrNull?.id;
  }

  /// The TMDB company for a Library studio name, or null — exact
  /// (case-insensitive) name match only, same reasoning as [findGenreId].
  Future<SeerrCompany?> findCompany(String name) async {
    final client = _client;
    if (client == null || name.trim().isEmpty) return null;
    try {
      final wanted = _normaliseName(name);
      return (await client.searchCompanies(name)).where((c) => _normaliseName(c.name) == wanted).firstOrNull;
    } catch (e) {
      appLogger.d('SeerrProvider: company search for "$name" failed: $e');
      return null;
    }
  }

  static String _normaliseName(String name) => name.trim().toLowerCase().replaceAll(' and ', ' & ');

  /// Submits a request, then refreshes My Requests so the new request's
  /// status shows up without the user needing to navigate away and back.
  Future<void> request(
    DiscoverMediaItem item, {
    List<int>? seasons,
    bool? is4k,
    SeerrRequestChoices choices = const SeerrRequestChoices(),
  }) async {
    final client = _client;
    if (client == null) throw StateError('Seerr is not configured');
    await client.requestMedia(item, seasons: seasons, is4k: is4k, choices: choices);
    unawaited(refreshRequests());
  }

  /// BACKLOG-AA90: what the signed-in/impersonated account may do on the
  /// request sheet, from its Seerr permissions (see `SeerrClient`).
  bool canRequest(DiscoverMediaKind kind) => _client?.canRequest(kind) ?? true;
  bool isAutoApproved(DiscoverMediaKind kind, {bool is4k = false}) => _client?.isAutoApproved(kind, is4k: is4k) ?? true;
  bool get canUseAdvancedRequestOptions => _client?.canUseAdvancedRequestOptions ?? false;

  /// The servers Seerr offers requests to for [kind], and what one offers.
  Future<List<SeerrRequestServer>> fetchRequestServers(DiscoverMediaKind kind) async =>
      await _client?.fetchRequestServers(kind) ?? const [];
  Future<SeerrRequestServerOptions> fetchRequestServerOptions(DiscoverMediaKind kind, int serverId) async =>
      await _client?.fetchRequestServerOptions(kind, serverId) ?? const SeerrRequestServerOptions();

  /// Whether the signed-in/impersonated user can request [kind] in 4K —
  /// see `SeerrClient.canRequest4k`. False (not an error) when Seerr isn't
  /// configured, same fail-closed default the client itself uses before its
  /// permissions are known.
  bool canRequest4k(DiscoverMediaKind kind) => _client?.canRequest4k(kind) ?? false;

  @override
  void dispose() {
    _client?.close();
    super.dispose();
  }
}

/// BACKLOG-X4 follow-ups (2026-10-12, real-device asks): the rating cap for
/// results Seerr can't filter server-side - Search, Trending, More Like This,
/// filmographies, Server Requests. List items carry genres but no
/// certification, so each title's UK rating comes from [ukCertificationOf]
/// (its Seerr detail). UK strict, per the user: no UK rating, or a failed
/// lookup, hides the title.
@visibleForTesting
Future<List<DiscoverMediaItem>> restrictByUkRating(
  List<DiscoverMediaItem> items,
  DiscoveryRestrictions restrictions, {
  required Future<String?> Function(DiscoverMediaItem item) ukCertificationOf,
}) async {
  if (restrictions.isEmpty) return items;
  final allowed = items.where(restrictions.allows).toList();
  if (restrictions.capRank == null) return allowed;
  // A few at a time (SP-23): all at once was about 20 Seerr calls in one
  // burst per Discovery page. Order is kept.
  return collectInBatches(
    allowed,
    concurrency: ratingLookupConcurrency,
    lookup: (item) async {
      try {
        return restrictions.allowsUkCertification(await ukCertificationOf(item)) ? item : null;
      } catch (e) {
        appLogger.w('SeerrProvider: rating check failed for ${item.mediaType.id} ${item.tmdbId}', error: e);
        return null;
      }
    },
  );
}

/// How many titles' ratings [restrictByUkRating] looks up at once.
@visibleForTesting
const ratingLookupConcurrency = 5;

/// One entry per title for the Server Requests list: Seerr can hold several requests for the same
/// movie or show (re-requests after a failure, a refresh), which showed as a row of identical
/// posters. Keeps the most recent request of each, in the list's original order.
@visibleForTesting
List<SeerrRequest> latestRequestPerTitle(List<SeerrRequest> requests) {
  final latest = <(DiscoverMediaKind, int), SeerrRequest>{};
  for (final request in requests) {
    final key = (request.media.mediaType, request.media.tmdbId);
    final kept = latest[key];
    if (kept == null || request.requestedAt.isAfter(kept.requestedAt)) latest[key] = request;
  }
  final keep = latest.values.toSet();
  return [
    for (final request in requests)
      if (keep.contains(request)) request,
  ];
}

/// A row's Seerr pages read so far (UI-16): the titles, how many pages, and
/// whether the feed has run out.
class _RowPages {
  const _RowPages(this.items, {required this.pages, required this.ended});

  final List<DiscoverMediaItem> items;
  final int pages;
  final bool ended;
}
