import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;

import '../models/tmdb/tmdb_cast_member.dart';
import '../models/tmdb/tmdb_review.dart';
import '../utils/app_logger.dart';
import 'plugin_services_route.dart';
import 'settings_service.dart';

/// Read-only TMDB client for trailer lookup (#29) and reviews/comments
/// (BACKLOG-U5). Reaches TMDB one of two ways: through Scrunchee Sync on the
/// Jellyfin server, which holds the key and shares its answers between
/// devices ([TmdbClient.viaPlugin]), or straight to TMDB with a v3 key typed
/// in by hand. No OAuth, no account/session state.
class TmdbClient {
  static const _base = 'https://api.themoviedb.org/3';

  final String apiKey;
  final http.Client _http;

  /// Set when calls go through the plugin: its TMDB base and the Jellyfin session headers.
  final String? _proxyBase;
  final Map<String, String> _proxyHeaders;

  /// SP-13: one connection pool for every TMDB lookup. [current] runs several
  /// times per title page and used to open a new client each time, never
  /// closed.
  static final http.Client _sharedHttp = http.Client();

  /// SP-13: logo, trailer and genre-picture answers kept for the session,
  /// "TMDB has none" included, so reopening a title doesn't ask again. Two
  /// asks for the same key while the first is out share one request; a
  /// failed lookup (timeout, HTTP error) is dropped so the next open retries.
  static final Map<String, Future<String?>> _sessionLookups = {};

  static Future<String?> _remember(String key, Future<({String? value, bool ok})> Function() lookup) {
    final known = _sessionLookups[key];
    if (known != null) return known;
    final future = lookup().then((result) {
      if (!result.ok) _sessionLookups.remove(key);
      return result.value;
    });
    _sessionLookups[key] = future;
    return future;
  }

  @visibleForTesting
  static void debugClearSessionCache() {
    _sessionLookups.clear();
    _companySummaryCache.clear();
    _genreIdCache.clear();
  }

  TmdbClient({required this.apiKey, http.Client? httpClient})
    : _http = httpClient ?? _sharedHttp,
      _proxyBase = null,
      _proxyHeaders = const {};

  /// Calls go to [proxyBase] (`<jellyfin>/ScrunchSync/v1/tmdb/3`) signed with [headers]; no key on the device.
  TmdbClient.viaPlugin({required String proxyBase, required Map<String, String> headers, http.Client? httpClient})
    : apiKey = '',
      _http = httpClient ?? _sharedHttp,
      _proxyBase = proxyBase,
      _proxyHeaders = headers;

  /// The client for this device's current TMDB access — through the plugin
  /// when it holds the key, else the key in Settings — or null when there is neither.
  static TmdbClient? current({http.Client? httpClient}) {
    final route = PluginServicesRoute.instance;
    if (route.tmdb) {
      return TmdbClient.viaPlugin(proxyBase: route.tmdbApiBase, headers: route.headers, httpClient: httpClient);
    }
    final key = SettingsService.instanceOrNull?.read(SettingsService.tmdbApiKey) ?? '';
    return key.isEmpty ? null : TmdbClient(apiKey: key, httpClient: httpClient);
  }

  bool get _configured => _proxyBase != null || apiKey.isNotEmpty;

  @visibleForTesting
  http.Client get debugHttpClient => _http;

  Uri _uri(String path, [Map<String, String> query = const {}]) {
    final proxy = _proxyBase;
    if (proxy != null) {
      return Uri.parse('$proxy/$path').replace(queryParameters: query.isEmpty ? null : query);
    }
    return Uri.parse('$_base/$path').replace(queryParameters: {'api_key': apiKey, ...query});
  }

  Future<http.Response> _get(Uri uri) =>
      _http.get(uri, headers: _proxyBase == null ? null : _proxyHeaders).timeout(const Duration(seconds: 8));

  /// Best-match YouTube video id for a movie/show trailer, or null if no key
  /// is configured, the lookup fails, or nothing suitable was found. Never
  /// throws — trailers are supplementary, not load-bearing for the detail
  /// page they're shown on.
  Future<String?> fetchTrailerYoutubeKey({required int tmdbId, required bool isMovie}) async {
    if (!_configured) return null;
    final path = isMovie ? 'movie' : 'tv';
    return _remember('trailer:$path/$tmdbId', () => _lookUpTrailer(path, tmdbId));
  }

  Future<({String? value, bool ok})> _lookUpTrailer(String path, int tmdbId) async {
    const none = (value: null, ok: true);
    final uri = _uri('$path/$tmdbId/videos');
    try {
      final response = await _get(uri);
      if (response.statusCode != 200) {
        appLogger.d('TMDB videos lookup failed: HTTP ${response.statusCode} for $path/$tmdbId');
        return (value: null, ok: false);
      }
      final body = jsonDecode(response.body);
      if (body is! Map) return none;
      final results = body['results'];
      if (results is! List) return none;

      final candidates = results
          .whereType<Map>()
          .where((v) => v['site'] == 'YouTube' && (v['type'] == 'Trailer' || v['type'] == 'Teaser'))
          .toList();
      if (candidates.isEmpty) return none;

      // Prefer an official Trailer over a Teaser, and official over
      // unofficial (fan-uploaded clips shouldn't outrank a real one).
      int score(Map v) {
        var s = v['type'] == 'Trailer' ? 2 : 0;
        if (v['official'] == true) s += 1;
        return s;
      }

      candidates.sort((a, b) => score(b).compareTo(score(a)));
      final key = candidates.first['key'];
      return (value: key is String && key.isNotEmpty ? key : null, ok: true);
    } catch (e, st) {
      appLogger.d('TMDB videos lookup failed for $path/$tmdbId', error: e, stackTrace: st);
      return (value: null, ok: false);
    }
  }

