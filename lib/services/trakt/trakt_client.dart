import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../models/trakt/trakt_comment.dart';
import '../../models/trakt/trakt_ids.dart';
import '../../models/trakt/trakt_recommendation.dart';
import '../../models/trakt/trakt_scrobble_request.dart';
import '../../models/trakt/trakt_user.dart';
import '../../utils/app_logger.dart';
import '../../utils/json_utils.dart';
import '../trackers/tracker.dart' show TrackerWatchedIds;
import '../trackers/tracker_constants.dart';
import '../trackers/tracker_exceptions.dart';
import '../trackers/tracker_http_client.dart';
import '../trackers/tracker_rating_match.dart';
import '../trackers/tracker_session.dart';
import '../trackers/tracker_session_utils.dart';
import '../../utils/log_redaction_manager.dart';
import 'trakt_constants.dart';

/// One page of comments plus whether Trakt has more (BACKLOG-U4 follow-up).
///
/// [hasMore] comes from Trakt's own `X-Pagination-Page-Count` response
/// header, not [comments].length — a real device log (2026-09-02, "not all
/// comments loading") traced back to Trakt returning *fewer* than the
/// requested `limit` on non-final pages (confirmed live: `limit=20` on a
/// title with 121 comments across 7 real pages returned 18, then 16 items
/// on pages 1 and 2), which broke a length-based "was that a full page?"
/// heuristic after just the first page.
class TraktCommentsPage {
  final List<TraktComment> comments;
  final bool hasMore;
  const TraktCommentsPage({required this.comments, required this.hasMore});
}

/// HTTP wrapper for the Trakt REST API.
///
/// Holds a [TrackerSession] (refreshed in place on 401). Concurrent 401s are
/// coalesced so we only hit `/oauth/token` once per refresh.
class TraktClient {
  static const Set<int> _scrobbleAllowedStatuses = {200, 201, 409};
  static const Set<int> _permanentRefreshFailureStatuses = {400, 401, 403};
  static final Map<String, Future<TrackerSession>> _refreshesByToken = {};

  TrackerSession _session;
  final TrackerHttpClient _http;

  /// Fired when refresh fails permanently (e.g. `invalid_grant`). The provider
  /// uses this to clear the stored session and notify the UI.
  final void Function() onSessionInvalidated;

  /// Fired when refresh succeeds so the provider can persist the rotated
  /// access/refresh token pair and share it with the other active Trakt clients.
  final void Function(TrackerSession session)? onSessionUpdated;

  TraktClient(
    TrackerSession session, {
    required this.onSessionInvalidated,
    this.onSessionUpdated,
    http.Client? httpClient,
  }) : _session = session,
       _http = TrackerHttpClient(service: TrackerService.trakt, logLabel: 'Trakt', httpClient: httpClient) {
    registerTrackerSessionForRedaction(session);
    LogRedactionManager.registerToken(TraktConstants.clientSecret);
  }

  TrackerSession get session => _session;

  void updateSession(TrackerSession session) {
    _session = session;
    registerTrackerSessionForRedaction(session);
  }

  void dispose() => _http.dispose();

  Future<TraktUser> getUserSettings() async {
    final res = await _request('GET', '/users/settings');
    return TraktUser.fromJson(res as Map<String, dynamic>);
  }

  Future<void> scrobbleStart(TraktScrobbleRequest body) =>
      _request('POST', '/scrobble/start', body: body.toJson(), allowStatuses: _scrobbleAllowedStatuses);

  Future<void> scrobblePause(TraktScrobbleRequest body) =>
      _request('POST', '/scrobble/pause', body: body.toJson(), allowStatuses: _scrobbleAllowedStatuses);

  Future<void> scrobbleStop(TraktScrobbleRequest body) =>
      _request('POST', '/scrobble/stop', body: body.toJson(), allowStatuses: _scrobbleAllowedStatuses);

  Future<void> addToHistory(TraktScrobbleRequest item, {String? watchedAt}) =>
      _request('POST', '/sync/history', body: item.toHistoryAddBody(watchedAt: watchedAt));

  Future<void> removeFromHistory(TraktScrobbleRequest item) =>
      _request('POST', '/sync/history/remove', body: item.toHistoryRemoveBody());

