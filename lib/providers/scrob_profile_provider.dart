import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/scrob/scrob_friend_profile.dart';
import '../models/scrob/scrob_profile.dart';
import '../models/scrob/scrob_profile_stats.dart';
import '../services/scrob/scrob_capabilities.dart';
import '../services/scrob/scrob_client.dart';
import '../services/settings_service.dart';
import '../utils/app_logger.dart';

/// Cached (profile, stats) pair for one scrob user id.
class ScrobProfileEntry {
  final ScrobProfile? profile;
  final ScrobProfileStats? stats;
  final DateTime cachedAt;

  const ScrobProfileEntry({this.profile, this.stats, required this.cachedAt});
}

/// Everything the Social page draws from: this account's own profile, the
/// accounts it follows, and each one's profile (null for a private one).
/// The followed accounts come from scrob's full following list (up to 24
/// are loaded); an older scrob only offers an 8-person preview.
class SocialSnapshot {
  final ScrobProfile? own;
  final List<ScrobFriendProfile> friends;
  final Map<int, ScrobProfile?> profiles;

  const SocialSnapshot({this.own, this.friends = const [], this.profiles = const {}});
}

/// Backs the Friends section (`DiscoverySection.friends`) and [ProfileScreen]
/// (BACKLOG-X2) — a Plex-style bio/stats/activity page, per-user, sourced
/// from scrob's `GET /profile/{id}` + `GET /profile/{id}/stats`.
///
/// Same shape as [ScrobRatingsProvider] (plain `SettingsService` read for
/// auth, no dependency on any other provider) but caches per-user-id rather
/// than a single following-list, since every screen here is "one user's full
/// profile," not a per-title lookup across many followed accounts.
///
/// [profileId] (BACKLOG-Z2) is the active profile at construction time —
/// this provider is recreated fresh on every profile switch (registered
/// inside `ProfileSessionScreen`'s own `KeyedSubtree`, which remounts its
/// whole provider tree on switch), so a constructor-time value is enough;
/// no live rebind hook is needed the way `SeerrProvider`/`TraktAccountProvider`
/// have one for their own async hydration. Null (no active profile) falls
/// back to the old global scrob prefs, same convention every other
/// `*ForProfile` consumer in the app uses.
class ScrobProfileProvider extends ChangeNotifier {
  static const _cacheTtl = Duration(minutes: 15);

  /// Most followed accounts the Social page loads a profile for.
  static const _maxSocialFriends = 24;

  ScrobProfileProvider({String? profileId, ScrobCapabilities? capabilities})
    : _profileId = profileId,
      _capabilities = capabilities ?? ScrobCapabilities.instance {
    _capabilities.addListener(notifyListeners);
  }

  @override
  void dispose() {
    _capabilities.removeListener(notifyListeners);
    super.dispose();
  }

  /// What this Scrob lacks (see [ScrobCapabilities]), handed to every client this builds; a change
  /// rebuilds whoever watches this provider.
  final ScrobCapabilities _capabilities;

  final String? _profileId;
  final Map<int, ScrobProfileEntry> _cache = {};
  int? _ownUserId;

  bool get isAvailable => _baseUrl.isNotEmpty && _apiKey.isNotEmpty;

  String get _baseUrl => _profileId == null
      ? SettingsService.instance.read(SettingsService.scrobBaseUrl)
      : SettingsService.instance.read(SettingsService.scrobBaseUrlForProfile(_profileId));
  String get _apiKey => _profileId == null
      ? SettingsService.instance.read(SettingsService.scrobApiKey)
      : SettingsService.instance.read(SettingsService.scrobApiKeyForProfile(_profileId));
  String get _username => _profileId == null
      ? SettingsService.instance.read(SettingsService.scrobUsername)
      : SettingsService.instance.read(SettingsService.scrobUsernameForProfile(_profileId));

  ScrobClient _buildClient() =>
      ScrobClient(baseUrl: _baseUrl, apiKey: _apiKey, username: _username, capabilities: _capabilities);

