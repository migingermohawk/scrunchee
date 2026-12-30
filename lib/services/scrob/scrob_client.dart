import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:http/http.dart' as http;

import '../../models/scrob/scrob_comment.dart';
import '../../models/scrob/scrob_friend_profile.dart';
import '../../models/scrob/scrob_profile.dart';
import '../../models/scrob/scrob_profile_stats.dart';
import '../../models/scrob/scrob_rating.dart';
import '../../models/scrob/scrob_recommendation.dart';
import '../../models/scrob/scrob_watched_ids.dart';
import '../../models/scrob/scrob_watcher.dart';
import '../trackers/tracker_constants.dart';
import 'scrob_capabilities.dart';
import '../trackers/tracker_exceptions.dart';
import '../trackers/tracker_http_client.dart';
import '../../utils/log_redaction_manager.dart';

/// HTTP wrapper for a self-hosted scrob instance's comments (BACKLOG-U5).
///
/// Auth is a single static per-account API key (`api_key` query param —
/// scrob's own webhook/Radarr-Sonarr-style external-integration mechanism,
/// confirmed to bypass the frontend's cookie/session gate entirely), not an
/// OAuth session — there's no refresh, no expiry to handle, unlike
/// [TrackerService.trakt]. Every real backend route is reached through the
/// deployed instance's own frontend reverse-proxy prefix, `/api/proxy/<path>`
/// (confirmed live 2026-09-07 against `routers/comments.py`'s real
/// `prefix="/comments"` mount) — there is no separately-exposed backend port
/// on a typical self-hosted deployment.
///
/// Comment reads only ever return what the account is already allowed to
/// see (its own comments, plus any commenter whose scrob profile is
/// public). Posting/editing/deleting (BACKLOG-U5 v2, added 2026-09-10) and
/// ratings (BACKLOG-U6) both work with just this static API key too — no
/// per-user JWT login needed, since `get_current_user_or_api_key_strict`
/// accepts api_key auth for both.
class ScrobClient {
  final String baseUrl;
  final String apiKey;

  /// The API key account's own username — only needed for
  /// [getFollowingUserIds] (see its own doc comment for why); comment
  /// reads don't use it at all. Null/empty just makes that one method a
  /// no-op instead of failing the rest of the client.
  final String? username;
  final TrackerHttpClient _http;

  /// What this Scrob turns out not to have is remembered in [capabilities] (the app's shared one
  /// unless a test passes its own), so the features that need it can be hidden.
  ScrobClient({
    required this.baseUrl,
    required this.apiKey,
    this.username,
    http.Client? httpClient,
    ScrobCapabilities? capabilities,
  }) : _capabilities = capabilities ?? ScrobCapabilities.instance,
       _http = TrackerHttpClient(service: TrackerService.scrob, logLabel: 'scrob', httpClient: httpClient) {
    LogRedactionManager.registerToken(apiKey);
  }

  final ScrobCapabilities _capabilities;

  /// Tell [ScrobCapabilities] what one answer showed about [feature].
  void _observe(ScrobFeature feature, http.Response res) =>
      _capabilities.observe(baseUrl, feature, res.statusCode, res.body);

  void dispose() => _http.dispose();

  /// Comments for one piece of media, newest-first (scrob's own default
  /// ordering — see `list_comments`'s `order_by(Comment.created_at.desc())`).
  /// Only ever returns comments the authenticated account can already see:
  /// its own, plus any commenter whose scrob profile is public.
  Future<List<ScrobComment>> getComments({
    required String mediaType,
    required int tmdbId,
    int? seasonNumber,
    int? episodeNumber,
  }) async {
    final uri = Uri.parse('$baseUrl/api/proxy/comments').replace(
      queryParameters: {
        'media_type': mediaType,
        'tmdb_id': tmdbId.toString(),
        if (seasonNumber != null) 'season_number': seasonNumber.toString(),
        if (episodeNumber != null) 'episode_number': episodeNumber.toString(),
        'api_key': apiKey,
      },
    );

    final res = await _http.send('GET', uri, operation: 'scrob GET /comments');
    if (res.statusCode != 200) {
      throw TrackerApiException(service: TrackerService.scrob, statusCode: res.statusCode, body: res.body);
    }

    final data = jsonDecode(res.body);
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map((json) => ScrobComment.fromJson(json, baseUrl: baseUrl, apiKey: apiKey))
        .toList();
  }