  /// Raw `/sync/history` bodies — for shapes [TraktScrobbleRequest] doesn't
  /// model (a whole season).
  Future<void> addHistoryBody(Map<String, dynamic> body) => _request('POST', '/sync/history', body: body);

  Future<void> removeHistoryBody(Map<String, dynamic> body) => _request('POST', '/sync/history/remove', body: body);

  Future<void> addRatings(Map<String, dynamic> body) =>
      _request('POST', '/sync/ratings', body: body, allowStatuses: const {200, 201});

  Future<void> removeRatings(Map<String, dynamic> body) => _request('POST', '/sync/ratings/remove', body: body);

  Future<List<dynamic>> getRatings(String type) async {
    final res = await _request('GET', '/sync/ratings/$type');
    return res is List ? res : const [];
  }

  /// Real, account-based personalized recommendations (BACKLOG-U1) — not
  /// title-similarity, unlike Seerr's own `/recommendations` endpoints.
  Future<List<TraktRecommendation>> getMovieRecommendations() async {
    final res = await _request('GET', '/recommendations/movies');
    return _parseRecommendations(res);
  }

  /// See [getMovieRecommendations].
  Future<List<TraktRecommendation>> getShowRecommendations() async {
    final res = await _request('GET', '/recommendations/shows');
    return _parseRecommendations(res);
  }

  List<TraktRecommendation> _parseRecommendations(dynamic res) {
    if (res is! List) return const [];
    return res
        .whereType<Map<String, dynamic>>()
        .map(TraktRecommendation.fromJson)
        .where((r) => r.ids.tmdb != null)
        .toList();
  }

  /// Resolves [ids] to a value safe to use as a Trakt `:id` path parameter
  /// (BACKLOG-U2 follow-up, 2026-09-02). [TraktIds.unambiguousPathId]
  /// covers trakt/slug/imdb directly; a tmdb/tvdb-only [TraktIds] (the only
  /// kind Discovery/Seerr items carry — they have no imdb id) needs an
  /// extra round trip through Trakt's own `/search/tmdb`/`/search/tvdb`
  /// lookup first, since Trakt doesn't accept those directly (confirmed
  /// live: a bare integer is tried as Trakt's *own* internal id first, and
  /// 404s for any real tmdb id that doesn't happen to collide with one).
  /// Null when nothing resolves.
  Future<String?> resolveTraktPathId(TraktIds ids, {required bool isShow}) async {
    final direct = ids.unambiguousPathId;
    if (direct != null) return direct;
    final tmdb = ids.tmdb;
    if (tmdb != null) {
      final resolved = await _searchExternalId('tmdb', tmdb, isShow: isShow);
      if (resolved != null) return resolved.toString();
    }
    final tvdb = ids.tvdb;
    if (tvdb != null) {
      final resolved = await _searchExternalId('tvdb', tvdb, isShow: isShow);
      if (resolved != null) return resolved.toString();
    }
    return null;
  }

  Future<int?> _searchExternalId(String idType, Object id, {required bool isShow}) async {
    final type = isShow ? 'show' : 'movie';
    final res = await _request('GET', '/search/$idType/$id?type=$type');
    if (res is! List || res.isEmpty) return null;
    final first = res.first;
    if (first is! Map<String, dynamic>) return null;
    final item = first[type] as Map<String, dynamic>?;
    final traktId = (item?['ids'] as Map<String, dynamic>?)?['trakt'];
    return traktId is int ? traktId : null;
  }

  /// Resolves [ids] to Trakt's own numeric id (BACKLOG-U4) — required for
  /// actions the API only accepts a literal `ids.trakt` integer for (e.g.
  /// posting a comment), unlike reading, which also accepts an imdb/slug
  /// string directly as a path segment (see [resolveTraktPathId]). Tries
  /// trakt directly, then resolves tmdb/imdb/tvdb via Trakt's own
  /// `/search/:idType/:id` lookup, in that order. Null when nothing resolves.
  Future<int?> resolveTraktId(TraktIds ids, {required bool isShow}) async {
    if (ids.trakt != null) return ids.trakt;
    if (ids.tmdb != null) {
      final resolved = await _searchExternalId('tmdb', ids.tmdb!, isShow: isShow);
      if (resolved != null) return resolved;
    }
    if (ids.imdb != null) {
      final resolved = await _searchExternalId('imdb', ids.imdb!, isShow: isShow);
      if (resolved != null) return resolved;
    }
    if (ids.tvdb != null) {
      final resolved = await _searchExternalId('tvdb', ids.tvdb!, isShow: isShow);
      if (resolved != null) return resolved;
    }
    return null;
  }

