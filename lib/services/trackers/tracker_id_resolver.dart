import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../media/media_server_client.dart';
import '../../utils/external_ids.dart';

/// The ids a tracker call needs: the backend's external IDs (tvdb/imdb/tmdb).
class TrackerIds {
  final ExternalIds external;

  const TrackerIds({required this.external});
}

/// Resolved IDs for manually rating a media item on external trackers.
///
/// For TV items, [ids.external] is the show-level ID set. Trakt can then rate
/// the show/season/episode through nested season/episode numbers, while Simkl
/// rates the show entry itself.
class TrackerRatingContext {
  final TrackerIds ids;
  final MediaKind kind;
  final int? season;
  final int? episodeNumber;

  const TrackerRatingContext({required this.ids, required this.kind, this.season, this.episodeNumber});

  bool get isMovie => kind == MediaKind.movie;
}

/// Resolves item ids → tracker external IDs. Episodes, seasons and shows
/// resolve against the show's GUIDs.
class TrackerIdResolver {
  final MediaServerClient _client;

  /// Null entries mean "the server had no IDs" — cached so scrubbing on an
  /// un-matched item doesn't re-hit the server every position update.
  final Map<String, TrackerIds?> _cache = {};
  final Map<String, Future<ExternalIds>> _externalIdLoads = {};

  TrackerIdResolver(MediaServerClient client) : _client = client;

  /// Fetch external IDs for an item via the neutral
  /// [MediaServerClient.fetchExternalIds] surface — Plex hits
  /// `/library/metadata/{id}?includeGuids=1`, Jellyfin reads the inline
  /// `ProviderIds` map.
  Future<ExternalIds> _fetchExternalIds(String itemId) {
    final existing = _externalIdLoads[itemId];
    if (existing != null) return existing;
    late final Future<ExternalIds> loading;
    loading = _client.fetchExternalIds(itemId).catchError((Object e) {
      if (identical(_externalIdLoads[itemId], loading)) {
        final _ = _externalIdLoads.remove(itemId);
      }
      throw e;
    });
    _externalIdLoads[itemId] = loading;
    return loading;
  }

  /// Hands over ids the caller already has for [itemId] (a title page's own,
  /// SP-08), so resolving it needs no fetch.
  void prime(String itemId, Future<ExternalIds> ids) => _externalIdLoads.putIfAbsent(itemId, () => ids);

  /// Resolve IDs for a movie.
  Future<TrackerIds?> resolveForMovie(String itemId) async {
    if (_cache.containsKey(itemId)) return _cache[itemId];

    final external = await _fetchExternalIds(itemId);
    final ids = _build(external);
    _cache[itemId] = ids;
    return ids;
  }

  /// Resolve IDs for an episode: the *show's* external IDs (via
  /// `grandparentId`).
  Future<TrackerIds?> resolveShowForEpisode(MediaItem episode) async {
    final showId = episode.grandparentId;
    if (showId == null || showId.isEmpty) return null;

    if (_cache.containsKey(showId)) return _cache[showId];
    final external = await _fetchExternalIds(showId);
    final ids = _build(external);
    _cache[showId] = ids;
    return ids;
  }

  /// Resolve IDs for manual tracker ratings. Ratings can be attached to a
  /// movie, show, season, or episode from the detail screen/context menu.
  Future<TrackerRatingContext?> resolveForRating(MediaItem item) async {
    switch (item.kind) {
      case MediaKind.movie:
        final ids = await resolveForMovie(item.id);
        return ids == null ? null : TrackerRatingContext(ids: ids, kind: MediaKind.movie);
      case MediaKind.show:
        final ids = await _resolveShowForRating(item.id);
        return ids == null ? null : TrackerRatingContext(ids: ids, kind: MediaKind.show);
      case MediaKind.season:
        final showId = item.parentId;
        final season = item.index ?? item.parentIndex;
        if (showId == null || showId.isEmpty || season == null) return null;
        final ids = await _resolveShowForRating(showId, season: season);
        return ids == null ? null : TrackerRatingContext(ids: ids, kind: MediaKind.season, season: season);
      case MediaKind.episode:
        final season = item.parentIndex;
        final number = item.index;
        if (season == null || number == null) return null;
        final ids = await resolveShowForEpisode(item);
        return ids == null
            ? null
            : TrackerRatingContext(ids: ids, kind: MediaKind.episode, season: season, episodeNumber: number);
      default:
        return null;
    }
  }

  Future<TrackerIds?> _resolveShowForRating(String showId, {int? season}) async {
    if (showId.isEmpty) return null;
    final cacheKey = season != null ? '$showId#rating-s$season' : '$showId#rating';
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey];

    final external = await _fetchExternalIds(showId);
    final ids = _build(external);
    _cache[cacheKey] = ids;
    return ids;
  }

  void clearCache() {
    _cache.clear();
    _externalIdLoads.clear();
  }

  TrackerIds? _build(ExternalIds external) => external.hasAny ? TrackerIds(external: external) : null;
}
