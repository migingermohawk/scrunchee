import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/scrob/scrob_friend_profile.dart';
import '../models/scrob/scrob_rating.dart';
import '../models/scrob/scrob_watcher.dart';
import '../services/scrob/scrob_capabilities.dart';
import '../services/scrob/scrob_client.dart';
import '../services/settings_service.dart';
import '../utils/app_logger.dart';
import '../utils/future_extensions.dart';

/// One followed friend's rating for a title (BACKLOG-U6).
class ScrobFriendRating {
  final ScrobFriendProfile profile;
  final ScrobRating rating;

  const ScrobFriendRating({required this.profile, required this.rating});
}

/// A title's own-plus-friends scrob ratings (BACKLOG-U6). [own] is this
/// account's own rating for the title, if any; [friends] is every followed
/// account that has one, highest-rated first.
class ScrobRatingsForTitle {
  final ScrobRating? own;
  final List<ScrobFriendRating> friends;

  const ScrobRatingsForTitle({this.own, this.friends = const []});

  bool get isEmpty => own == null && friends.isEmpty;
}

/// Per-title "my rating + which of my followed accounts rated this on
/// scrob" (BACKLOG-U6) — a separate, additive row alongside the existing
/// Trakt-based Friends Activity (`BACKLOG-U3`), not a replacement, per the
/// user's own explicit direction (2026-09-09): "add alongside," Trakt's row
/// stays untouched.
///
/// Structurally much lighter than `TraktFriendsActivityProvider`: Trakt has
/// no per-title lookup, so that provider bulk-fetches each friend's *entire*
/// watched/ratings history into an in-memory cache. scrob now has a real
/// single-item lookup (`GET /profile/{user_id}/rating`, added by this same
/// backlog item's server-side half) — so this provider only ever caches the
/// lightweight "who do I follow" preview list (up to 8 people, same scrob
/// limitation `getFollowingProfiles` already documents) and this account's
/// own resolved id, then does one bounded-concurrency lookup per followed
/// account per title, on demand. No bulk per-friend history fetch, no risk
/// of that scaling badly with a large watched history.
///
/// Doesn't depend on any other provider — scrob's own auth is a plain
/// `SettingsService` read (base URL/API key/username), not a separate
/// account-connection `ChangeNotifier` the way Trakt has.
///
/// [profileId] (BACKLOG-Z2) — see [ScrobProfileProvider]'s own doc comment
/// for why a constructor-time value is enough here, no live rebind hook.
class ScrobRatingsProvider extends ChangeNotifier {
  static const _cacheTtl = Duration(hours: 24);
  static const _concurrency = 4;

  ScrobRatingsProvider({String? profileId, ScrobCapabilities? capabilities})
    : _profileId = profileId,
      _capabilities = capabilities ?? ScrobCapabilities.instance;

  /// A stock Scrob has no rating lookup and no "watched by" route; once the app has seen that, those
  /// lookups are skipped and the rows they feed stay empty.
  final ScrobCapabilities _capabilities;

  final String? _profileId;
  List<ScrobFriendProfile>? _friends;
  int? _ownUserId;
  DateTime? _cachedAt;
  Future<void>? _loadFuture;

  // Username used to be required here too - dropped 2026-09-10 (user
  // pushback: "I thought the whole point of updating the scrob endpoint
  // was so the username would not be required"). ScrobClient.resolveOwnUserId
  // now tries GET /auth/me first (works with just the API key, on this
  // fork), only falling back to the username-based lookup for an unforked/
  // older scrob instance - so requiring a username here unconditionally
  // would block exactly the setup this was meant to simplify. A missing
  // own-id (neither path resolves) already degrades gracefully everywhere
  // that reads it (ratingsFor/ownRatingFor both treat a null id as "no own
  // rating," not an error), so nothing new needs to tolerate this.
  String get _baseUrl => _profileId == null
      ? SettingsService.instance.read(SettingsService.scrobBaseUrl)
      : SettingsService.instance.read(SettingsService.scrobBaseUrlForProfile(_profileId));
  String get _apiKey => _profileId == null
      ? SettingsService.instance.read(SettingsService.scrobApiKey)
      : SettingsService.instance.read(SettingsService.scrobApiKeyForProfile(_profileId));
  String get _username => _profileId == null
      ? SettingsService.instance.read(SettingsService.scrobUsername)
      : SettingsService.instance.read(SettingsService.scrobUsernameForProfile(_profileId));