  /// Top-level comments for a movie (BACKLOG-U2). [id] should come from
  /// [resolveTraktPathId] — a raw tmdb/tvdb id is not safe to pass here
  /// directly. `extended=images` is requested so commenter avatars are
  /// available for the comment row. [page]/[limit] support the full
  /// paginated comments screen (BACKLOG-U4 follow-up) — the compact row
  /// just uses the defaults (first page, 20 items).
  Future<TraktCommentsPage> getMovieComments(String id, {String sort = 'newest', int page = 1, int limit = 20}) =>
      _getCommentsPage('/movies/$id/comments/$sort?extended=images&page=$page&limit=$limit');

  /// See [getMovieComments].
  Future<TraktCommentsPage> getShowComments(String id, {String sort = 'newest', int page = 1, int limit = 20}) =>
      _getCommentsPage('/shows/$id/comments/$sort?extended=images&page=$page&limit=$limit');

  /// Replies for a single comment — not returned inline with the top-level
  /// list, fetched lazily only when a user asks to see them. Unpaginated,
  /// so no [TraktCommentsPage] needed here.
  Future<List<TraktComment>> getCommentReplies(int commentId) async {
    final res = await _request('GET', '/comments/$commentId/replies?extended=images');
    return _parseComments(res);
  }

  Future<TraktCommentsPage> _getCommentsPage(String path) async {
    final res = await _requestRaw('GET', path);
    final comments = _parseComments(TrackerHttpClient.decodeJson(res.body));
    final page = int.tryParse(res.headers['x-pagination-page'] ?? '') ?? 1;
    final pageCount = int.tryParse(res.headers['x-pagination-page-count'] ?? '');
    // Fall back to a length-based guess only if Trakt ever omits the
    // pagination headers entirely — the header is the reliable signal.
    final hasMore = pageCount != null ? page < pageCount : comments.isNotEmpty;
    return TraktCommentsPage(comments: comments, hasMore: hasMore);
  }

  // Parsed per-item, not via a single .map(...).toList() — a real live
  // call proved Trakt's own comment/profile responses don't always match
  // their documented schema (a commenter missing `ids.trakt`, found
  // 2026-09-02 debugging Se7en showing no comments). One malformed entry
  // shouldn't silently null out the whole list for every other comment.
  List<TraktComment> _parseComments(dynamic res) {
    if (res is! List) return const [];
    final comments = <TraktComment>[];
    for (final entry in res) {
      if (entry is! Map<String, dynamic>) continue;
      try {
        comments.add(TraktComment.fromJson(entry));
      } catch (e) {
        appLogger.d('TraktClient: failed to parse a comment, skipping it', error: e);
      }
    }
    return comments;
  }

  /// Likes a comment (BACKLOG-U2 follow-up) — requires OAuth, which every
  /// call through this client already sends once connected. Trakt allows
  /// only one like per comment per user; a second call is a harmless no-op
  /// server-side.
  Future<void> likeComment(int commentId) =>
      _request('POST', '/comments/$commentId/like', allowStatuses: const {200, 201, 204});

  /// Removes a like from a comment.
  Future<void> unlikeComment(int commentId) =>
      _request('DELETE', '/comments/$commentId/like', allowStatuses: const {200, 204});

  /// Posts a new top-level comment on a movie/show (BACKLOG-U4). [traktId]
  /// must be Trakt's own numeric id — see [resolveTraktId], since unlike
  /// reading, posting has no slug/imdb string fallback (Trakt's own schema
  /// requires a literal `ids.trakt` integer).
  Future<TraktComment> postComment({
    required int traktId,
    required bool isShow,
    required String comment,
    required bool spoiler,
  }) async {
    final res = await _request(
      'POST',
      '/comments',
      body: {
        'comment': comment,
        'spoiler': spoiler,
        (isShow ? 'show' : 'movie'): {
          'ids': {'trakt': traktId},
        },
      },
      allowStatuses: const {201},
    );
    return TraktComment.fromJson(res as Map<String, dynamic>);
  }