  /// Personalized recommendations (BACKLOG-U8) — `GET /media/recommended`,
  /// seeded server-side from the account's own most-recently-collected
  /// titles via TMDB's per-title recommendations endpoint. Previously dead
  /// code on scrob's own server (no `@router` decorator at all, confirmed
  /// via `git log -S` against the real source) until wired up specifically
  /// for this — see `media-trackers/scrob-scrunchee` PR #2. Movies and
  /// shows come back interleaved in one list; callers that need them split
  /// filter on [ScrobRecommendation.isShow] themselves.
  Future<List<ScrobRecommendation>> getRecommended() async {
    final uri = Uri.parse('$baseUrl/api/proxy/media/recommended').replace(queryParameters: {'api_key': apiKey});

    final res = await _http.send('GET', uri, operation: 'scrob GET /media/recommended');
    _observe(ScrobFeature.recommendations, res);
    if (res.statusCode != 200) {
      throw TrackerApiException(service: TrackerService.scrob, statusCode: res.statusCode, body: res.body);
    }

    final data = jsonDecode(res.body);
    final results = data is Map<String, dynamic> ? data['results'] : null;
    if (results is! List) return const [];
    return results.whereType<Map<String, dynamic>>().map(ScrobRecommendation.fromJson).toList();
  }

  /// User ids this account follows on scrob, for cross-referencing against
  /// a comment's `authorId` (friend-highlight, mirroring the existing
  /// Trakt-only treatment in `trakt_comments_section.dart`).
  ///
  /// **Resolving "my own id"**: see [resolveOwnUserId]'s own doc — this
  /// fork's `/auth/me` now accepts the api_key directly (2026-09-10,
  /// scrob-scrunchee PR #14), with `/profile/search?q=<username>` +
  /// `is_self` as the fallback for an unforked/older instance where
  /// `/auth/me` still 401s for an api_key caller (confirmed live
  /// 2026-09-08, before that fix existed). Returns empty (a no-op, not an
  /// error) when neither resolves to an id.
  ///
  /// Reads the full paginated following list (`/profile/{id}/following-list`)
  /// where scrob has it; an older instance only has the 8-item preview on the
  /// profile response, so it is complete only for 8 or fewer follows there.
  Future<Set<int>> getFollowingUserIds() async {
    final following = await _fetchFollowingRaw();
    return following.map((u) => u['id']).whereType<int>().toSet();
  }

  /// Same up-to-8-item preview as [getFollowingUserIds], but with the
  /// display name/avatar each card needs (BACKLOG-U6's friend-ratings row)
  /// instead of a bare id set.
  Future<List<ScrobFriendProfile>> getFollowingProfiles() async {
    final following = await _fetchFollowingRaw();
    return following.map((u) => ScrobFriendProfile.fromJson(u, baseUrl: baseUrl, apiKey: apiKey)).toList();
  }

  Future<List<Map<String, dynamic>>> _fetchFollowingRaw() async {
    final myId = await resolveOwnUserId();
    if (myId == null) return const [];

    // The real, paginated list first (`GET /profile/{id}/following-list`, the
    // same route scrob's own Following page uses) — the profile response's
    // own `following` is a fixed 8-item preview, so anyone following more
    // than eight accounts lost the rest from every friends feature. An older
    // scrob without the route falls back to the preview below.
    try {
      final all = <Map<String, dynamic>>[];
      var page = 1;
      var totalPages = 1;
      while (page <= totalPages && page <= _maxFollowingPages) {
        final res = await _http.send(
          'GET',
          Uri.parse(
            '$baseUrl/api/proxy/profile/$myId/following-list',
          ).replace(queryParameters: {'api_key': apiKey, 'page': '$page'}),
          operation: 'scrob GET /profile/{id}/following-list',
        );
        _observe(ScrobFeature.followLists, res);
        if (res.statusCode != 200) break;
        final data = jsonDecode(res.body);
        if (data is! Map) break;
        final results = data['results'];
        if (results is List) all.addAll(results.whereType<Map<String, dynamic>>());
        totalPages = data['total_pages'] as int? ?? 1;
        page++;
      }
      if (all.isNotEmpty) return all;
    } catch (_) {
      // Fall through to the preview.
    }

    final profileRes = await _http.send(
      'GET',
      Uri.parse('$baseUrl/api/proxy/profile/$myId').replace(queryParameters: {'api_key': apiKey}),
      operation: 'scrob GET /profile/{id}',
    );
    if (profileRes.statusCode != 200) return const [];
    final profile = jsonDecode(profileRes.body);
    if (profile is! Map) return const [];
    final following = profile['following'];
    if (following is! List) return const [];
    return following.whereType<Map<String, dynamic>>().toList();
  }

