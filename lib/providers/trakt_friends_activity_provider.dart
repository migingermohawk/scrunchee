import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/trakt/trakt_comment.dart';
import '../models/trakt/trakt_ids.dart';
import '../services/settings_service.dart';
import '../utils/app_logger.dart';
import '../utils/future_extensions.dart';
import 'trakt_account_provider.dart';

/// One friend's watched/rated status for a single title (BACKLOG-U3).
/// [rating] is null if they haven't rated it; [watchedAt] is null only
/// if they rated without a matching watched entry (rare, but Trakt
/// allows rating something you haven't marked watched through this app).
class TraktFriendActivity {
  final TraktCommentUser friend;
  final int? rating;
  final DateTime? watchedAt;

  const TraktFriendActivity({required this.friend, this.rating, this.watchedAt});
}

/// One friend's full watched/ratings history, cached in memory for the
/// rest of the profile session (or until [TraktFriendsActivityProvider]
/// clears/refreshes it).
class _FriendCache {
  final TraktCommentUser profile;
  final Map<int, DateTime> movieWatched;
  final Map<int, DateTime> showWatched;
  final Map<int, int> movieRatings;
  final Map<int, int> showRatings;

  const _FriendCache({
    required this.profile,
    required this.movieWatched,
    required this.showWatched,
    required this.movieRatings,
    required this.showRatings,
  });
}

/// Per-title "which of my friends watched/rated this" (BACKLOG-U3) —
/// deliberately *not* a background-synced, persisted cache: researched
/// and rejected in favor of this lighter approach after the user
/// pushed back on a local-sync design. Trakt has no per-title lookup
/// endpoint, so this still has to fetch each friend's full watched/
/// ratings history — but does it as one bounded-concurrency, in-memory,
/// TTL'd fetch triggered lazily by [activityFor] (called from a detail
/// page's chip/section, not proactively at launch) — so someone with a
/// large friend list only ever pays this cost if they actually open a
/// detail page this session, not on every cold start regardless of
/// whether they browse anything. Once filled, every title is served
/// from that cache with zero further network calls until it goes stale
/// (or "Clear Cache" forces a refresh). No Drift table, no scheduled
/// job, nothing persisted across an app restart.
///
/// Real API research (2026-09-02, verified live against `api.trakt.tv`,
/// not just the docs):
/// - `GET /users/:id/watched/movies?extended=min` returns a friend's
///   *entire* watched history in one unpaginated request as a compact
///   `{trakt_id: [watched_at, ...]}` dict — confirmed against a real
///   1786-movie history (~123KB, no pagination headers at all). The
///   non-extended route looked similarly simple but silently caps at
///   100 items for an active watcher, with no signal that it did so —
///   a real trap this provider avoids by always using `extended=min`.
/// - Shows work the same way, one level deeper
///   (`{show_id: {season: {episode: [...]}}}`), flattened to
///   show-level here since per-episode granularity isn't needed.
/// - Ratings *are* paginated (`limit=250` real max, confirmed live),
///   so a very prolific rater needs more than one page — handled via
///   the real `X-Pagination-Page-Count` header, the same lesson learned
///   fixing U4's "not all comments loading" bug.
class TraktFriendsActivityProvider extends ChangeNotifier {
  static const _cacheTtl = Duration(hours: 24);
  static const _concurrency = 4;

  TraktAccountProvider? _traktAccount;
  Map<int, _FriendCache>? _cache;
  DateTime? _cachedAt;
  Future<void>? _loadFuture;

  bool get isAvailable =>
      (_traktAccount?.isConnected ?? false) && SettingsService.instance.read(SettingsService.showTraktFriendsActivity);

  bool get isLoading => _loadFuture != null;

  bool get _isCacheFresh => _cache != null && _cachedAt != null && DateTime.now().difference(_cachedAt!) < _cacheTtl;

  void onDependenciesChanged(TraktAccountProvider traktAccount) {
    final reconnected = _traktAccount?.isConnected != true && traktAccount.isConnected;
    _traktAccount = traktAccount;
    if (reconnected) _resetCache();
    notifyListeners();
  }