  /// Edits the OAuth user's own comment (Feature 41 — same edit flow for
  /// every tracker).
  Future<void> updateComment(int commentId, {required String comment, required bool spoiler}) =>
      _request('PUT', '/comments/$commentId', body: {'comment': comment, 'spoiler': spoiler});

  /// Deletes a comment (BACKLOG-U4) — the OAuth user must be its author.
  /// Trakt also requires it be <2 weeks old or have 0 replies, returning
  /// `409` otherwise; surfaced to the caller as a normal [TrackerApiException].
  Future<void> deleteComment(int commentId) => _request('DELETE', '/comments/$commentId', allowStatuses: const {204});

  /// The signed-in user's own rating for a title, if any (BACKLOG-U4) —
  /// matched by id against the full ratings list Trakt returns (no
  /// per-title filter exists, same limitation `BACKLOG-U3` found for
  /// history/ratings generally). Reuses the same id-matching helpers the
  /// existing Trakt rating source (`TraktScrobbleService`) already uses.
  Future<int?> getOwnRating(TraktIds ids, {required bool isShow}) async {
    final localIds = ids.toJson();
    if (localIds.isEmpty) return null;
    final entries = await getRatings(isShow ? 'shows' : 'movies');
    for (final entry in entries) {
      if (entry is! Map) continue;
      final media = entry[isShow ? 'show' : 'movie'];
      if (!trackerIdsMatch(trackerNestedIds(media), localIds)) continue;
      final rating = flexibleInt(entry['rating']);
      return rating != null && rating > 0 ? rating.clamp(1, 10).toInt() : null;
    }
    return null;
  }

  /// Sets the signed-in user's rating for a title (BACKLOG-U4) — used when
  /// the comment composer lets a viewer rate and comment in one action.
  Future<void> setOwnRating(TraktIds ids, {required bool isShow, required int rating}) {
    final item = {'ids': ids.toJson(), 'rating': rating.clamp(1, 10)};
    return addRatings(
      isShow
          ? {
              'shows': [item],
            }
          : {
              'movies': [item],
            },
    );
  }

  /// Trakt ids of everyone the signed-in user follows or is mutual friends
  /// with (BACKLOG-U2's friends cross-reference, a partial BACKLOG-U3).
  /// Each half is independently best-effort: a account with a protected
  /// profile, no friends, or no follows shouldn't fail the whole lookup.
  Future<Set<int>> getFriendAndFollowingTraktIds() async {
    final ids = <int>{};
    for (final path in const ['/users/me/friends', '/users/me/following']) {
      try {
        final res = await _request('GET', path);
        if (res is! List) continue;
        for (final entry in res) {
          if (entry is! Map<String, dynamic>) continue;
          final user = entry['user'] as Map<String, dynamic>?;
          final traktId = (user?['ids'] as Map<String, dynamic>?)?['trakt'];
          if (traktId is int) ids.add(traktId);
        }
      } catch (e) {
        appLogger.d('Trakt social graph lookup failed for $path', error: e);
      }
    }
    return ids;
  }

  /// Full friend + following profiles (BACKLOG-U3) — unlike
  /// [getFriendAndFollowingTraktIds] (ids only, used for U2's "friend
  /// badge" match), the friends-activity row needs an actual
  /// avatar/name to render, so this parses the full `user` object.
  /// `extended=images` matches the comments row's own convention.
  /// Deduped by trakt id across both lists (a mutual friend appears in
  /// both `/friends` and `/following`).
  Future<List<TraktCommentUser>> getFriendsAndFollowingProfiles() async {
    final byId = <int, TraktCommentUser>{};
    for (final path in const ['/users/me/friends?extended=images', '/users/me/following?extended=images']) {
      try {
        final res = await _request('GET', path);
        if (res is! List) continue;
        for (final entry in res) {
          if (entry is! Map<String, dynamic>) continue;
          final userJson = entry['user'];
          if (userJson is! Map<String, dynamic>) continue;
          try {
            final user = TraktCommentUser.fromJson(userJson);
            final id = user.ids.trakt;
            if (id != null) byId[id] = user;
          } catch (e) {
            appLogger.d('TraktClient: failed to parse a friend/following profile, skipping it', error: e);
          }
        }
      } catch (e) {
        appLogger.d('Trakt social graph lookup failed for $path', error: e);
      }
    }
    return byId.values.toList();
  }