  bool _isFresh(int userId) {
    final entry = _cache[userId];
    return entry != null && DateTime.now().difference(entry.cachedAt) < _cacheTtl;
  }

  /// Clears every cached entry — call after the scrob base URL/API key
  /// changes, same reasoning as `ScrobRatingsProvider.onToggleChanged`.
  void onToggleChanged() {
    _cache.clear();
    _ownUserId = null;
    notifyListeners();
  }

  /// This account's own resolved scrob user id, cached for the provider's
  /// lifetime (unlike per-profile entries, this practically never changes
  /// once resolved). Null when unavailable or unresolvable.
  Future<int?> resolveOwnUserId() async {
    if (!isAvailable) return null;
    if (_ownUserId != null) return _ownUserId;
    final client = _buildClient();
    try {
      _ownUserId = await client.resolveOwnUserId();
      return _ownUserId;
    } catch (e) {
      appLogger.d('ScrobProfileProvider: resolveOwnUserId failed', error: e);
      return null;
    } finally {
      client.dispose();
    }
  }

  /// The last-loaded profile/stats for [userId], if any — for a widget to
  /// paint immediately from while [profileFor] is in flight (same pattern
  /// a cast member's landing page uses for its header).
  ScrobProfileEntry? cached(int userId) => _cache[userId];

  /// Loads (or returns cached) profile + stats for [userId], fetched
  /// together since [ProfileScreen] always needs both. A failed/private
  /// profile still caches an entry with null fields, so a repeat visit
  /// within the TTL doesn't re-hit a 403 every time.
  Future<ScrobProfileEntry> profileFor(int userId, {bool force = false}) async {
    if (!isAvailable) return ScrobProfileEntry(cachedAt: DateTime.now());
    if (!force && _isFresh(userId)) return _cache[userId]!;

    final client = _buildClient();
    try {
      final results = await Future.wait([client.getProfile(userId), client.getProfileStats(userId)]);
      final entry = ScrobProfileEntry(
        profile: results[0] as ScrobProfile?,
        stats: results[1] as ScrobProfileStats?,
        cachedAt: DateTime.now(),
      );
      _cache[userId] = entry;
      notifyListeners();
      return entry;
    } catch (e) {
      appLogger.d('ScrobProfileProvider: profileFor($userId) failed', error: e);
      final entry = ScrobProfileEntry(cachedAt: DateTime.now());
      _cache[userId] = entry;
      return entry;
    } finally {
      client.dispose();
    }
  }

  /// The Social page's data (Feature 55): this account's profile, who it
  /// follows, and each followed profile, fetched a few at a time through the
  /// same 15-minute cache [profileFor] uses. [force] refetches everything.
  Future<SocialSnapshot> socialSnapshot({bool force = false}) async {
    if (!isAvailable) return const SocialSnapshot();
    final ownId = await resolveOwnUserId();
    if (ownId == null) return const SocialSnapshot();
    final own = (await profileFor(ownId, force: force)).profile;
    var friends = own?.following ?? const <ScrobFriendProfile>[];
    // The profile's own list is an 8-person preview; the full list lifts that.
    final client = _buildClient();
    try {
      final full = await client.getFollowingProfiles();
      if (full.isNotEmpty) friends = full.take(_maxSocialFriends).toList();
    } catch (e) {
      appLogger.d('ScrobProfileProvider: following list failed, using the preview', error: e);
    } finally {
      client.dispose();
    }

    final profiles = <int, ScrobProfile?>{};
    for (var i = 0; i < friends.length; i += 4) {
      final batch = friends.skip(i).take(4).toList();
      final entries = await Future.wait(batch.map((f) => profileFor(f.id, force: force)));
      for (var j = 0; j < batch.length; j++) {
        profiles[batch[j].id] = entries[j].profile;
      }
    }
    return SocialSnapshot(own: own, friends: friends, profiles: profiles);
  }
}
