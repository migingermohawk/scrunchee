import 'package:flutter/foundation.dart';

import '../models/comments/unified_comment.dart';
import '../models/scrob/scrob_rating.dart';
import '../models/trakt/trakt_ids.dart';
import '../services/scrob/scrob_client.dart';
import '../services/settings_service.dart';
import '../services/tmdb_client.dart';
import '../services/trackers/tracker_session.dart';
import '../services/trackers/tracker_session_utils.dart';
import '../services/trakt/trakt_client.dart';
import '../services/trakt/trakt_constants.dart';
import '../utils/app_logger.dart';
import 'trakt_account_provider.dart';
import 'trakt_comments_provider.dart';

/// Owns the merged, multi-source Comments section (BACKLOG-U5) — Trakt,
/// TMDB, and scrob, each independently toggleable, none requiring a login
/// to *read* (verified live 2026-09-07: Trakt/TMDB both work with just the
/// app's own client key; scrob works via a per-account static API key that
/// isn't an OAuth session either). Deliberately separate from
/// [TraktCommentsProvider], which keeps owning Trakt's write-side actions
/// (posting, liking, deleting, own-rating) — those genuinely do need a real
/// connected Trakt account, unlike reading.
class CommentsProvider extends ChangeNotifier {
  /// [profileId] (BACKLOG-Z2) — see `ScrobProfileProvider`'s own doc comment
  /// for why a constructor-time value is enough here, no live rebind hook.
  CommentsProvider({String? profileId}) : _profileId = profileId;

  final String? _profileId;
  TraktAccountProvider? _traktAccount;
  TraktCommentsProvider? _traktComments;

  String get _scrobBaseUrl => _profileId == null
      ? SettingsService.instance.read(SettingsService.scrobBaseUrl)
      : SettingsService.instance.read(SettingsService.scrobBaseUrlForProfile(_profileId));
  String get _scrobApiKey => _profileId == null
      ? SettingsService.instance.read(SettingsService.scrobApiKey)
      : SettingsService.instance.read(SettingsService.scrobApiKeyForProfile(_profileId));
  String get _scrobUsername => _profileId == null
      ? SettingsService.instance.read(SettingsService.scrobUsername)
      : SettingsService.instance.read(SettingsService.scrobUsernameForProfile(_profileId));

  // BACKLOG-Y37 follow-up (2026-10-04, real-device report on mobile + TV):
  // these three toggles were always read from the global, profile-less
  // prefs — unlike `_scrobBaseUrl`/`_scrobApiKey`/`_scrobUsername` right
  // above, which already branch on `_profileId`. `CommentsSettingsScreen`
  // and `ScrunchSyncService` both write the *profile-scoped* pref
  // (`showTraktCommentsForProfile`/etc.) once a real profile is active —
  // this provider is always constructed with a real `profileId`
  // (`profile_session_screen.dart`), so it was reading a pref nothing ever
  // wrote to, permanently reporting unavailable regardless of what the user
  // toggled on. Comments/Scrob Ratings/Friends-Activity all have the same
  // bug — see the other two providers' own `isAvailable` for the sibling
  // fix.
  bool get isAvailable =>
      SettingsService.instance.read(
        _profileId == null
            ? SettingsService.showTraktComments
            : SettingsService.showTraktCommentsForProfile(_profileId),
      ) ||
      SettingsService.instance.read(
        _profileId == null ? SettingsService.showTmdbComments : SettingsService.showTmdbCommentsForProfile(_profileId),
      ) ||
      SettingsService.instance.read(
        _profileId == null
            ? SettingsService.showScrobComments
            : SettingsService.showScrobCommentsForProfile(_profileId),
      );

  /// [traktComments] supplies the already-built, cached Trakt
  /// friends/following set (BACKLOG-U2) so this provider doesn't duplicate
  /// that fetch — see [_friendIdsFor].
  void onDependenciesChanged(TraktAccountProvider traktAccount, TraktCommentsProvider traktComments) {
    _traktAccount = traktAccount;
    _traktComments = traktComments;
    notifyListeners();
  }

  void onToggleChanged() => notifyListeners();

  /// scrob's own followed-user-ids, cached for the rest of the profile
  /// session — same lazy-Future pattern as [TraktCommentsProvider.friendTraktIds].
  Set<int>? _scrobFollowingIds;
  Future<Set<int>>? _scrobFollowingIdsFuture;

  Future<Set<int>> _scrobFollowingUserIds() {
    final cached = _scrobFollowingIds;
    if (cached != null) return Future.value(cached);
    final baseUrl = _scrobBaseUrl;
    final apiKey = _scrobApiKey;
    final username = _scrobUsername;
    if (baseUrl.isEmpty || apiKey.isEmpty || username.isEmpty) return Future.value(const {});
    return _scrobFollowingIdsFuture ??= (() async {
      final client = ScrobClient(baseUrl: baseUrl, apiKey: apiKey, username: username);
      try {
        return await client.getFollowingUserIds();
      } catch (e) {
        appLogger.d('CommentsProvider: scrob getFollowingUserIds failed', error: e);
        return const <int>{};
      } finally {
        client.dispose();
      }
    })().then((ids) => _scrobFollowingIds = ids).whenComplete(() => _scrobFollowingIdsFuture = null);
  }