  // BACKLOG-Y37 follow-up (2026-10-04, real-device report on mobile + TV):
  // was always reading the global, profile-less `showScrobFriendsRatings`
  // pref — unlike `_baseUrl`/`_apiKey`/`_username` right above, which
  // already branch on `_profileId`. `CommentsSettingsScreen` writes the
  // profile-scoped variant once a real profile is active, and this
  // provider is always constructed with a real `profileId`
  // (`profile_session_screen.dart`), so toggling it on in Settings never
  // actually reached this check. Same bug, same fix, as `CommentsProvider`.
  bool get isAvailable =>
      isConnected &&
      SettingsService.instance.read(
        _profileId == null
            ? SettingsService.showScrobFriendsRatings
            : SettingsService.showScrobFriendsRatingsForProfile(_profileId),
      );

  bool get isLoading => _loadFuture != null;

  bool get _isCacheFresh => _friends != null && _cachedAt != null && DateTime.now().difference(_cachedAt!) < _cacheTtl;

  /// Call after the scrob base URL/API key/username/toggle changes — none
  /// of those live on a `ChangeNotifier` this provider depends on. Clears
  /// the cached following-list/own-id too, not just a bare notify — a
  /// credential edit while already "available" would otherwise keep
  /// serving the previous account's cached data until the 24h TTL expires.
  void onToggleChanged() {
    _friends = null;
    _ownUserId = null;
    _cachedAt = null;
    notifyListeners();
  }

  /// Followed accounts that watched this title, newest first — the "Watched
  /// by" avatars (Feature 46, BACKLOG-AA23). Same gate as the friends'
  /// ratings row (scrob set up + its toggle on); empty, never an error, when
  /// unavailable or on an older scrob without the route.
  Future<List<ScrobWatcher>> watchersFor({required int tmdbId, required bool isShow}) async {
    if (!isAvailable || !_capabilities.isSupported(_baseUrl, ScrobFeature.watchers)) return const [];
    final client = _buildClient();
    try {
      return await client.getWatchers(tmdbId: tmdbId, isShow: isShow);
    } catch (e, st) {
      appLogger.w('ScrobRatingsProvider: watchers lookup failed', error: e, stackTrace: st);
      return const [];
    } finally {
      client.dispose();
    }
  }

  /// Scrob is set up for this profile, so you can rate titles yourself, whether or not friends'
  /// ratings are shown ([isAvailable]); TV feedback 2026-11-07: rating had been hidden with them.
  bool get isConnected => _baseUrl.isNotEmpty && _apiKey.isNotEmpty;

  ScrobClient _buildClient() =>
      ScrobClient(baseUrl: _baseUrl, apiKey: _apiKey, username: _username, capabilities: _capabilities);

  /// This account's own resolved scrob user id, if available — used to
  /// tell whether a given scrob comment is the viewer's own (2026-09-10
  /// user request: "if I click my own comment I would like to be able to
  /// edit it"). Loads on demand like every other read here; null (not an
  /// error) when unavailable or not yet resolved.
  Future<int?> resolveOwnUserId() async {
    if (!isConnected) return null;
    await ensureLoaded();
    return _ownUserId;
  }

  /// Fills the following-list/own-id cache if missing/stale. Safe to call
  /// repeatedly — an in-flight load is shared, not duplicated.
  Future<void> ensureLoaded({bool force = false}) {
    if (!isConnected) return Future.value();
    if (!force && _isCacheFresh) return Future.value();
    return _loadFuture ??= _load().whenComplete(() => _loadFuture = null);
  }