  /// Feature 42 / BACKLOG-AA34: the signed-in user's watched movies and
  /// fully watched shows, by TMDB id. `/sync/watched` is unpaginated; shows
  /// come with `extended=full` for `aired_episodes`, compared against the
  /// watched non-special (season > 0) episodes.
  Future<TrackerWatchedIds> getWatchedTmdbIds() async {
    final movies = await _request('GET', '/sync/watched/movies');
    final shows = await _request('GET', '/sync/watched/shows?extended=full');
    return parseTraktWatched(movies: movies, shows: shows);
  }

  /// A friend's complete watched-movies history (BACKLOG-U3), keyed by
  /// the movie's trakt id, value = the most recent watched_at.
  ///
  /// Uses `extended=min` on the plain (non-`/minimal`) route — the
  /// contract also defines a separate nested `/watched/movies/minimal`
  /// sub-route, but that 412'd in a live test; `?extended=min` on the
  /// ordinary route is the form that actually works, and returns the
  /// *complete* history in one unpaginated request (confirmed live: a
  /// 1786-movie history came back whole, ~123KB, no pagination headers
  /// at all) — unlike the non-extended route, which silently caps at
  /// 100 items for an active watcher with no signal that it did so.
  Future<Map<int, DateTime>> getWatchedMoviesMinimal(String userId) =>
      _getWatchedMoviesMinimal('/users/$userId/watched/movies?extended=min');

  Future<Map<int, DateTime>> _getWatchedMoviesMinimal(String path) async {
    final res = await _request('GET', path);
    if (res is! Map) return const {};
    final result = <int, DateTime>{};
    for (final entry in res.entries) {
      final id = int.tryParse(entry.key.toString());
      final timestamps = entry.value;
      if (id == null || timestamps is! List) continue;
      final latest = _latestTimestamp(timestamps);
      if (latest != null) result[id] = latest;
    }
    return result;
  }

  /// See [getWatchedMoviesMinimal] — same idea, but a show's response
  /// nests three levels deep (`{show_id: {season: {episode: [...]}}}`),
  /// since Trakt tracks watches per-episode. Flattened here to
  /// show-level: the most recent watched_at across every episode,
  /// since this feature only needs "did they watch this show," not
  /// per-episode progress.
  Future<Map<int, DateTime>> getWatchedShowsMinimal(String userId) async {
    final res = await _request('GET', '/users/$userId/watched/shows?extended=min');
    if (res is! Map) return const {};
    final result = <int, DateTime>{};
    for (final entry in res.entries) {
      final showId = int.tryParse(entry.key.toString());
      final seasons = entry.value;
      if (showId == null || seasons is! Map) continue;
      DateTime? latest;
      for (final season in seasons.values) {
        if (season is! Map) continue;
        for (final episodeTimestamps in season.values) {
          if (episodeTimestamps is! List) continue;
          final episodeLatest = _latestTimestamp(episodeTimestamps);
          if (episodeLatest != null && (latest == null || episodeLatest.isAfter(latest))) {
            latest = episodeLatest;
          }
        }
      }
      if (latest != null) result[showId] = latest;
    }
    return result;
  }

  DateTime? _latestTimestamp(List<dynamic> raw) {
    DateTime? latest;
    for (final v in raw) {
      final dt = DateTime.tryParse(v.toString());
      if (dt != null && (latest == null || dt.isAfter(latest))) latest = dt;
    }
    return latest;
  }