  /// Comments from every enabled source, interleaved newest-first
  /// (BACKLOG-U5 — confirmed with the user: merge, don't group, for the
  /// compact row). Each source fails independently and silently (falls back
  /// to an empty list) — a misconfigured/unreachable source shouldn't blank
  /// out the others. Callers wanting the "Group by source" View All sort
  /// should call [UnifiedCommentListSort.groupedBySource] on the result
  /// instead of re-sorting by date.
  ///
  /// [limit] only affects Trakt (its API takes a real `limit` param) —
  /// scrob has no pagination/limit concept at all (always returns
  /// everything it can see), and TMDB's page size isn't configurable, only
  /// its `page` number, which this method doesn't expose (single-fetch
  /// only, no incremental "load more" across sources — see
  /// `TraktCommentsScreen`'s own doc for why a merged, asymmetric-pagination
  /// view doesn't try to replicate Trakt-only infinite scroll).
  Future<List<UnifiedComment>> fetchComments({
    required TraktIds ids,
    required bool isShow,
    int? seasonNumber,
    int? episodeNumber,
    int limit = 20,
  }) async {
    final futures = <Future<List<UnifiedComment>>>[];

    // BACKLOG-AA7 (2026-10-09, real-device report): these three gates used
    // to read the plain global pref, same bug class already fixed in
    // `isAvailable` above (2026-10-04, BACKLOG-Y37 follow-up) but missed
    // here — `isAvailable` deciding "show the section" via the correct
    // per-profile pref while this method decided "which sources to
    // actually fetch" via the wrong global one meant a device whose
    // historical global pref happened to be stale/false could render an
    // empty, "managed"-looking section even though the real per-profile
    // setting was on. Now reads the identical profile-scoped variant
    // `isAvailable` already uses.
    if (SettingsService.instance.read(
      _profileId == null ? SettingsService.showTraktComments : SettingsService.showTraktCommentsForProfile(_profileId),
    )) {
      // Trakt's public comment endpoints still need the app's client id
      // (BACKLOG-AA79: nothing is built in); without one there is nothing to ask.
      if (TraktConstants.clientId.isNotEmpty) futures.add(_fetchTrakt(ids, isShow: isShow, limit: limit));
    }
    final tmdbId = ids.tmdb;
    if (tmdbId != null) {
      if (SettingsService.instance.read(
        _profileId == null ? SettingsService.showTmdbComments : SettingsService.showTmdbCommentsForProfile(_profileId),
      )) {
        futures.add(_fetchTmdb(tmdbId, isMovie: !isShow));
      }
      if (SettingsService.instance.read(
        _profileId == null
            ? SettingsService.showScrobComments
            : SettingsService.showScrobCommentsForProfile(_profileId),
      )) {
        futures.add(_fetchScrob(tmdbId, isShow: isShow, seasonNumber: seasonNumber, episodeNumber: episodeNumber));
      }
    }

    if (futures.isEmpty) return const [];
    final results = await Future.wait(futures);
    final merged = results.expand((c) => c).toList().sortedByDateDesc();
    final withFriends = await _withFriendHighlights(merged);
    return _withScrobRatings(withFriends, tmdbId: tmdbId, isShow: isShow, seasonNumber: seasonNumber);
  }

  static const _scrobRatingConcurrency = 4;

  /// Attaches each scrob commenter's own rating for the title to their
  /// comment (2026-09-10 user request: "hook up the scrob comment with a
  /// rating too", matching how a Trakt/TMDB comment already carries one
  /// via [UnifiedComment.ratingLabel]). scrob keeps ratings in a separate
  /// table/endpoint from comments entirely (BACKLOG-U6), unlike Trakt,
  /// which embeds a rating in the comment payload itself — so this is a
  /// second, bulk per-author lookup after the comments are already in
  /// hand, same bounded-concurrency batching [ScrobRatingsProvider.ratingsFor]
  /// already uses for the same reason. No-op (not an error) when scrob
  /// isn't configured, there's no tmdb id, or no scrob comments came back.
  Future<List<UnifiedComment>> _withScrobRatings(
    List<UnifiedComment> comments, {
    required int? tmdbId,
    required bool isShow,
    int? seasonNumber,
  }) async {
    if (tmdbId == null) return comments;
    final authorIds = comments
        .where((c) => c.source == CommentSource.scrob && c.authorId != null)
        .map((c) => c.authorId!)
        .toSet();
    if (authorIds.isEmpty) return comments;

    final baseUrl = _scrobBaseUrl;
    final apiKey = _scrobApiKey;
    if (baseUrl.isEmpty || apiKey.isEmpty) return comments;

    final client = ScrobClient(baseUrl: baseUrl, apiKey: apiKey);
    try {
      final mediaType = isShow ? 'series' : 'movie';
      final ratings = <int, ScrobRating>{};
      final ids = authorIds.toList();
      for (var i = 0; i < ids.length; i += _scrobRatingConcurrency) {
        final batch = ids.skip(i).take(_scrobRatingConcurrency);
        final batchResults = await Future.wait(
          batch.map((id) async {
            final rating = await client.getUserRating(
              userId: id,
              tmdbId: tmdbId,
              mediaType: mediaType,
              seasonNumber: seasonNumber,
            );
            return MapEntry(id, rating);
          }),
        );
        for (final entry in batchResults) {
          if (entry.value != null) ratings[entry.key] = entry.value!;
        }
      }
      if (ratings.isEmpty) return comments;
      return comments.map((c) {
        if (c.source != CommentSource.scrob || c.authorId == null) return c;
        final rating = ratings[c.authorId];
        return rating == null ? c : c.copyWithRating(rating: rating.rating, ratingMax: 10);
      }).toList();
    } catch (e) {
      appLogger.d('CommentsProvider: scrob rating attach failed', error: e);
      return comments;
    } finally {
      client.dispose();
    }
  }

