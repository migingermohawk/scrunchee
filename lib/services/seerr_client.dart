import 'package:collection/collection.dart';

import '../media/discover_grid_query.dart';
import '../media/discover_media_item.dart';
import '../media/studio_or_network.dart';
import '../media/seerr_media_detail.dart';
import '../media/seerr_request_options.dart';
import '../utils/app_logger.dart';
import '../utils/media_server_http_client.dart';
import 'request_service_client.dart';

/// [RequestServiceClient] over a Seerr instance (Jellyseerr or its Seerr
/// fork — same REST API, confirmed against a real server in
/// `test_live/seerr/`).
///
/// Two ways to authenticate an instance:
/// - [login] — the original per-user email+password flow, cookie-based.
/// - [authenticateWithApiKey] — BACKLOG-D1's replacement: Seerr's admin
///   API key plus an `X-Api-User` header, impersonating a specific Seerr
///   user without ever knowing their password. Confirmed directly against
///   Seerr's own source (`server/middleware/auth.ts`'s `checkUser`): when
///   `X-Api-Key` matches the server's configured key, `req.user` resolves
///   to the user id in `X-Api-User` (default id 1, the admin, if that
///   header is absent) exactly as if that user had logged in normally —
///   not a read-only bypass, a genuine impersonation. This key is
///   server-wide/admin-level (see [RequestServiceConnection.apiKey]'s doc
///   comment), synced from the Jellyfin plugin (`BACKLOG-G1`), not
///   entered per-profile the way `login`'s email+password was.
///
/// Only one base URL, unlike Jellyfin/Plex — no `FailoverHttpClient`
/// needed, just the plain [MediaServerHttpClient] wrapper for consistent
/// logging/timeouts.
class SeerrClient implements RequestServiceClient {
  SeerrClient({required String baseUrl, MediaServerHttpClient? httpClient})
    : _http = httpClient ?? MediaServerHttpClient(baseUrl: baseUrl, defaultHeaders: {'Accept': 'application/json'});

  final MediaServerHttpClient _http;

  /// The logged-in user's Seerr id, fetched from `/api/v1/auth/me` right
  /// after [login]. Used to scope [fetchMyRequests] to this user only —
  /// without it, `/api/v1/request` returns every user's requests (it's a
  /// server-wide listing, not a "my requests" endpoint despite this
  /// client's method name).
  int? _currentUserId;

  /// The logged-in/impersonated user's Seerr permission bitmask, from the
  /// same `/api/v1/auth/me` response as [_currentUserId] — see
  /// [canRequest4k]. Null (not 0) until an auth call has actually
  /// completed, so [canRequest4k] can fail closed rather than assume "no
  /// permissions" before it genuinely knows.
  int? _currentPermissions;

  /// The shared admin key from [authenticateWithApiKey], kept so
  /// [fetchServerRequests] can call without impersonating a (possibly
  /// non-admin) profile user. Null after a cookie [login].
  String? _apiKey;

  /// True after [authenticateViaPlugin]: calls go through Scrunchee Sync's
  /// Seerr proxy, which picks the Seerr account itself.
  bool _viaPlugin = false;

  void close() => _http.close();

  /// Logs in with [email]/[password] against `/api/v1/auth/local` and
  /// stores the resulting session cookie for subsequent requests. Throws
  /// [MediaServerHttpException] on a non-2xx response (invalid credentials,
  /// unreachable server) — verified against a real Seerr instance.
  Future<void> login(String email, String password) async {
    final response = await _http.post('/api/v1/auth/local', body: {'email': email, 'password': password});
    throwIfHttpError(response);
    final setCookie = response.headers['set-cookie'];
    if (setCookie == null) {
      throw StateError('Seerr login succeeded but no session cookie was returned');
    }
    _http.defaultHeaders = {..._http.defaultHeaders, 'Cookie': setCookie.split(';').first};
    await _fetchCurrentUserId();
  }

  /// Authenticates as [seerrUserId] using the shared Seerr admin [apiKey],
  /// via `X-Api-Key`/`X-Api-User` headers — see this class's doc comment.
  /// Every subsequent call behaves exactly as if that user were logged in
  /// (their own requests, their own permissions), with no password, no
  /// cookie, no per-user login step.
  ///
  /// Unlike [_fetchCurrentUserId] (used after [login], where the session
  /// cookie is already known-good and a failed `/auth/me` is just a missing
  /// nicety), this deliberately verifies the key/user combination actually
  /// works and throws [MediaServerHttpException] if not — mirroring
  /// [login]'s throw-on-failure contract, so a wrong or revoked API key
  /// surfaces as a real sign-in failure instead of silently reporting
  /// "connected" with no working session behind it.
  Future<void> authenticateWithApiKey({required String apiKey, required int seerrUserId}) async {
    _apiKey = apiKey;
    _http.defaultHeaders = {..._http.defaultHeaders, 'X-Api-Key': apiKey, 'X-Api-User': '$seerrUserId'};
    final response = await _http.get('/api/v1/auth/me');
    throwIfHttpError(response);
    final me = response.data as Map<String, dynamic>;
    _currentUserId = me['id'] as int?;
    _currentPermissions = me['permissions'] as int?;
  }

  /// Authenticates through Scrunchee Sync's Seerr proxy: [baseUrl] given to
  /// this client is `<jellyfin>/ScrunchSync/v1/seerr`, and [jellyfinHeaders]
  /// are the signed-in Jellyfin session's own headers. The plugin sends each
  /// call on as this profile's paired Seerr account, so Seerr's admin key
  /// never reaches the app. Throws like [authenticateWithApiKey] when the
  /// plugin or Seerr refuses (e.g. the profile isn't paired).
  Future<void> authenticateViaPlugin({required Map<String, String> jellyfinHeaders}) async {
    _viaPlugin = true;
    _http.defaultHeaders = {..._http.defaultHeaders, ...jellyfinHeaders};
    final response = await _http.get('/api/v1/auth/me');
    throwIfHttpError(response);
    final me = response.data as Map<String, dynamic>;
    _currentUserId = me['id'] as int?;
    _currentPermissions = me['permissions'] as int?;
  }

  /// Populates [_currentUserId]/[_currentPermissions] from `/api/v1/auth/me`
  /// using the session cookie [login] just set. Failure here shouldn't break
  /// login itself (the session is already valid) — [fetchMyRequests] just
  /// falls back to the unscoped server-wide list, and [canRequest4k] fails
  /// closed, if this never gets populated.
  Future<void> _fetchCurrentUserId() async {
    try {
      final response = await _http.get('/api/v1/auth/me');
      throwIfHttpError(response);
      final me = response.data as Map<String, dynamic>;
      _currentUserId = me['id'] as int?;
      _currentPermissions = me['permissions'] as int?;
    } catch (e) {
      appLogger.w(
        'Seerr: failed to fetch current user id from /api/v1/auth/me — "My Requests" will show all users\' requests: $e',
      );
    }
  }