  /// A friend's ratings (BACKLOG-U3), keyed by the title's trakt id.
  ///
  /// Unlike [getRatings] (the signed-in user's own ratings, via
  /// `/sync/ratings`, always unpaginated), the public
  /// `/users/:id/ratings/:type` route is paginated. `limit=250` is
  /// Trakt's real max page size (confirmed live — a requested
  /// `limit=1000` came back clamped to 250), covering all but the most
  /// prolific raters in one request; loops through further pages via
  /// the real `X-Pagination-Page-Count` header (same lesson as the
  /// comments pagination fix — never a length-based guess) for the
  /// rare case one friend has rated more than 250 titles.
  Future<Map<int, int>> getUserRatingsMovies(String userId) => _getUserRatings('/users/$userId/ratings/movies');

  /// See [getUserRatingsMovies].
  Future<Map<int, int>> getUserRatingsShows(String userId) => _getUserRatings('/users/$userId/ratings/shows');

  Future<Map<int, int>> _getUserRatings(String basePath) async {
    final result = <int, int>{};
    var page = 1;
    while (true) {
      final res = await _requestRaw('GET', '$basePath?page=$page&limit=250');
      final decoded = TrackerHttpClient.decodeJson(res.body);
      if (decoded is List) {
        for (final entry in decoded) {
          if (entry is! Map<String, dynamic>) continue;
          final media = entry['movie'] ?? entry['show'];
          if (media is! Map<String, dynamic>) continue;
          final id = (media['ids'] as Map<String, dynamic>?)?['trakt'];
          final rating = entry['rating'];
          if (id is int && rating is int) result[id] = rating;
        }
      }
      final pageCount = int.tryParse(res.headers['x-pagination-page-count'] ?? '');
      if (pageCount == null || page >= pageCount) break;
      page++;
    }
    return result;
  }

  /// Refresh the access token. Coalesces concurrent calls so
  /// duplicate POSTs don't race when multiple in-flight requests hit 401.
  Future<TrackerSession> refresh() async {
    final String refreshToken;
    try {
      refreshToken = _session.requireRefreshToken(TrackerService.trakt);
    } on TrackerAuthException catch (e) {
      if (e.isPermanent) onSessionInvalidated();
      rethrow;
    }
    final existing = _refreshesByToken[refreshToken];
    if (existing != null) {
      try {
        final session = await existing;
        if (_session.refreshToken == refreshToken) {
          _session = session;
          onSessionUpdated?.call(session);
        }
        return _session;
      } on TrackerAuthException catch (e) {
        if (e.isPermanent && _session.refreshToken == refreshToken) {
          onSessionInvalidated();
        }
        rethrow;
      }
    }

    late final Future<TrackerSession> refresh;
    refresh = _doRefresh(refreshToken).whenComplete(() {
      if (identical(_refreshesByToken[refreshToken], refresh)) {
        _refreshesByToken.remove(refreshToken);
      }
    });
    _refreshesByToken[refreshToken] = refresh;
    return refresh;
  }

  Future<TrackerSession> _doRefresh(String refreshToken) async {
    appLogger.d('Trakt: refreshing access token');
    final tokenUri = Uri.parse(TraktConstants.tokenUrl);
    final res = await _http.sendJson(
      'POST',
      tokenUri,
      headers: TraktConstants.headers(),
      body: {
        'refresh_token': refreshToken,
        'client_id': TraktConstants.clientId,
        'client_secret': TraktConstants.clientSecret,
        'grant_type': 'refresh_token',
      },
      timeout: TrackerConstants.refreshTimeout,
      operation: 'Trakt token refresh',
      allowedMethods: const {'POST'},
    );

    if (res.statusCode == 200) {
      final body = json.decode(res.body) as Map<String, dynamic>;
      _session = TrackerSession.fromTokenResponse(TrackerService.trakt, body).copyWith(username: _session.username);
      registerTrackerSessionForRedaction(_session);
      onSessionUpdated?.call(_session);
      return _session;
    }

    if (_session.refreshToken != refreshToken) {
      appLogger.d('Trakt: refresh failed (${res.statusCode}) after session update; keeping latest session');
      return _session;
    }

    final isPermanent = _permanentRefreshFailureStatuses.contains(res.statusCode);
    if (isPermanent) {
      appLogger.w('Trakt: refresh failed permanently (${res.statusCode}), session invalidated');
      onSessionInvalidated();
    } else {
      appLogger.w('Trakt: refresh failed (${res.statusCode}), will retry later');
    }
    throw TrackerAuthException(
      service: TrackerService.trakt,
      message: 'Refresh failed: HTTP ${res.statusCode}',
      statusCode: res.statusCode,
      isPermanent: isPermanent,
    );
  }