  /// Marks each comment's [UnifiedComment.isFriend] against the
  /// appropriate per-source friend set — Trakt's existing
  /// friends/following list, and scrob's own (currently preview-limited —
  /// see [ScrobClient.getFollowingUserIds]). TMDB comments never get
  /// highlighted (no friends/following concept for that source here).
  Future<List<UnifiedComment>> _withFriendHighlights(List<UnifiedComment> comments) async {
    if (comments.isEmpty) return comments;
    final needsTrakt = comments.any((c) => c.source == CommentSource.trakt);
    final needsScrob = comments.any((c) => c.source == CommentSource.scrob);
    if (!needsTrakt && !needsScrob) return comments;

    final traktFriendIds = needsTrakt
        ? await (_traktComments?.friendTraktIds() ?? Future.value(const <int>{}))
        : const <int>{};
    final scrobFriendIds = needsScrob ? await _scrobFollowingUserIds() : const <int>{};

    return comments.map((c) {
      final friendIds = switch (c.source) {
        CommentSource.trakt => traktFriendIds,
        CommentSource.scrob => scrobFriendIds,
        CommentSource.tmdb => const <int>{},
      };
      final isFriend = c.authorId != null && friendIds.contains(c.authorId);
      return isFriend ? c.copyWithFriend(true) : c;
    }).toList();
  }

  Future<List<UnifiedComment>> _fetchTrakt(TraktIds ids, {required bool isShow, int limit = 20}) async {
    final client = _traktAccount?.isConnected == true
        ? _traktAccount!.buildReadOnlyClient()
        : TraktClient(
            TrackerSession(accessToken: '', createdAt: trackerSessionNowEpochSeconds()),
            onSessionInvalidated: () {},
          );
    if (client == null) return const [];
    try {
      final pathId = await client.resolveTraktPathId(ids, isShow: isShow);
      if (pathId == null) return const [];
      final page = isShow
          ? await client.getShowComments(pathId, limit: limit)
          : await client.getMovieComments(pathId, limit: limit);
      return page.comments.map(UnifiedComment.fromTrakt).toList();
    } catch (e) {
      appLogger.d('CommentsProvider: Trakt fetch failed', error: e);
      return const [];
    } finally {
      client.dispose();
    }
  }

  Future<List<UnifiedComment>> _fetchTmdb(int tmdbId, {required bool isMovie}) async {
    final client = TmdbClient.current();
    if (client == null) return const [];
    try {
      final reviews = await client.fetchReviews(tmdbId: tmdbId, isMovie: isMovie);
      return reviews.map(UnifiedComment.fromTmdb).toList();
    } catch (e) {
      appLogger.d('CommentsProvider: TMDB fetch failed', error: e);
      return const [];
    }
  }

  Future<List<UnifiedComment>> _fetchScrob(
    int tmdbId, {
    required bool isShow,
    int? seasonNumber,
    int? episodeNumber,
  }) async {
    final baseUrl = _scrobBaseUrl;
    final apiKey = _scrobApiKey;
    if (baseUrl.isEmpty || apiKey.isEmpty) {
      // Was a bare, silent no-op with no log line at all - a user report of
      // "no scrob comments" with an enabled toggle produced a log with zero
      // scrob-related entries, indistinguishable from the feature just not
      // being called. Logged once per fetch (debug level, not spammy).
      appLogger.d(
        'CommentsProvider: skipping scrob fetch - baseUrl or apiKey not set '
        '(baseUrl empty: ${baseUrl.isEmpty}, apiKey empty: ${apiKey.isEmpty})',
      );
      return const [];
    }
    final client = ScrobClient(baseUrl: baseUrl, apiKey: apiKey);
    try {
      final comments = await client.getComments(
        mediaType: isShow ? 'series' : 'movie',
        tmdbId: tmdbId,
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber,
      );
      return comments.map(UnifiedComment.fromScrob).toList();
    } catch (e) {
      appLogger.d('CommentsProvider: scrob fetch failed', error: e);
      return const [];
    } finally {
      client.dispose();
    }
  }
}