  /// Whether the signed-in/impersonated user is allowed to request [kind] in
  /// 4K — gates whether `SeerrRequestSheet` shows a 4K toggle at all
  /// (BACKLOG-Y3 phase 3), rather than showing one Seerr would reject.
  ///
  /// Mirrors Overseerr/Jellyseerr's own `hasPermission` check (per its
  /// public source, `server/entity/User.ts`/`server/lib/permissions.ts`, as
  /// of 2026-09-19 — not yet confirmed against a live instance, no live
  /// Seerr server was reachable while building this): [SeerrPermission.admin]
  /// always passes, otherwise it's an OR of the general
  /// [SeerrPermission.request4k] permission and the kind-specific one
  /// ([SeerrPermission.request4kMovie]/[SeerrPermission.request4kTv]).
  /// Fails closed (false) when permissions haven't been fetched yet, rather
  /// than assuming access.
  bool canRequest4k(DiscoverMediaKind kind) {
    final permissions = _currentPermissions;
    if (permissions == null) return false;
    if (permissions & SeerrPermission.admin != 0) return true;
    if (permissions & SeerrPermission.request4k != 0) return true;
    final kindBit = kind == DiscoverMediaKind.movie ? SeerrPermission.request4kMovie : SeerrPermission.request4kTv;
    return permissions & kindBit != 0;
  }

  /// Whether this account may make a normal request for [kind] (BACKLOG-AA90):
  /// admin, manage requests, request, or the movie/TV one. Permissions not
  /// known yet counts as yes, so a request is never hidden on a guess (Seerr
  /// refuses it anyway).
  bool canRequest(DiscoverMediaKind kind) {
    final permissions = _currentPermissions;
    if (permissions == null) return true;
    if (permissions & (SeerrPermission.admin | SeerrPermission.manageRequests | SeerrPermission.request) != 0) {
      return true;
    }
    final kindBit = kind == DiscoverMediaKind.movie ? SeerrPermission.requestMovie : SeerrPermission.requestTv;
    return permissions & kindBit != 0;
  }

  /// Whether a request for [kind] goes straight through for this account, or
  /// waits for an admin (BACKLOG-AA90). Seerr's own rule: manage requests or
  /// the matching auto-approve permission (the 4K ones for a 4K request).
  /// Unknown permissions count as auto-approved, so nothing is flagged on a
  /// guess.
  bool isAutoApproved(DiscoverMediaKind kind, {bool is4k = false}) {
    final permissions = _currentPermissions;
    if (permissions == null) return true;
    if (permissions & (SeerrPermission.admin | SeerrPermission.manageRequests) != 0) return true;
    final general = is4k ? SeerrPermission.autoApprove4k : SeerrPermission.autoApprove;
    final byKind = is4k
        ? (kind == DiscoverMediaKind.movie ? SeerrPermission.autoApprove4kMovie : SeerrPermission.autoApprove4kTv)
        : (kind == DiscoverMediaKind.movie ? SeerrPermission.autoApproveMovie : SeerrPermission.autoApproveTv);
    return permissions & (general | byKind) != 0;
  }

  /// Whether this account may pick the server, quality profile, folder and
  /// tags of a request (BACKLOG-AA90): Seerr's Advanced Requests permission
  /// (admin and manage requests have it too). False while unknown.
  bool get canUseAdvancedRequestOptions {
    final permissions = _currentPermissions;
    if (permissions == null) return false;
    return permissions & (SeerrPermission.admin | SeerrPermission.manageRequests | SeerrPermission.requestAdvanced) !=
        0;
  }