  Future<void> _load() async {
    notifyListeners(); // isLoading flips true
    final client = _buildClient();
    try {
      final results = await Future.wait([client.getFollowingProfiles(), client.resolveOwnUserId()]);
      _friends = results[0] as List<ScrobFriendProfile>;
      _ownUserId = results[1] as int?;
      _cachedAt = DateTime.now();
    } catch (e) {
      appLogger.d('ScrobRatingsProvider: load failed', error: e);
    } finally {
      client.dispose();
      notifyListeners();
    }
  }

  /// Just this account's own rating for [tmdbId] — used to prefill the
  /// rating composer (`ScrobRatingComposerSheet`) without paying for the
  /// friends-list fetch [ratingsFor] also does. Null (not an error) when
  /// unavailable, own id can't be resolved, or there's no existing rating.
  Future<ScrobRating?> ownRatingFor({required int tmdbId, required bool isShow, int? seasonNumber}) async {
    if (!isConnected) return null;
    await ensureLoaded();
    final ownId = _ownUserId;
    if (ownId == null) return null;
    final client = _buildClient();
    try {
      return await client.getUserRating(
        userId: ownId,
        tmdbId: tmdbId,
        mediaType: isShow ? 'series' : 'movie',
        seasonNumber: seasonNumber,
      );
    } catch (e) {
      appLogger.d('ScrobRatingsProvider: ownRatingFor failed', error: e);
      return null;
    } finally {
      client.dispose();
    }
  }

  /// This account's own rating plus every followed account's rating for
  /// [tmdbId], highest-rated friend first. Empty (not an error) when
  /// unavailable, not yet loaded, or nobody has rated it.
  Future<ScrobRatingsForTitle> ratingsFor({required int tmdbId, required bool isShow, int? seasonNumber}) async {
    if (!isAvailable || !_capabilities.isSupported(_baseUrl, ScrobFeature.friendRatings)) {
      return const ScrobRatingsForTitle();
    }
    await ensureLoaded();
    final friends = _friends;
    if (friends == null) return const ScrobRatingsForTitle();

    final client = _buildClient();
    try {
      final mediaType = isShow ? 'series' : 'movie';
      final ownId = _ownUserId;
      final own = ownId == null
          ? null
          : await client.getUserRating(userId: ownId, tmdbId: tmdbId, mediaType: mediaType, seasonNumber: seasonNumber);

      final results = await collectInBatches(
        friends.toList(),
        concurrency: _concurrency,
        lookup: (friend) async {
          final rating = await client.getUserRating(
            userId: friend.id,
            tmdbId: tmdbId,
            mediaType: mediaType,
            seasonNumber: seasonNumber,
          );
          return rating == null ? null : ScrobFriendRating(profile: friend, rating: rating);
        },
      );
      results.sort((a, b) => b.rating.rating.compareTo(a.rating.rating));
      return ScrobRatingsForTitle(own: own, friends: results);
    } catch (e) {
      appLogger.d('ScrobRatingsProvider: ratingsFor failed', error: e);
      return const ScrobRatingsForTitle();
    } finally {
      client.dispose();
    }
  }

  /// Submits this account's own rating (+ optional review, one combined
  /// action — see `ScrobClient.submitRating`'s own doc for why scrob
  /// supports this natively, unlike Trakt).
  Future<ScrobRating> submitRating({
    required int tmdbId,
    required bool isShow,
    required double rating,
    String? review,
    int? seasonNumber,
  }) async {
    final client = _buildClient();
    try {
      return await client.submitRating(
        tmdbId: tmdbId,
        mediaType: isShow ? 'series' : 'movie',
        rating: rating,
        review: review,
        seasonNumber: seasonNumber,
      );
    } finally {
      client.dispose();
    }
  }
}
