import '../../media/discover_media_item.dart';
import 'phrase_query.dart';

/// What a phrase search found in Discover (Feature 47 / BACKLOG-AA30),
/// already split the way Search shows it: titles Seerr reports as in the
/// library, and the rest to request. Movies and TV interleaved, each in
/// TMDB's own order (popularity, or rating for "recommend …").
class ThemeSearchResult {
  final PhraseQuery query;
  final List<DiscoverMediaItem> inLibrary;
  final List<DiscoverMediaItem> toRequest;

  const ThemeSearchResult({required this.query, required this.inLibrary, required this.toRequest});

  static ThemeSearchResult empty(PhraseQuery query) =>
      ThemeSearchResult(query: query, inLibrary: const [], toRequest: const []);

  bool get isEmpty => inLibrary.isEmpty && toRequest.isEmpty;

  /// Splits per-kind result lists (each in TMDB order) into the two groups.
  /// Seerr's own `mediaInfo.status` says what's in the library — the
  /// server's Jellyfin has no theme tags or collections to match
  /// (checked live 2026-10-15), so this is the reliable source.
  factory ThemeSearchResult.split(PhraseQuery query, List<List<DiscoverMediaItem>> perKind) {
    final seen = <(DiscoverMediaKind, int)>{};
    final merged = <DiscoverMediaItem>[
      for (final item in interleave(perKind))
        if (seen.add((item.mediaType, item.tmdbId))) item,
    ];
    return ThemeSearchResult(
      query: query,
      inLibrary: merged.where(isInLibrary).toList(),
      toRequest: merged.where((i) => !isInLibrary(i)).toList(),
    );
  }

  static bool isInLibrary(DiscoverMediaItem item) =>
      item.requestStatus == RequestStatus.available || item.requestStatus == RequestStatus.partiallyAvailable;

  /// Round-robin across [lists], keeping each list's own order — so a
  /// both-kinds phrase shows its top movie and top show side by side.
  static List<T> interleave<T>(List<List<T>> lists) {
    final out = <T>[];
    final longest = lists.fold<int>(0, (m, l) => l.length > m ? l.length : m);
    for (var i = 0; i < longest; i++) {
      for (final list in lists) {
        if (i < list.length) out.add(list[i]);
      }
    }
    return out;
  }
}