  @override
  Future<bool> checkHealth() async {
    try {
      final response = await _http.get('/api/v1/status');
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<DiscoverMediaItem>> fetchDiscoverMovies({
    int page = 1,
    String? maxCertification,
    int? watchProvider,
    String? watchRegion,
    int? genre,
    int? studio,
  }) async {
    final response = await _http.get(
      '/api/v1/discover/movies',
      queryParameters: {
        'page': page,
        ..._watchProviderParams(watchProvider, watchRegion),
        ..._certificationParams(maxCertification),
        if (genre != null) 'genre': genre,
        if (studio != null) 'studio': studio,
      },
    );
    throwIfHttpError(response);
    return _parseResults(response.data, DiscoverMediaKind.movie);
  }

  @override
  Future<List<DiscoverMediaItem>> fetchDiscoverTv({
    int page = 1,
    String? maxCertification,
    int? watchProvider,
    String? watchRegion,
    int? genre,
    int? network,
  }) async {
    final response = await _http.get(
      '/api/v1/discover/tv',
      queryParameters: {
        'page': page,
        ..._watchProviderParams(watchProvider, watchRegion),
        ..._certificationParams(maxCertification),
        if (genre != null) 'genre': genre,
        if (network != null) 'network': network,
      },
    );
    throwIfHttpError(response);
    return _parseResults(response.data, DiscoverMediaKind.tv);
  }

  /// Seerr forwards these to TMDB's `certification.lte`/`certification_country`
  /// for movies and TV alike (verified against Seerr's discover route and live
  /// on Seerr 3.4.1, 2026-10-12). GB, strict: TMDB drops titles with no GB
  /// rating once a GB certification filter is set (BACKLOG-X4 follow-up).
  Map<String, Object> _certificationParams(String? maxCertification) =>
      maxCertification == null || maxCertification.isEmpty
      ? const {}
      : {'certificationLte': maxCertification, 'certificationCountry': 'GB'};

  Map<String, Object> _watchProviderParams(int? provider, String? region) => provider == null
      ? const {}
      : {'watchProviders': provider, 'watchRegion': region ?? 'GB', 'sortBy': 'popularity.desc'};

  /// Streaming platforms available in [region] for [kind] (BACKLOG-AA2) —
  /// Seerr proxies TMDB's watch-provider list, so no TMDB key is needed.
  /// Returned as logo tiles; `tmdbCompanyId` carries the provider id.
  Future<List<StudioOrNetwork>> fetchWatchProviders(DiscoverMediaKind kind, String region) async {
    final path = kind == DiscoverMediaKind.movie ? 'movies' : 'tv';
    final response = await _http.get('/api/v1/watchproviders/$path', queryParameters: {'watchRegion': region});
    throwIfHttpError(response);
    final list = response.data is List ? response.data as List : const [];
    final providers =
        list.whereType<Map<String, dynamic>>().where((j) => j['id'] is int && j['name'] is String).toList()
          ..sort((a, b) => ((a['displayPriority'] as num?) ?? 999).compareTo((b['displayPriority'] as num?) ?? 999));
    return providers
        .map(
          (j) => StudioOrNetwork(
            name: j['name'] as String,
            tmdbCompanyId: j['id'] as int,
            logoPath: (j['logoPath'] ?? j['logo_path']) as String?,
          ),
        )
        .toList();
  }

  @override
  Future<List<DiscoverMediaItem>> search(String query) async {
    final response = await _http.get('/api/v1/search', queryParameters: {'query': query});
    throwIfHttpError(response);
    final results = (response.data as Map<String, dynamic>)['results'] as List? ?? const [];
    // Search results can include `mediaType: "person"` for actor/director
    // matches — skip those, this app only wants requestable titles here.
    // searchPeople() below hits the same endpoint for the person half
    // (BACKLOG-X1) — kept as a separate call rather than splitting one
    // response in two, since this method is part of the generic
    // RequestServiceClient interface and shouldn't change shape for a
    // Seerr-specific feature.
    return results
        .whereType<Map<String, dynamic>>()
        .where((json) => json['mediaType'] == 'movie' || json['mediaType'] == 'tv')
        .map((json) => _parseItem(json, DiscoverMediaKind.fromId(json['mediaType'] as String)))
        .toList();
  }

  /// The person (actor/director) half of the same `/api/v1/search` results
  /// [search] discards (BACKLOG-X1) — not part of [RequestServiceClient],
  /// Seerr/TMDB-specific. `character` is always null here (only meaningful
  /// on a specific title's cast list, e.g. [fetchPersonCredits]'s results —
  /// a bare search hit has no title context to attach one to).
  Future<List<SeerrCastMember>> searchPeople(String query) async {
    final response = await _http.get('/api/v1/search', queryParameters: {'query': query});
    throwIfHttpError(response);
    final results = (response.data as Map<String, dynamic>)['results'] as List? ?? const [];
    return results
        .whereType<Map<String, dynamic>>()
        .where((json) => json['mediaType'] == 'person')
        .map(
          (json) => SeerrCastMember(
            id: json['id'] as int,
            name: json['name'] as String? ?? '',
            profilePath: json['profilePath'] as String?,
          ),
        )
        .toList();
  }

  /// TMDB keywords matching [query] (Feature 47 phrase search) — Seerr
  /// proxies TMDB's `/search/keyword`, so no TMDB key is needed. An exact
  /// name match comes first ("halloween" before "halloween night").
  Future<List<SeerrKeyword>> searchKeywords(String query) async {
    final response = await _http.get('/api/v1/search/keyword', queryParameters: {'query': query});
    throwIfHttpError(response);
    final data = response.data;
    final results = data is Map<String, dynamic> ? data['results'] as List? ?? const [] : const [];
    final keywords = results
        .whereType<Map<String, dynamic>>()
        .where((j) => j['id'] is int && j['name'] is String)
        .map((j) => SeerrKeyword(id: j['id'] as int, name: j['name'] as String))
        .toList();
    final wanted = query.trim().toLowerCase();
    keywords.sort((a, b) => (a.name.toLowerCase() == wanted ? 0 : 1).compareTo(b.name.toLowerCase() == wanted ? 0 : 1));
    return keywords;
  }

  /// One page of titles for a phrase-search theme (Feature 47): every TMDB
  /// keyword in [keywords] and genre in [genres] (TMDB reads a comma as
  /// AND), popular first or — [rated] — best rated
  /// among titles with enough votes to mean it (TMDB's own top-rated lists
  /// use a similar floor; without one, 1-vote titles rank first).
  Future<List<DiscoverMediaItem>> discoverByTheme(
    DiscoverMediaKind kind, {
    List<int> keywords = const [],
    List<int> genres = const [],
    bool rated = false,
    String? maxCertification,
    int page = 1,
  }) async {
    final response = await _http.get(
      kind == DiscoverMediaKind.movie ? '/api/v1/discover/movies' : '/api/v1/discover/tv',
      queryParameters: {
        'page': page,
        if (keywords.isNotEmpty) 'keywords': keywords.join(','),
        if (genres.isNotEmpty) 'genre': genres.join(','),
        if (rated) ...{'sortBy': 'vote_average.desc', 'voteCountGte': themeRatedMinVotes},
        ..._certificationParams(maxCertification),
      },
    );
    throwIfHttpError(response);
    return _parseResults(response.data, kind);
  }

  /// One page of a landing-page row (Feature 44 / BACKLOG-AA21): `/discover/
  /// movies|tv` narrowed by any of genre / studio (movies) / network (TV) /
  /// streaming platform, sorted by [sortBy], optionally within a release
  /// window. Parameter names checked against Seerr's own discover route
  /// (2026-10-17): movies take `primaryReleaseDateGte/Lte`, TV
  /// `firstAirDateGte/Lte`, both `YYYY-MM-DD`. Feature 49 adds
  /// `withRuntimeGte/Lte` and `voteAverageGte` (both kinds; checked against
  /// Seerr's discover route the same way, 2026-10-17).
  Future<List<DiscoverMediaItem>> discoverFiltered(
    DiscoverMediaKind kind, {
    int page = 1,
    int? genre,
    int? studio,
    int? network,
    int? watchProvider,
    String? watchRegion,
    String sortBy = 'popularity.desc',
    DateTime? releasedFrom,
    DateTime? releasedTo,
    int? voteCountGte,
    double? voteAverageGte,
    int? runtimeGte,
    int? runtimeLte,
    String? maxCertification,
  }) async {
    final isMovie = kind == DiscoverMediaKind.movie;
    String day(DateTime d) => d.toIso8601String().substring(0, 10);
    final response = await _http.get(
      isMovie ? '/api/v1/discover/movies' : '/api/v1/discover/tv',
      queryParameters: {
        'page': page,
        'sortBy': sortBy,
        if (genre != null) 'genre': genre,
        if (isMovie && studio != null) 'studio': studio,
        if (!isMovie && network != null) 'network': network,
        if (watchProvider != null) ...{'watchProviders': watchProvider, 'watchRegion': watchRegion ?? 'GB'},
        if (releasedFrom != null) isMovie ? 'primaryReleaseDateGte' : 'firstAirDateGte': day(releasedFrom),
        if (releasedTo != null) isMovie ? 'primaryReleaseDateLte' : 'firstAirDateLte': day(releasedTo),
        if (voteCountGte != null) 'voteCountGte': voteCountGte,
        if (voteAverageGte != null) 'voteAverageGte': voteAverageGte,
        if (runtimeGte != null) 'withRuntimeGte': runtimeGte,
        if (runtimeLte != null) 'withRuntimeLte': runtimeLte,
        ..._certificationParams(maxCertification),
      },
    );
    throwIfHttpError(response);
    return _parseResults(response.data, kind);
  }

  /// One page of a Discovery grid's [query] (Feature 49).
  Future<List<DiscoverMediaItem>> discoverQuery(DiscoverGridQuery query, {int page = 1}) => discoverFiltered(
    query.kind,
    page: page,
    genre: query.genre,
    studio: query.studio,
    network: query.network,
    watchProvider: query.watchProvider,
    watchRegion: query.watchRegion,
    sortBy: query.sortBy,
    releasedFrom: query.releasedFrom,
    releasedTo: query.releasedTo,
    voteCountGte: query.voteCountGte,
    voteAverageGte: query.voteAverageGte,
    runtimeGte: query.runtimeGte,
    runtimeLte: query.runtimeLte,
    maxCertification: query.maxCertification,
  );

  /// TMDB production companies matching [query] (Feature 44: a Library
  /// studio chip only has a name). Seerr proxies TMDB's `/search/company`.
  Future<List<SeerrCompany>> searchCompanies(String query) async {
    final response = await _http.get('/api/v1/search/company', queryParameters: {'query': query});
    throwIfHttpError(response);
    final data = response.data;
    final results = data is Map<String, dynamic> ? data['results'] as List? ?? const [] : const [];
    return results.whereType<Map<String, dynamic>>().where((j) => j['id'] is int).map((j) => _parseCompany(j)).toList();
  }

  /// Vote floor for [discoverByTheme]'s rated sort — checked live
  /// 2026-10-15: at 500, "Halloween" rated gives Psycho, The Thing, Coraline.
  static const themeRatedMinVotes = 500;

  @override
  Future<void> requestMedia(
    DiscoverMediaItem item, {
    List<int>? seasons,
    bool? is4k,
    SeerrRequestChoices choices = const SeerrRequestChoices(),
  }) async {
    final response = await _http.post(
      '/api/v1/request',
      body: {
        'mediaType': item.mediaType.id,
        'mediaId': item.tmdbId,
        if (seasons != null) 'seasons': seasons,
        if (is4k == true) 'is4k': true,
        // Only what the person changed (BACKLOG-AA90): anything left out is
        // decided by Seerr's server defaults and the person's override rule.
        if (choices.serverId != null) 'serverId': choices.serverId,
        if (choices.profileId != null) 'profileId': choices.profileId,
        if (choices.rootFolder != null) 'rootFolder': choices.rootFolder,
        if (choices.tags != null && choices.tags!.isNotEmpty) 'tags': choices.tags,
      },
    );
    throwIfHttpError(response);
  }

  /// The Radarr (movies) or Sonarr (TV) servers Seerr offers requests to.
  Future<List<SeerrRequestServer>> fetchRequestServers(DiscoverMediaKind kind) async {
    final response = await _http.get('/api/v1/service/${kind == DiscoverMediaKind.movie ? 'radarr' : 'sonarr'}');
    throwIfHttpError(response);
    final data = response.data;
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .where((s) => s['id'] is num)
        .map(SeerrRequestServer.fromJson)
        .toList();
  }

  /// The quality profiles, root folders and tags one server offers.
  Future<SeerrRequestServerOptions> fetchRequestServerOptions(DiscoverMediaKind kind, int serverId) async {
    final response = await _http.get(
      '/api/v1/service/${kind == DiscoverMediaKind.movie ? 'radarr' : 'sonarr'}/$serverId',
    );
    throwIfHttpError(response);
    final data = response.data;
    return data is Map<String, dynamic> ? SeerrRequestServerOptions.fromJson(data) : const SeerrRequestServerOptions();
  }

  /// Mixed movie+TV trending titles — each result carries its own
  /// `mediaType`, unlike `/discover/movies` or `/discover/tv` where the kind
  /// is implied by the endpoint. Verified live.
  Future<List<DiscoverMediaItem>> fetchTrending({int page = 1}) async {
    final response = await _http.get('/api/v1/discover/trending', queryParameters: {'page': page});
    throwIfHttpError(response);
    final results = (response.data as Map<String, dynamic>)['results'] as List? ?? const [];
    return results
        .whereType<Map<String, dynamic>>()
        .where((json) => json['mediaType'] == 'movie' || json['mediaType'] == 'tv')
        .map((json) => _parseItem(json, DiscoverMediaKind.fromId(json['mediaType'] as String)))
        .toList();
  }

  /// Genre tiles for the Discover Movies/TV genre row. Unlike every other
  /// discover endpoint, this one returns a **raw JSON array**, not a
  /// `{results: [...]}` envelope — verified live (an earlier assumption
  /// that it matched the others was wrong and caught before shipping).
  Future<List<SeerrGenreTile>> fetchGenres(DiscoverMediaKind kind) async {
    final response = await _http.get('/api/v1/discover/genreslider/${kind.id}');
    throwIfHttpError(response);
    final list = response.data as List? ?? const [];
    return list.whereType<Map<String, dynamic>>().map((json) {
      final backdrops = (json['backdrops'] as List?)?.whereType<String>().toList() ?? const [];
      return SeerrGenreTile(id: json['id'] as int, name: json['name'] as String? ?? '', backdropPaths: backdrops);
    }).toList();
  }

  /// With [maxCertification] set, goes through the filterable
  /// `/discover/movies?genre=` instead - the genre route has no rating filter.
  Future<List<DiscoverMediaItem>> fetchMoviesByGenre(int genreId, {int page = 1, String? maxCertification}) async {
    if (maxCertification != null) {
      return fetchDiscoverMovies(page: page, maxCertification: maxCertification, genre: genreId);
    }
    final response = await _http.get('/api/v1/discover/movies/genre/$genreId', queryParameters: {'page': page});
    throwIfHttpError(response);
    return _parseResults(response.data, DiscoverMediaKind.movie);
  }

  Future<List<DiscoverMediaItem>> fetchTvByGenre(int genreId, {int page = 1, String? maxCertification}) async {
    if (maxCertification != null) {
      return fetchDiscoverTv(page: page, maxCertification: maxCertification, genre: genreId);
    }
    final response = await _http.get('/api/v1/discover/tv/genre/$genreId', queryParameters: {'page': page});
    throwIfHttpError(response);
    return _parseResults(response.data, DiscoverMediaKind.tv);
  }

  /// Movies from one production company. The response bundles the
  /// company's own name/logo alongside `results` — verified live — so the
  /// Studios row never has to guess a logo path.
  ///
  /// With [maxCertification] set, the items come from the filterable
  /// `/discover/movies?studio=` instead (the studio route has no rating
  /// filter); the studio route still supplies the company's name/logo.
  Future<SeerrCompanyPage> fetchMoviesByStudio(int studioId, {int page = 1, String? maxCertification}) async {
    final filtered = maxCertification == null
        ? null
        : fetchDiscoverMovies(page: page, maxCertification: maxCertification, studio: studioId);
    final response = await _http.get('/api/v1/discover/movies/studio/$studioId', queryParameters: {'page': page});
    throwIfHttpError(response);
    final data = response.data as Map<String, dynamic>;
    return SeerrCompanyPage(
      company: _parseCompany(data['studio'] as Map<String, dynamic>),
      items: filtered != null ? await filtered : _parseResults(data, DiscoverMediaKind.movie),
    );
  }

  /// TV shows from one network — see [fetchMoviesByStudio].
  Future<SeerrCompanyPage> fetchTvByNetwork(int networkId, {int page = 1, String? maxCertification}) async {
    final filtered = maxCertification == null
        ? null
        : fetchDiscoverTv(page: page, maxCertification: maxCertification, network: networkId);
    final response = await _http.get('/api/v1/discover/tv/network/$networkId', queryParameters: {'page': page});
    throwIfHttpError(response);
    final data = response.data as Map<String, dynamic>;
    return SeerrCompanyPage(
      company: _parseCompany(data['network'] as Map<String, dynamic>),
      items: filtered != null ? await filtered : _parseResults(data, DiscoverMediaKind.tv),
    );
  }

  Future<SeerrMediaDetail> getMovieDetail(int tmdbId) async {
    final response = await _http.get('/api/v1/movie/$tmdbId');
    throwIfHttpError(response);
    return _parseDetail(response.data as Map<String, dynamic>, DiscoverMediaKind.movie);
  }

  Future<SeerrMediaDetail> getTvDetail(int tmdbId) async {
    final response = await _http.get('/api/v1/tv/$tmdbId');
    throwIfHttpError(response);
    return _parseDetail(response.data as Map<String, dynamic>, DiscoverMediaKind.tv);
  }

  /// `similar`/`recommendations` are **not** embedded fields on the detail
  /// response (both come back null there, confirmed live) — Overseerr
  /// exposes them as their own paginated endpoints instead, same
  /// `{results: [...]}` shape as discover.
  Future<List<DiscoverMediaItem>> fetchMovieSimilar(int tmdbId, {int page = 1}) async {
    final response = await _http.get('/api/v1/movie/$tmdbId/similar', queryParameters: {'page': page});
    throwIfHttpError(response);
    return _parseResults(response.data, DiscoverMediaKind.movie);
  }

  Future<List<DiscoverMediaItem>> fetchMovieRecommendations(int tmdbId, {int page = 1}) async {
    final response = await _http.get('/api/v1/movie/$tmdbId/recommendations', queryParameters: {'page': page});
    throwIfHttpError(response);
    return _parseResults(response.data, DiscoverMediaKind.movie);
  }

  Future<List<DiscoverMediaItem>> fetchTvSimilar(int tmdbId, {int page = 1}) async {
    final response = await _http.get('/api/v1/tv/$tmdbId/similar', queryParameters: {'page': page});
    throwIfHttpError(response);
    return _parseResults(response.data, DiscoverMediaKind.tv);
  }

  Future<List<DiscoverMediaItem>> fetchTvRecommendations(int tmdbId, {int page = 1}) async {
    final response = await _http.get('/api/v1/tv/$tmdbId/recommendations', queryParameters: {'page': page});
    throwIfHttpError(response);
    return _parseResults(response.data, DiscoverMediaKind.tv);
  }

  SeerrCompany _parseCompany(Map<String, dynamic> json) =>
      SeerrCompany(id: json['id'] as int, name: json['name'] as String? ?? '', logoPath: json['logoPath'] as String?);

  /// `productionCompanies` (movie) / `networks` (TV) share the exact same
  /// wire shape as [_parseCompany] expects — verified live.
  SeerrMediaDetail _parseDetail(Map<String, dynamic> json, DiscoverMediaKind kind) {
    final isMovie = kind == DiscoverMediaKind.movie;
    final title = (isMovie ? json['title'] : json['name']) as String? ?? '';
    final dateStr = (isMovie ? json['releaseDate'] : json['firstAirDate']) as String?;
    final mediaInfo = json['mediaInfo'] as Map<String, dynamic>?;
    final companies = (isMovie ? json['productionCompanies'] : json['networks']) as List? ?? const [];
    final castJson = (json['credits'] as Map<String, dynamic>?)?['cast'] as List? ?? const [];
    final genres = (json['genres'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .where((g) => (g['name'] as String? ?? '').isNotEmpty)
        .map((g) => SeerrGenre(id: g['id'] as int, name: g['name'] as String))
        .toList();
    final episodeRunTime = (json['episodeRunTime'] as List?)?.whereType<int>().toList() ?? const [];
    final certification = isMovie
        ? _extractMovieCertification(json['releases'] as Map<String, dynamic>?)
        : _extractTvCertification(json['contentRatings'] as Map<String, dynamic>?);
    final ukCertification = isMovie
        ? _extractMovieCertification(json['releases'] as Map<String, dynamic>?, gbOnly: true)
        : _extractTvCertification(json['contentRatings'] as Map<String, dynamic>?, gbOnly: true);

    return SeerrMediaDetail(
      item: DiscoverMediaItem(
        tmdbId: json['id'] as int,
        title: title,
        posterPath: json['posterPath'] as String?,
        mediaType: kind,
        overview: json['overview'] as String?,
        year: dateStr != null && dateStr.length >= 4 ? int.tryParse(dateStr.substring(0, 4)) : null,
        backdropPath: json['backdropPath'] as String?,
        releaseDate: dateStr != null ? DateTime.tryParse(dateStr) : null,
        requestStatus: mediaInfo == null
            ? RequestStatus.notRequested
            : _mapMediaStatus(mediaInfo['status'] as int?, deletedIsRequestable: true),
        serviceUrl: mediaInfo?['serviceUrl'] as String?,
        genreIds: genres.map((g) => g.id).toList(),
        certification: certification,
      ),
      tagline: json['tagline'] as String?,
      backdropPath: json['backdropPath'] as String?,
      runtimeMinutes: isMovie ? json['runtime'] as int? : (episodeRunTime.isNotEmpty ? episodeRunTime.first : null),
      genres: genres,
      studios: companies.whereType<Map<String, dynamic>>().map(_parseCompany).toList(),
      cast: castJson
          .whereType<Map<String, dynamic>>()
          .map(
            (c) => SeerrCastMember(
              id: c['id'] as int,
              name: c['name'] as String? ?? '',
              character: c['character'] as String?,
              profilePath: c['profilePath'] as String?,
            ),
          )
          .toList(),
      statusLabel: json['status'] as String?,
      certification: certification,
      ukCertification: ukCertification,
      voteAverage: (json['voteAverage'] as num?)?.toDouble(),
      youtubeTrailerKey: _extractYoutubeTrailerKey(json['relatedVideos'] as List?),
      seasons: isMovie ? const [] : _parseSeasons(json),
    );
  }

  /// TV-only: merges the TMDB-sourced `seasons[]` (name/episode count, always
  /// present) with `mediaInfo.seasons[]` (per-season availability, present
  /// only once the title has any Seerr media record at all — same gate as
  /// `mediaInfo` itself) — see [SeerrSeason]'s own doc comment for the wire
  /// shapes this is built from. A season with no `mediaInfo` entry is
  /// `RequestStatus.notRequested`, matching how a title's own top-level
  /// status defaults when `mediaInfo` is absent.
  List<SeerrSeason> _parseSeasons(Map<String, dynamic> json) {
    final tmdbSeasons = (json['seasons'] as List? ?? const []).whereType<Map<String, dynamic>>();
    final mediaInfoSeasons = (json['mediaInfo'] as Map<String, dynamic>?)?['seasons'] as List? ?? const [];
    final statusBySeasonNumber = {
      for (final s in mediaInfoSeasons.whereType<Map<String, dynamic>>())
        s['seasonNumber'] as int?: (
          status: _mapMediaStatus(s['status'] as int?),
          status4k: _mapMediaStatus(s['status4k'] as int?),
        ),
    };
    return tmdbSeasons
        .map((s) {
          final seasonNumber = s['seasonNumber'] as int?;
          if (seasonNumber == null) return null;
          final availability = statusBySeasonNumber[seasonNumber];
          return SeerrSeason(
            seasonNumber: seasonNumber,
            name: s['name'] as String? ?? 'Season $seasonNumber',
            episodeCount: s['episodeCount'] as int? ?? 0,
            status: availability?.status ?? RequestStatus.notRequested,
            status4k: availability?.status4k ?? RequestStatus.notRequested,
          );
        })
        .whereType<SeerrSeason>()
        // Season 0 is TMDB's convention for "Specials" — Seerr's own request
        // UI excludes it from a normal request the same way; nothing here
        // requests it either, so it'd just be a confusing, non-functional
        // checklist entry.
        .where((s) => s.seasonNumber != 0)
        .toList();
  }

  /// Best-match YouTube trailer from Jellyseerr's `relatedVideos[]` — a flat
  /// list (not nested under `.results` like raw TMDB, and with no `official`
  /// flag — both confirmed live against a real Jellyseerr instance; the
  /// first implementation assumed the raw TMDB `videos.results[]` shape,
  /// which doesn't exist on this endpoint at all, so trailers never showed
  /// (#29 follow-up). Prefers `type: Trailer` over anything else (Teaser,
  /// Featurette, Clip, ...); first match wins as a tiebreak.
  String? _extractYoutubeTrailerKey(List? relatedVideos) {
    if (relatedVideos == null) return null;
    final candidates = relatedVideos.whereType<Map>().where((v) => v['site'] == 'YouTube').toList();
    if (candidates.isEmpty) return null;
    candidates.sort((a, b) {
      final aIsTrailer = a['type'] == 'Trailer' ? 1 : 0;
      final bIsTrailer = b['type'] == 'Trailer' ? 1 : 0;
      return bIsTrailer.compareTo(aIsTrailer);
    });
    final key = candidates.first['key'];
    return key is String && key.isNotEmpty ? key : null;
  }

  /// GB-first (matches the app's British-English convention — Feature 17),
  /// falling back to US, then the first non-empty certification found in
  /// any country — not every country entry reports one. Prefers `type: 3`
  /// (Theatrical) release entries when a country has several. Verified live
  /// (2026-07-12) against a real Seerr instance: `releases.results[]` is
  /// `{iso_3166_1, release_dates: [{certification, type, release_date}]}`.
  String? _extractMovieCertification(Map<String, dynamic>? releases, {bool gbOnly = false}) {
    final results = (releases?['results'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? const [];

    String? forCountry(String iso) {
      final entry = results.firstWhereOrNull((r) => r['iso_3166_1'] == iso);
      if (entry == null) return null;
      final dates = (entry['release_dates'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? const [];
      final theatrical = dates.firstWhereOrNull(
        (d) => d['type'] == 3 && (d['certification'] as String? ?? '').isNotEmpty,
      );
      if (theatrical != null) return theatrical['certification'] as String?;
      return dates.map((d) => d['certification'] as String?).firstWhereOrNull((c) => c != null && c.isNotEmpty);
    }

    if (gbOnly) return forCountry('GB');
    return forCountry('GB') ??
        forCountry('US') ??
        results
            .expand(
              (r) => (r['release_dates'] as List?)?.whereType<Map<String, dynamic>>() ?? const <Map<String, dynamic>>[],
            )
            .map((d) => d['certification'] as String?)
            .firstWhereOrNull((c) => c != null && c.isNotEmpty);
  }

  /// Same GB-then-US-then-any preference as [_extractMovieCertification],
  /// but TV's `contentRatings.results[]` is a flatter `{iso_3166_1, rating}`
  /// shape — no per-country release-type list. Verified live (2026-07-12).
  String? _extractTvCertification(Map<String, dynamic>? contentRatings, {bool gbOnly = false}) {
    final results = (contentRatings?['results'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? const [];

    String? forCountry(String iso) {
      final rating = results.firstWhereOrNull((r) => r['iso_3166_1'] == iso)?['rating'] as String?;
      return (rating != null && rating.isNotEmpty) ? rating : null;
    }

    if (gbOnly) return forCountry('GB');
    return forCountry('GB') ??
        forCountry('US') ??
        results.map((r) => r['rating'] as String?).firstWhereOrNull((r) => r != null && r.isNotEmpty);
  }

  /// Bio/photo for the filmography screen opened by tapping a cast member.
  Future<SeerrPersonDetail> getPerson(int personId) async {
    final response = await _http.get('/api/v1/person/$personId');
    throwIfHttpError(response);
    final json = response.data as Map<String, dynamic>;
    return SeerrPersonDetail(
      id: json['id'] as int,
      name: json['name'] as String? ?? '',
      biography: json['biography'] as String?,
      profilePath: json['profilePath'] as String?,
    );
  }

  /// The movies/shows a person has appeared in, most-popular first — from
  /// `/api/v1/person/{id}/combined_credits`. Verified live (2026-07-12):
  /// `{cast: [...], crew: [...]}`, each cast entry carrying its own
  /// `mediaType`/`title`-or-`name`/`posterPath` — reused as
  /// [DiscoverMediaItem] directly rather than a new model, since that's all
  /// a tile grid needs. `crew` entries are dropped — the ask was
  /// specifically "movies or shows this actor is in", not everything they
  /// worked on behind the camera.
  Future<List<DiscoverMediaItem>> fetchPersonCredits(int personId) async {
    final response = await _http.get('/api/v1/person/$personId/combined_credits');
    throwIfHttpError(response);
    final cast = (response.data as Map<String, dynamic>)['cast'] as List? ?? const [];
    final items = cast
        .whereType<Map<String, dynamic>>()
        .where((json) => json['mediaType'] == 'movie' || json['mediaType'] == 'tv')
        .map((json) => _parseItem(json, DiscoverMediaKind.fromId(json['mediaType'] as String)))
        .toList();
    // A person can have multiple credits for the same title (e.g. separate
    // voice-role entries) — dedupe by tmdbId+kind, keeping the first.
    final seen = <String>{};
    return items.where((i) => seen.add('${i.mediaType.id}:${i.tmdbId}')).toList();
  }

  /// Every credit a person has, cast and crew (Feature 44's cast landing
  /// page): cast entries carry their vote count (for "Known for"), crew
  /// entries their job. Deduped per title within cast and within crew.
  Future<SeerrPersonCredits> fetchPersonCombinedCredits(int personId) async {
    final response = await _http.get('/api/v1/person/$personId/combined_credits');
    throwIfHttpError(response);
    final data = response.data as Map<String, dynamic>;
    List<SeerrPersonCredit> parse(Object? list) {
      final seen = <String>{};
      return [
        for (final json in (list as List? ?? const []).whereType<Map<String, dynamic>>())
          if ((json['mediaType'] == 'movie' || json['mediaType'] == 'tv') &&
              json['id'] is int &&
              seen.add('${json['mediaType']}:${json['id']}'))
            SeerrPersonCredit(
              item: _parseItem(json, DiscoverMediaKind.fromId(json['mediaType'] as String)),
              voteCount: (json['voteCount'] as num?)?.toInt() ?? 0,
              job: json['job'] as String?,
            ),
      ];
    }

    return SeerrPersonCredits(cast: parse(data['cast']), crew: parse(data['crew']));
  }

  @override
  Future<List<SeerrRequest>> fetchMyRequests() => _fetchRequests(onlyCurrentUser: true);

  @override
  Future<List<SeerrRequest>> fetchServerRequests() => _fetchRequests(onlyCurrentUser: false);

  Future<List<SeerrRequest>> _fetchRequests({required bool onlyCurrentUser}) async {
    final response = await _http.get(
      '/api/v1/request',
      // Seerr only returns a non-admin user's *own* requests (unless they hold
      // the view-all-requests permission), and X-Api-User impersonates exactly
      // such a user — so the server list must go out as the key's default
      // user, id 1 (the admin), not the profile's user. Through the plugin,
      // the plugin does that itself when asked for the server scope.
      headers: onlyCurrentUser
          ? null
          : _viaPlugin
          ? const {'X-Scrunchee-Scope': 'server'}
          : _apiKey != null
          ? const {'X-Api-User': '1'}
          : null,
      queryParameters: {
        'filter': 'all',
        'take': 50,
        // Without this, `/api/v1/request` returns every user's requests —
        // see [_currentUserId]'s doc comment.
        if (onlyCurrentUser && _currentUserId != null) 'requestedBy': _currentUserId,
      },
    );
    throwIfHttpError(response);
    final results = (response.data as Map<String, dynamic>)['results'] as List? ?? const [];
    final sparse = results.whereType<Map<String, dynamic>>().map(_parseRequest).toList();

    // Confirmed live: `/api/v1/request`'s nested `media` object only has
    // `tmdbId`/`mediaType`/`status`/`serviceUrl` — no `title`/`posterPath`/
    // `overview` at all, so [_parseRequest] alone can't show a title or
    // poster for a request row. Enrich each one with a real detail fetch by
    // the always-present `tmdbId`; a failed enrichment falls back to the
    // sparse (title-less) entry rather than failing the whole list.
    return Future.wait(
      sparse.map((request) async {
        try {
          final detail = request.media.mediaType == DiscoverMediaKind.movie
              ? await getMovieDetail(request.media.tmdbId)
              : await getTvDetail(request.media.tmdbId);
          return request.withMedia(detail.item);
        } catch (_) {
          return request;
        }
      }),
    );
  }

  List<DiscoverMediaItem> _parseResults(dynamic data, DiscoverMediaKind kind) {
    final results = (data as Map<String, dynamic>)['results'] as List? ?? const [];
    return results.whereType<Map<String, dynamic>>().map((json) => _parseItem(json, kind)).toList();
  }

  /// Movies use `title`/`releaseDate`; TV uses `name`/`firstAirDate` —
  /// confirmed against real `/discover/movies` and `/discover/tv` responses.
  /// `mediaInfo` is entirely absent when nobody has requested the title yet
  /// (also confirmed live) — present with a numeric `status` once it has
  /// been requested/is in the library.
  DiscoverMediaItem _parseItem(Map<String, dynamic> json, DiscoverMediaKind kind) {
    final title = (kind == DiscoverMediaKind.movie ? json['title'] : json['name']) as String? ?? '';
    final dateStr = (kind == DiscoverMediaKind.movie ? json['releaseDate'] : json['firstAirDate']) as String?;
    final mediaInfo = json['mediaInfo'] as Map<String, dynamic>?;
    return DiscoverMediaItem(
      tmdbId: json['id'] as int,
      title: title,
      posterPath: json['posterPath'] as String?,
      mediaType: kind,
      overview: json['overview'] as String?,
      year: dateStr != null && dateStr.length >= 4 ? int.tryParse(dateStr.substring(0, 4)) : null,
      backdropPath: json['backdropPath'] as String?,
      releaseDate: dateStr != null ? DateTime.tryParse(dateStr) : null,
      voteAverage: (json['voteAverage'] as num?)?.toDouble(),
      requestStatus: mediaInfo == null ? RequestStatus.notRequested : _mapMediaStatus(mediaInfo['status'] as int?),
      genreIds: (json['genreIds'] as List?)?.whereType<int>().toList() ?? const [],
    );
  }

  /// Overseerr/Seerr's `MediaStatus` enum — verified `5` against a real
  /// available title (`mediaInfo.status: 5` on a movie with an active
  /// `serviceUrl`). The rest follow Overseerr's documented numbering.
  ///
  /// [deletedIsRequestable]: Seerr's status 7 (deleted: it was in the library and the files were
  /// removed) can be requested again, so a Discover title shows no badge; a request for a deleted
  /// title is left as "unknown" so My Requests does not list it.
  RequestStatus _mapMediaStatus(int? code, {bool deletedIsRequestable = false}) => switch (code) {
    null || 1 => RequestStatus.notRequested,
    7 when deletedIsRequestable => RequestStatus.notRequested,
    2 => RequestStatus.pending,
    3 => RequestStatus.processing,
    4 => RequestStatus.partiallyAvailable,
    5 => RequestStatus.available,
    _ => RequestStatus.unknown,
  };

  SeerrRequest _parseRequest(Map<String, dynamic> json) {
    final media = json['media'] as Map<String, dynamic>? ?? const {};
    final kind = DiscoverMediaKind.fromId((media['mediaType'] as String?) ?? 'movie');
    final downloads = parseDownloads(media['downloadStatus']);
    return SeerrRequest(
      id: json['id'] as int,
      media: DiscoverMediaItem(
        tmdbId: (media['tmdbId'] as int?) ?? 0,
        title: (media['title'] ?? media['name'] ?? '') as String,
        posterPath: media['posterPath'] as String?,
        mediaType: kind,
        requestStatus: _mapMediaStatus(media['status'] as int?),
      ),
      status: _mapMediaStatus(media['status'] as int?),
      // `json['status']` is the request's own approval field — a
      // different, smaller enum from `media['status']` above (see
      // RequestApprovalStatus's doc comment). Confirmed live: a real
      // request had json['status']==2 (approved) while media['status']==3
      // (processing) — reading the same field for both would be wrong.
      approvalStatus: _mapApprovalStatus(json['status'] as int?),
      requestedAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ?? DateTime.now(),
      requestedByName: _parseRequestedByName(json, json['requestedBy'] as Map<String, dynamic>?),
      progress: downloads.progress,
      estimatedCompletion: downloads.estimatedCompletion,
    );
  }

  /// Seerr lists what Radarr/Sonarr are downloading for a title in `media.downloadStatus`
  /// (`size`, `sizeLeft`, `estimatedCompletionTime`). Several entries (episodes) add up; the
  /// completion is the latest one. Nothing usable gives `(null, null)`.
  static ({double? progress, DateTime? estimatedCompletion}) parseDownloads(Object? raw) {
    if (raw is! List) return (progress: null, estimatedCompletion: null);
    var size = 0.0;
    var left = 0.0;
    DateTime? eta;
    for (final entry in raw.whereType<Map<String, dynamic>>()) {
      final total = (entry['size'] as num?)?.toDouble();
      final remaining = (entry['sizeLeft'] as num?)?.toDouble();
      if (total != null && total > 0 && remaining != null) {
        size += total;
        left += remaining.clamp(0, total).toDouble();
      }
      final when = DateTime.tryParse((entry['estimatedCompletionTime'] as String?) ?? '');
      if (when != null && (eta == null || when.isAfter(eta))) eta = when;
    }
    return (progress: size > 0 ? (1 - left / size).clamp(0.0, 1.0) : null, estimatedCompletion: eta);
  }

  /// Not yet verified against a real multi-user Seerr instance — built
  /// defensively against Overseerr/Jellyseerr's documented `User` shape.
  /// Tries the fields in the order a real person is most likely to have one
  /// set: `displayName` (explicit profile name) before the account
  /// usernames, before falling back to `email` as a last resort.
  ///
  /// Logs diagnostics at debug level (field *names* present, never raw
  /// values like an email address) since the first real-world report found
  /// this producing no name at all on every request — logging which keys
  /// `requestedBy` actually has (or whether the field is missing from
  /// `/api/v1/request`'s list response entirely, unlike the per-request
  /// detail endpoint this client doesn't call) is what actually answers
  /// that without guessing further.
  String? _parseRequestedByName(Map<String, dynamic> requestJson, Map<String, dynamic>? requestedBy) {
    if (requestedBy == null) {
      appLogger.d('Seerr request ${requestJson['id']}: no requestedBy field in the response at all');
      return null;
    }
    for (final field in ['displayName', 'username', 'plexUsername', 'jellyfinUsername', 'email']) {
      final value = requestedBy[field] as String?;
      if (value != null && value.isNotEmpty) return value;
    }
    appLogger.d(
      'Seerr request ${requestJson['id']}: requestedBy present but no usable name field: ${requestedBy.keys}',
    );
    return null;
  }

  /// Overseerr/Seerr's `MediaRequestStatus` enum. `2` (approved) is
  /// confirmed against a real request; `1`/`3` follow Overseerr's
  /// documented numbering but haven't been seen live (this instance had no
  /// pending/declined requests to inspect).
  RequestApprovalStatus _mapApprovalStatus(int? code) => switch (code) {
    1 => RequestApprovalStatus.pending,
    2 => RequestApprovalStatus.approved,
    3 => RequestApprovalStatus.declined,
    _ => RequestApprovalStatus.unknown,
  };
}

/// Overseerr/Jellyseerr's `Permission` bitmask (`server/lib/permissions.ts`)
/// — only the bits this app actually checks (BACKLOG-Y3 phase 3's
/// [SeerrClient.canRequest4k]), not the full enum. Plain `int` constants,
/// not a Dart `enum`, since bits are combined with `&`/`|`, not enumerated
/// one at a time. Values are per Overseerr's public source as of
/// 2026-09-19, not yet confirmed against a live instance.
abstract final class SeerrPermission {
  static const int admin = 2;
  static const int manageRequests = 16;
  static const int request = 32;
  static const int autoApprove = 128;
  static const int autoApproveMovie = 256;
  static const int autoApproveTv = 512;
  static const int request4k = 1024;
  static const int request4kMovie = 2048;
  static const int request4kTv = 4096;
  static const int requestAdvanced = 8192;
  static const int autoApprove4k = 32768;
  static const int autoApprove4kMovie = 65536;
  static const int autoApprove4kTv = 131072;
  static const int requestMovie = 262144;
  static const int requestTv = 524288;
}