  /// Revoke the access token at Trakt. Best-effort; swallows network errors.
  Future<void> revoke() async {
    try {
      await _http.sendJson(
        'POST',
        Uri.parse(TraktConstants.revokeUrl),
        headers: TraktConstants.headers(),
        body: {
          'token': _session.accessToken,
          'client_id': TraktConstants.clientId,
          'client_secret': TraktConstants.clientSecret,
        },
        timeout: TrackerConstants.revokeTimeout,
        operation: 'Trakt token revoke',
        allowedMethods: const {'POST'},
      );
    } catch (e) {
      appLogger.d('Trakt: revoke failed (non-fatal)', error: e);
    }
  }

  /// Send an authenticated request, refreshing on 401 and retrying once.
  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Set<int> allowStatuses = const {200, 201, 204},
  }) async {
    final res = await _requestRaw(method, path, body: body, allowStatuses: allowStatuses);
    return TrackerHttpClient.decodeJson(res.body);
  }

  /// Same refresh/retry/error handling as [_request], but returns the raw
  /// response — needed by [_getCommentsPage] to read Trakt's
  /// `X-Pagination-*` headers, which the decoded-body-only [_request]
  /// throws away.
  Future<http.Response> _requestRaw(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Set<int> allowStatuses = const {200, 201, 204},
  }) async {
    if (_session.needsRefresh) {
      try {
        await refresh();
      } catch (_) {
        // Fall through; the request will hit 401 naturally and retry.
      }
    }

    var res = await _send(method, path, body: body);

    if (res.statusCode == 401) {
      await refresh();
      res = await _send(method, path, body: body);
    }

    if (allowStatuses.contains(res.statusCode)) {
      return res;
    }

    if (res.statusCode == 429) {
      throw TrackerRateLimitException(
        service: TrackerService.trakt,
        retryAfterSeconds: int.tryParse(res.headers['retry-after'] ?? ''),
      );
    }

    throw TrackerApiException(service: TrackerService.trakt, statusCode: res.statusCode, body: res.body);
  }

  Future<http.Response> _send(String method, String path, {Map<String, dynamic>? body}) async {
    final uri = Uri.parse('${TraktConstants.apiBase}$path');
    // An empty access token means an anonymous, login-free session
    // (BACKLOG-U5 — Trakt's comments/ratings reads work with just the app's
    // own client key, verified live). A real session's token is never
    // empty, so this doesn't change authenticated behavior at all.
    final headers = TraktConstants.headers(accessToken: _session.accessToken.isEmpty ? null : _session.accessToken);
    return _http.sendJson(
      method,
      uri,
      headers: headers,
      body: body,
      allowedMethods: const {'GET', 'POST', 'PUT', 'DELETE'},
    );
  }
}

/// [TraktClient.getWatchedTmdbIds]'s parsing, on the decoded bodies.
@visibleForTesting
TrackerWatchedIds parseTraktWatched({required Object? movies, required Object? shows}) {
  int? tmdbOf(Object? media) {
    if (media is! Map) return null;
    final ids = media['ids'];
    final tmdb = ids is Map ? ids['tmdb'] : null;
    return tmdb is int ? tmdb : int.tryParse('${tmdb ?? ''}');
  }

  final movieIds = <int>{
    if (movies is List)
      for (final entry in movies)
        if (entry is Map) ?tmdbOf(entry['movie']),
  };
  final showIds = <int>{};
  if (shows is List) {
    for (final entry in shows) {
      if (entry is! Map) continue;
      final show = entry['show'];
      final id = tmdbOf(show);
      final aired = show is Map ? show['aired_episodes'] : null;
      if (id == null || aired is! int || aired <= 0) continue;
      var watched = 0;
      for (final season in (entry['seasons'] as List?) ?? const []) {
        if (season is! Map || (season['number'] as int? ?? 0) <= 0) continue;
        watched += ((season['episodes'] as List?) ?? const []).length;
      }
      if (watched >= aired) showIds.add(id);
    }
  }
  return TrackerWatchedIds(movies: movieIds, shows: showIds);
}