  /// Reviews for a movie or show, newest-first per TMDB's own default
  /// ordering. Returns an empty list (never throws) when no key is
  /// configured or the request fails — comments are supplementary, like
  /// [fetchTrailerYoutubeKey] above, not load-bearing for the page they're
  /// shown on.
  Future<List<TmdbReview>> fetchReviews({required int tmdbId, required bool isMovie, int page = 1}) async {
    if (!_configured) return const [];
    final path = isMovie ? 'movie' : 'tv';
    final uri = _uri('$path/$tmdbId/reviews', {'page': page.toString()});
    try {
      final response = await _get(uri);
      if (response.statusCode != 200) {
        appLogger.d('TMDB reviews lookup failed: HTTP ${response.statusCode} for $path/$tmdbId');
        return const [];
      }
      final body = jsonDecode(response.body);
      if (body is! Map) return const [];
      final results = body['results'];
      if (results is! List) return const [];
      return results.whereType<Map<String, dynamic>>().map(TmdbReview.fromJson).toList();
    } catch (e, st) {
      appLogger.d('TMDB reviews lookup failed for $path/$tmdbId', error: e, stackTrace: st);
      return const [];
    }
  }

  /// Cast for a movie or show, TMDB's own billing order (BACKLOG-Y31) — a
  /// client-side fallback for titles whose server (Jellyfin/Plex) returns no
  /// cast of its own (e.g. jellyfin/jellyfin#14926). Returns an empty list
  /// (never throws) when no key is configured or the request fails, same
  /// contract as [fetchReviews]/[fetchTrailerYoutubeKey] above — cast is
  /// supplementary here, not load-bearing for the page it's shown on.
  Future<List<TmdbCastMember>> fetchCredits({required int tmdbId, required bool isMovie}) async {
    if (!_configured) return const [];
    final path = isMovie ? 'movie' : 'tv';
    final uri = _uri('$path/$tmdbId/credits');
    try {
      final response = await _get(uri);
      if (response.statusCode != 200) {
        appLogger.d('TMDB credits lookup failed: HTTP ${response.statusCode} for $path/$tmdbId');
        return const [];
      }
      final body = jsonDecode(response.body);
      if (body is! Map) return const [];
      final cast = body['cast'];
      if (cast is! List) return const [];
      return cast.whereType<Map<String, dynamic>>().map(TmdbCastMember.fromJson).toList();
    } catch (e, st) {
      appLogger.d('TMDB credits lookup failed for $path/$tmdbId', error: e, stackTrace: st);
      return const [];
    }
  }

  /// TMDB-relative logo path (e.g. `/abc123.png`) for the best-matching
  /// production company, or null if no key is configured, nothing matches,
  /// or the matched company has no logo of its own. BACKLOG-Y28 follow-up
  /// (2026-09-27): Library/Plex-Jellyfin items only ever carry a studio
  /// *name* string, unlike Discovery's own studio chips (fed a TMDB
  /// `SeerrCompany` with its logo already resolved as part of that title's
  /// own TMDB detail fetch) — this is the missing lookup step for the
  /// Library side. Same never-throws, supplementary-only contract as
  /// [fetchTrailerYoutubeKey]/[fetchReviews]: a studio chip works fine
  /// without a logo, so a failed/empty lookup just means no logo shows.
  Future<String?> fetchCompanyLogoPath(String companyName) async {
    if (!_configured || companyName.trim().isEmpty) return null;
    return _remember('logo:${companyName.trim().toLowerCase()}', () => _lookUpCompanyLogo(companyName));
  }

  Future<({String? value, bool ok})> _lookUpCompanyLogo(String companyName) async {
    const none = (value: null, ok: true);
    final uri = _uri('search/company', {'query': companyName});
    try {
      final response = await _get(uri);
      if (response.statusCode != 200) {
        appLogger.d('TMDB company search failed: HTTP ${response.statusCode} for "$companyName"');
        return (value: null, ok: false);
      }
      final body = jsonDecode(response.body);
      if (body is! Map) return none;
      final results = body['results'];
      if (results is! List || results.isEmpty) return none;
      final first = results.first;
      if (first is! Map) return none;
      final logoPath = first['logo_path'];
      return (value: logoPath is String && logoPath.isNotEmpty ? logoPath : null, ok: true);
    } catch (e, st) {
      appLogger.d('TMDB company search failed for "$companyName"', error: e, stackTrace: st);
      return (value: null, ok: false);
    }
  }