  void onToggleChanged() => notifyListeners();

  void _resetCache() {
    _cache = null;
    _cachedAt = null;
  }

  /// Clears the cache and immediately refetches — "Clear Cache" in
  /// Settings is really "get fresh data now," not just "forget what we
  /// had," since the whole point is showing current activity.
  Future<void> clearCache() {
    _resetCache();
    notifyListeners();
    return ensureLoaded(force: true);
  }

  /// Fills the cache if missing/stale. Safe to call repeatedly — an
  /// in-flight load is shared, not duplicated.
  Future<void> ensureLoaded({bool force = false}) {
    if (!isAvailable) return Future.value();
    if (!force && _isCacheFresh) return Future.value();
    return _loadFuture ??= _load().whenComplete(() => _loadFuture = null);
  }

  Future<void> _load() async {
    final account = _traktAccount;
    final client = account?.buildReadOnlyClient();
    if (client == null) return;
    notifyListeners(); // isLoading flips true
    try {
      final profiles = await client.getFriendsAndFollowingProfiles();
      final loaded = await collectInBatches(
        profiles.toList(),
        concurrency: _concurrency,
        lookup: (profile) async {
          final id = profile.ids.trakt;
          if (id == null) return null;
          final userId = id.toString();
          // Started together (concurrent on the wire), joined in turn —
          // no need for Future.wait across mixed return types here.
          final movieWatchedFuture = client.getWatchedMoviesMinimal(userId);
          final showWatchedFuture = client.getWatchedShowsMinimal(userId);
          final movieRatingsFuture = client.getUserRatingsMovies(userId);
          final showRatingsFuture = client.getUserRatingsShows(userId);
          return MapEntry(
            id,
            _FriendCache(
              profile: profile,
              movieWatched: await movieWatchedFuture,
              showWatched: await showWatchedFuture,
              movieRatings: await movieRatingsFuture,
              showRatings: await showRatingsFuture,
            ),
          );
        },
      );
      final entries = Map<int, _FriendCache>.fromEntries(loaded);
      _cache = entries;
      _cachedAt = DateTime.now();
    } catch (e) {
      appLogger.d('TraktFriendsActivityProvider: load failed', error: e);
    } finally {
      client.dispose();
      notifyListeners();
    }
  }

  /// Friends who watched and/or rated [ids], newest-watched first.
  /// Empty (not an error) when unavailable, not yet loaded, or nobody
  /// among the cached friends has touched this title.
  Future<List<TraktFriendActivity>> activityFor({required TraktIds ids, required bool isShow}) async {
    if (!isAvailable) return const [];
    await ensureLoaded();
    final cache = _cache;
    if (cache == null || cache.isEmpty) return const [];

    final account = _traktAccount;
    final client = account?.buildReadOnlyClient();
    if (client == null) return const [];
    try {
      final resolvedId = await client.resolveTraktId(ids, isShow: isShow);
      if (resolvedId == null) return const [];

      final result = <TraktFriendActivity>[];
      for (final friend in cache.values) {
        final watchedAt = isShow ? friend.showWatched[resolvedId] : friend.movieWatched[resolvedId];
        final rating = isShow ? friend.showRatings[resolvedId] : friend.movieRatings[resolvedId];
        if (watchedAt == null && rating == null) continue;
        result.add(TraktFriendActivity(friend: friend.profile, rating: rating, watchedAt: watchedAt));
      }
      result.sort((a, b) {
        final aTime = a.watchedAt;
        final bTime = b.watchedAt;
        if (aTime == null && bTime == null) return 0;
        if (aTime == null) return 1;
        if (bTime == null) return -1;
        return bTime.compareTo(aTime);
      });
      return result;
    } catch (e) {
      appLogger.d('TraktFriendsActivityProvider: activityFor failed', error: e);
      return const [];
    } finally {
      client.dispose();
    }
  }
}
