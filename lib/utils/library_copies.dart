import '../media/discover_media_item.dart';
import '../media/media_item.dart';
import '../media/media_kind.dart';
import '../providers/multi_server_provider.dart';
import '../services/search/library_theme_search.dart';

/// Which of [items] a server has, looked up once when a screen loads so each
/// card already points at the right page: its library copy when there is
/// one, the Discovery page when not (Feature 55, user 2026-10-21). Keyed by
/// (is a show, TMDB id).
typedef LibraryCopyIndex = Map<(bool, int), MediaItem>;

Future<LibraryCopyIndex> indexLibraryCopies(MultiServerProvider? multiServer, List<DiscoverMediaItem> items) async {
  if (multiServer == null || items.isEmpty) return const {};
  final (copies, _) = await resolveLibraryCopies(multiServer, items);
  final index = <(bool, int), MediaItem>{};
  for (final copy in copies) {
    final id = libraryItemTmdbId(copy);
    if (id != null) index[(copy.kind == MediaKind.show, id)] = copy;
  }
  return index;
}

extension LibraryCopyLookup on LibraryCopyIndex {
  MediaItem? copyOf(DiscoverMediaItem item) => this[(item.mediaType == DiscoverMediaKind.tv, item.tmdbId)];
}