  static final Map<String, String?> _companySummaryCache = {};

  /// Short body text for a studio (`/company/{id}`) or TV network
  /// (`/network/{id}`) spotlight tile (BACKLOG-AA11). TMDB's company data is
  /// inconsistently populated, so this composes whatever exists: the
  /// company's own `description` (companies only — networks have none),
  /// else "Based in <headquarters>, <country>". Null when nothing usable
  /// came back. Same never-throws, supplementary-only contract as the other
  /// lookups here; results (including misses) are cached for the session.
  Future<String?> fetchCompanySummary({required int id, required bool isNetwork}) async {
    if (!_configured) return null;
    final cacheKey = '${isNetwork ? 'network' : 'company'}:$id';
    if (_companySummaryCache.containsKey(cacheKey)) return _companySummaryCache[cacheKey];
    final uri = _uri('${isNetwork ? 'network' : 'company'}/$id');
    try {
      final response = await _get(uri);
      if (response.statusCode != 200) {
        appLogger.d('TMDB company detail failed: HTTP ${response.statusCode} for $cacheKey');
        return null;
      }
      final body = jsonDecode(response.body);
      if (body is! Map) return null;
      String? clean(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
      final description = clean(body['description']);
      final hq = clean(body['headquarters']);
      final country = clean(body['origin_country']);
      final summary =
          description ??
          (hq != null
              ? 'Based in $hq${country != null ? ', $country' : ''}.'
              : country != null
              ? 'Based in $country.'
              : null);
      _companySummaryCache[cacheKey] = summary;
      return summary;
    } catch (e, st) {
      appLogger.d('TMDB company detail failed for $cacheKey', error: e, stackTrace: st);
      return null;
    }
  }

  static final Map<String, int> _genreIdCache = {};

  /// A random backdrop from a popular title in the given genre — matches
  /// Discovery's own genre-browse row (`GenreTileRow`/`SeerrClient.
  /// fetchGenres`, a Jellyseerr-only `genreslider` endpoint), which Library
  /// items have no access to since they're not Seerr-backed. Same
  /// supplementary, never-throws contract as [fetchCompanyLogoPath] — a
  /// missing/failed lookup just means the genre tile falls back to
  /// [GenreTile]'s plain colour-tint treatment.
  ///
  /// The pick is kept for the session (SP-13), so a genre shows the same
  /// picture on every page instead of a new lookup on each open.
  Future<String?> fetchGenreBackdropPath({required String genreName, required bool isMovie}) async {
    if (!_configured || genreName.trim().isEmpty) return null;
    final mediaType = isMovie ? 'movie' : 'tv';
    return _remember(
      'genre:$mediaType:${genreName.trim().toLowerCase()}',
      () => _lookUpGenreBackdrop(genreName, mediaType),
    );
  }

  Future<({String? value, bool ok})> _lookUpGenreBackdrop(String genreName, String mediaType) async {
    const none = (value: null, ok: true);
    try {
      final genreId = await _genreId(genreName: genreName, mediaType: mediaType);
      if (genreId == null) return none;
      final page = Random().nextInt(3) + 1; // spread picks across the most popular few pages
      final uri = _uri('discover/$mediaType', {
        'with_genres': genreId.toString(),
        'sort_by': 'popularity.desc',
        'page': page.toString(),
      });
      final response = await _get(uri);
      if (response.statusCode != 200) {
        appLogger.d('TMDB genre discover failed: HTTP ${response.statusCode} for "$genreName"');
        return (value: null, ok: false);
      }
      final body = jsonDecode(response.body);
      if (body is! Map) return none;
      final results = (body['results'] as List?)?.whereType<Map>().toList() ?? const [];
      final withBackdrop = results.where((r) => (r['backdrop_path'] as String?)?.isNotEmpty == true).toList();
      if (withBackdrop.isEmpty) return none;
      final pick = withBackdrop[Random().nextInt(withBackdrop.length)];
      return (value: pick['backdrop_path'] as String?, ok: true);
    } catch (e, st) {
      appLogger.d('TMDB genre backdrop lookup failed for "$genreName"', error: e, stackTrace: st);
      return (value: null, ok: false);
    }
  }

  Future<int?> _genreId({required String genreName, required String mediaType}) async {
    final cacheKey = '$mediaType:${genreName.toLowerCase()}';
    final cached = _genreIdCache[cacheKey];
    if (cached != null) return cached;
    final uri = _uri('genre/$mediaType/list');
    final response = await _get(uri);
    // Thrown, not null: a failed list must not be remembered as "no such genre".
    if (response.statusCode != 200) throw http.ClientException('HTTP ${response.statusCode}', uri);
    final body = jsonDecode(response.body);
    if (body is! Map) return null;
    final genres = (body['genres'] as List?)?.whereType<Map>().toList() ?? const [];
    for (final g in genres) {
      final id = g['id'];
      final name = g['name'];
      if (id is int && name is String) {
        _genreIdCache['$mediaType:${name.toLowerCase()}'] = id;
      }
    }
    return _genreIdCache[cacheKey];
  }
}