  /// Pages of the following list read at most (a server-sized list is one).
  static const _maxFollowingPages = 5;

  /// Full profile detail for [userId] — bio, stats, recently-watched/top-
  /// rated rails, recent comments, and followers/following (BACKLOG-X2).
  /// Works for this account's own id or any other user's, same endpoint,
  /// same server-side privacy gate `_fetchFollowingRaw` already relies on
  /// implicitly. Null (not an error) for a 404 (no such user) or 403 (a
  /// private profile this account can't see) — both real, expected outcomes
  /// a profile screen needs to render an empty/private state for, not
  /// exceptional failures.
  Future<ScrobProfile?> getProfile(int userId) async {
    final res = await _http.send(
      'GET',
      Uri.parse('$baseUrl/api/proxy/profile/$userId').replace(queryParameters: {'api_key': apiKey}),
      operation: 'scrob GET /profile/{id}',
    );
    if (res.statusCode == 404 || res.statusCode == 403) return null;
    if (res.statusCode != 200) {
      throw TrackerApiException(service: TrackerService.scrob, statusCode: res.statusCode, body: res.body);
    }
    final data = jsonDecode(res.body);
    if (data is! Map<String, dynamic>) return null;
    return ScrobProfile.fromJson(data, baseUrl: baseUrl, apiKey: apiKey);
  }

  /// Watch-time split + genre breakdown for [userId] (BACKLOG-X2) —
  /// `GET /profile/{user_id}/stats`, same privacy gate as [getProfile]. That
  /// endpoint also returns activity timelines/rating distributions this app
  /// doesn't chart yet; [ScrobProfileStats.fromJson] only reads the fields
  /// it actually uses; everything else in the response is ignored. Null for
  /// a 404/403, same reasoning as [getProfile].
  Future<ScrobProfileStats?> getProfileStats(int userId) async {
    final res = await _http.send(
      'GET',
      Uri.parse('$baseUrl/api/proxy/profile/$userId/stats').replace(queryParameters: {'api_key': apiKey}),
      operation: 'scrob GET /profile/{id}/stats',
    );
    if (res.statusCode == 404 || res.statusCode == 403) return null;
    if (res.statusCode != 200) {
      throw TrackerApiException(service: TrackerService.scrob, statusCode: res.statusCode, body: res.body);
    }
    final data = jsonDecode(res.body);
    if (data is! Map<String, dynamic>) return null;
    return ScrobProfileStats.fromJson(data);
  }

  /// Resolves this account's own numeric scrob id. Shared by every method
  /// that needs "my own id," including [getUserRating] when looking up the
  /// signed-in account's own rating (BACKLOG-U6) — there's no dedicated
  /// "my rating" endpoint, so this reuses the same single-item lookup any
  /// friend's rating goes through.
  ///
  /// Tries `GET /auth/me` first (2026-09-10 user request, "can we not add
  /// something into the API directly" — this fork's own backend now
  /// accepts the api_key there too, scrob-scrunchee PR #14), which needs
  /// nothing but the key itself. Falls back to the older `/profile/search`
  /// + `is_self` + username-match approach (see [getFollowingUserIds]'s own
  /// doc for why that one's needed at all) for anyone still pointed at an
  /// unforked/older scrob instance where `/auth/me` stays JWT-only and 401s
  /// for an api_key caller.
  Future<int?> resolveOwnUserId() async {
    try {
      final meRes = await _http.send(
        'GET',
        Uri.parse('$baseUrl/api/proxy/auth/me').replace(queryParameters: {'api_key': apiKey}),
        operation: 'scrob GET /auth/me',
      );
      if (meRes.statusCode == 200) {
        final meBody = jsonDecode(meRes.body);
        final myId = meBody is Map ? meBody['id'] : null;
        if (myId is int) return myId;
      }
    } catch (_) {
      // Falls through to the username-search path below.
    }

    final uname = username;
    if (uname == null || uname.isEmpty) return null;

    final searchRes = await _http.send(
      'GET',
      Uri.parse('$baseUrl/api/proxy/profile/search').replace(queryParameters: {'q': uname, 'api_key': apiKey}),
      operation: 'scrob GET /profile/search',
    );
    if (searchRes.statusCode != 200) return null;
    final searchBody = jsonDecode(searchRes.body);
    if (searchBody is! Map) return null;
    final results = searchBody['results'];
    if (results is! List) return null;
    final self = results
        .whereType<Map<String, dynamic>>()
        .where((u) => u['is_self'] == true && (u['username'] as String?)?.toLowerCase() == uname.toLowerCase())
        .firstOrNull;
    final myId = self?['id'];
    return myId is int ? myId : null;
  }

  /// A specific user's rating for a specific title (BACKLOG-U6) —
  /// `GET /profile/{user_id}/rating`, the single-item cross-user lookup
  /// this item added to scrob's own backend (previously only a paginated
  /// "list every rated title" endpoint existed, which doesn't scale to
  /// looking up one rating per friend shown on a page). Pass this
  /// account's own resolved id (see [resolveOwnUserId]) to look up its
  /// own rating through the same path — there's no separate "my rating"
  /// endpoint. Returns null (not an error) when the user hasn't rated
  /// this title, or their profile isn't visible to this account.
  Future<ScrobRating?> getUserRating({
    required int userId,
    required int tmdbId,
    required String mediaType,
    int? seasonNumber,
    String? episodeOrder,
  }) async {
    final uri = Uri.parse('$baseUrl/api/proxy/profile/$userId/rating').replace(
      queryParameters: {
        'tmdb_id': tmdbId.toString(),
        'media_type': mediaType,
        if (seasonNumber != null) 'season_number': seasonNumber.toString(),
        if (episodeOrder != null) 'episode_order': episodeOrder,
        'api_key': apiKey,
      },
    );
    final res = await _http.send('GET', uri, operation: 'scrob GET /profile/{id}/rating');
    // A 404 is either "this person has not rated it" (the fork's answer) or "this Scrob has no such
    // route" (a stock one); ScrobCapabilities tells them apart.
    _observe(ScrobFeature.friendRatings, res);
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) {
      throw TrackerApiException(service: TrackerService.scrob, statusCode: res.statusCode, body: res.body);
    }
    final data = jsonDecode(res.body);
    if (data is! Map<String, dynamic>) return null;
    return ScrobRating.fromJson(data);
  }

  /// Submits (or overwrites — scrob upserts on the same title/season/
  /// episode-order key) this account's own rating, with an optional review
  /// in the same call (BACKLOG-U6 — unlike Trakt, scrob natively supports
  /// rate+review as one action, see `RatingIn`/`submit_rating`).
  Future<ScrobRating> submitRating({
    required int tmdbId,
    required String mediaType,
    required double rating,
    String? review,
    int? seasonNumber,
    String? episodeOrder,
  }) async {
    final uri = Uri.parse('$baseUrl/api/proxy/ratings').replace(queryParameters: {'api_key': apiKey});
    final res = await _http.sendJson(
      'POST',
      uri,
      operation: 'scrob POST /ratings',
      body: {
        'tmdb_id': tmdbId,
        'media_type': mediaType,
        'rating': rating,
        if (review != null && review.isNotEmpty) 'review': review,
        if (seasonNumber != null) 'season_number': seasonNumber,
        if (episodeOrder != null) 'episode_order': episodeOrder,
      },
    );
    if (res.statusCode != 200) {
      throw TrackerApiException(service: TrackerService.scrob, statusCode: res.statusCode, body: res.body);
    }
    return ScrobRating.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Marks a title watched in this account's scrob history (BACKLOG-AA19,
  /// Feature 40 — Discovery's "Mark as Watched"): a movie via
  /// `POST /history`, a whole show via `POST /history/show-all`.
  Future<void> addToHistory({required int tmdbId, required bool isShow, int? tvdbId}) => isShow
      ? _post('history/show-all', {'series_tmdb_id': tmdbId, 'series_tvdb_id': ?tvdbId})
      : _post('history', {'media_type': 'movie', 'tmdb_id': tmdbId});

  /// One episode by its show's TMDB id + season/episode numbers — scrob
  /// looks the episode up by that context first, so the episode's own TMDB
  /// id (which a media server rarely carries) isn't needed; `tmdb_id` is a
  /// required field of the request model but unused on this path.
  Future<void> addEpisodeToHistory({
    required int seriesTmdbId,
    required int season,
    required int episode,
    int? seriesTvdbId,
  }) => _post('history', {
    'tmdb_id': 0,
    'media_type': 'episode',
    'series_tmdb_id': seriesTmdbId,
    'series_tvdb_id': ?seriesTvdbId,
    'season_number': season,
    'episode_number': episode,
  });

  /// Every aired episode of one season.
  Future<void> addSeasonToHistory({required int seriesTmdbId, required int season, int? seriesTvdbId}) => _post(
    'history/season',
    {'series_tmdb_id': seriesTmdbId, 'series_tvdb_id': ?seriesTvdbId, 'season_number': season},
  );

  /// Removes a movie (`DELETE /history/item`) or a whole show
  /// (`DELETE /history/show-all`) from this account's history.
  Future<void> removeFromHistory({required int tmdbId, required bool isShow}) => isShow
      ? _delete('history/show-all', {'series_tmdb_id': '$tmdbId'})
      : _delete('history/item', {'tmdb_id': '$tmdbId', 'media_type': 'movie'});

  Future<void> removeSeasonFromHistory({required int seriesTmdbId, required int season}) =>
      _delete('history/season', {'series_tmdb_id': '$seriesTmdbId', 'season_number': '$season'});

  /// Starts a live playback session (`POST /history/session/start`) and
  /// returns its key, for [updateSession] heartbeats and [completeSession] /
  /// [discardSession]. A playing session scrob doesn't hear from again is
  /// auto-completed once its runtime elapses, so pauses must be reported.
  Future<String?> startSession({
    required String mediaType,
    int? tmdbId,
    int? showTmdbId,
    int? season,
    int? episode,
    String? title,
    int? runtimeMinutes,
  }) async {
    final res = await _post('history/session/start', {
      'media_type': mediaType,
      'tmdb_id': ?tmdbId,
      'show_tmdb_id': ?showTmdbId,
      'season_number': ?season,
      'episode_number': ?episode,
      'title': ?title,
      'runtime': ?runtimeMinutes,
    });
    final body = jsonDecode(res.body);
    return body is Map ? body['session_key'] as String? : null;
  }

  Future<void> updateSession(String sessionKey, {required int progressSeconds, required bool playing}) async {
    final uri = _uri('history/session/${Uri.encodeComponent(sessionKey)}');
    final res = await _http.sendJson(
      'PATCH',
      uri,
      operation: 'scrob PATCH /history/session',
      body: {'progress_seconds': progressSeconds, 'state': playing ? 'playing' : 'paused'},
    );
    _check(res);
  }

  /// Ends the session and records a watch event.
  Future<void> completeSession(String sessionKey) async {
    await _post('history/session/${Uri.encodeComponent(sessionKey)}/complete', const {});
  }

  /// Ends the session without recording a watch.
  Future<void> discardSession(String sessionKey) =>
      _delete('history/session/${Uri.encodeComponent(sessionKey)}', const {});

  // ---------------------------------------------------------------------
  // Discovery watch state (Feature 46) — scrob-scrunchee PR #19 routes. An
  // unforked/older scrob answers 404/405 to these; reads treat that as
  // "nothing", writes throw like any other failed call.
  // ---------------------------------------------------------------------

  /// Watched (movies; shows only when fully watched) and dropped TMDB ids.
  Future<ScrobWatchedIds> getWatchedIds() async {
    final res = await _http.send('GET', _uri('history/watched-ids'), operation: 'scrob GET /history/watched-ids');
    _observe(ScrobFeature.watchedIds, res);
    if (res.statusCode == 404 || res.statusCode == 405) return ScrobWatchedIds.empty;
    _check(res);
    final body = jsonDecode(res.body);
    return body is Map<String, dynamic> ? ScrobWatchedIds.fromJson(body) : ScrobWatchedIds.empty;
  }

  /// "Not interested": scrob drops the title (hidden from its own Discover,
  /// Next Up and Calendar too) without touching watch history.
  Future<void> dropTitle({required int tmdbId, required bool isShow}) =>
      _post(isShow ? 'history/drop/show' : 'history/drop/movie', {'tmdb_id': tmdbId});

  Future<void> undropTitle({required int tmdbId, required bool isShow}) =>
      _delete(isShow ? 'history/drop/show' : 'history/drop/movie', {'tmdb_id': '$tmdbId'});

  /// Followed accounts that watched the title, newest first ("Watched by").
  Future<List<ScrobWatcher>> getWatchers({required int tmdbId, required bool isShow}) async {
    final type = isShow ? 'series' : 'movie';
    final res = await _http.send(
      'GET',
      _uri('media/$type/$tmdbId/watchers'),
      operation: 'scrob GET /media/{type}/{id}/watchers',
    );
    _observe(ScrobFeature.watchers, res);
    if (res.statusCode == 404 || res.statusCode == 405) return const [];
    _check(res);
    final body = jsonDecode(res.body);
    final watchers = body is Map ? body['watchers'] : null;
    if (watchers is! List) return const [];
    return watchers
        .whereType<Map<String, dynamic>>()
        .map((w) => ScrobWatcher.fromJson(w, baseUrl: baseUrl, apiKey: apiKey))
        .toList();
  }

  Uri _uri(String path, [Map<String, String> query = const {}]) =>
      Uri.parse('$baseUrl/api/proxy/$path').replace(queryParameters: {...query, 'api_key': apiKey});

  void _check(http.Response res) {
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw TrackerApiException(service: TrackerService.scrob, statusCode: res.statusCode, body: res.body);
    }
  }

  Future<http.Response> _post(String path, Map<String, Object?> body) async {
    final res = await _http.sendJson('POST', _uri(path), operation: 'scrob POST /$path', body: body);
    _check(res);
    return res;
  }

  Future<void> _delete(String path, Map<String, String> query) async {
    final res = await _http.send('DELETE', _uri(path, query), operation: 'scrob DELETE /$path');
    _check(res);
  }

  /// Posts a new comment (BACKLOG-U5 v2, 2026-09-10 — api_key-authenticated
  /// posting, added specifically because this client only ever has a static
  /// API key, never a per-user JWT login). Needs `POST /comments` to accept
  /// api_key auth server-side (`get_current_user_or_api_key_strict`, scrob-
  /// scrunchee PR #15) — an unforked/older scrob instance will 401 here.
  Future<ScrobComment> postComment({
    required String mediaType,
    required int tmdbId,
    int? seasonNumber,
    int? episodeNumber,
    required String content,
    bool isSpoiler = false,
  }) async {
    final uri = Uri.parse('$baseUrl/api/proxy/comments').replace(queryParameters: {'api_key': apiKey});
    final res = await _http.sendJson(
      'POST',
      uri,
      operation: 'scrob POST /comments',
      body: {
        'media_type': mediaType,
        'tmdb_id': tmdbId,
        if (seasonNumber != null) 'season_number': seasonNumber,
        if (episodeNumber != null) 'episode_number': episodeNumber,
        'content': content,
        'is_spoiler': isSpoiler,
      },
    );
    _observe(ScrobFeature.commentWrite, res);
    if (res.statusCode != 200) {
      throw TrackerApiException(service: TrackerService.scrob, statusCode: res.statusCode, body: res.body);
    }
    return ScrobComment.fromJson(jsonDecode(res.body) as Map<String, dynamic>, baseUrl: baseUrl, apiKey: apiKey);
  }

  /// Edits this account's own comment — 403s server-side if [commentId]
  /// belongs to someone else.
  Future<void> updateComment({required int commentId, required String content, bool isSpoiler = false}) async {
    final uri = Uri.parse('$baseUrl/api/proxy/comments/$commentId').replace(queryParameters: {'api_key': apiKey});
    final res = await _http.sendJson(
      'PATCH',
      uri,
      operation: 'scrob PATCH /comments/$commentId',
      body: {'content': content, 'is_spoiler': isSpoiler},
    );
    _observe(ScrobFeature.commentWrite, res);
    if (res.statusCode != 200) {
      throw TrackerApiException(service: TrackerService.scrob, statusCode: res.statusCode, body: res.body);
    }
  }

  /// Deletes this account's own comment (or any comment, if the account is
  /// a scrob admin — matches `delete_comment`'s own server-side rule).
  Future<void> deleteComment(int commentId) async {
    final uri = Uri.parse('$baseUrl/api/proxy/comments/$commentId').replace(queryParameters: {'api_key': apiKey});
    final res = await _http.send('DELETE', uri, operation: 'scrob DELETE /comments/$commentId');
    _observe(ScrobFeature.commentWrite, res);
    if (res.statusCode != 200) {
      throw TrackerApiException(service: TrackerService.scrob, statusCode: res.statusCode, body: res.body);
    }
  }
}
