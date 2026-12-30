import '../../media/ids.dart';
import '../../media/media_backend.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../media/media_library.dart';
import '../../media/media_server_client.dart';
import '../../utils/app_logger.dart';
import '../../utils/future_extensions.dart';
import '../../utils/media_server_http_client.dart';
import '../jellyfin_client.dart';

/// The library kind a search result comes from, or null when it gets no name.
MediaKind? _libraryKindOf(MediaItem item) => switch (item.kind) {
  MediaKind.movie => MediaKind.movie,
  MediaKind.show || MediaKind.episode => MediaKind.show,
  _ => null,
};

/// UI-20: which library each of [items] is in, handed to [onNames] as
/// `MediaItem.globalKey` to library title, a library at a time.
///
/// [libraries] are the ones this profile can see. A kind with only one of them
/// gets no names (and costs no request). Jellyfin's search results don't carry
/// their library, so each library is asked the same search for its ids, four at
/// a time; Plex results do carry it. Best effort: a library that fails only
/// leaves its titles without a name. [abort] stops it when the query changes.
///
/// Returns false when something failed or was aborted, so the caller can try
/// those titles again.
Future<bool> findResultLibraries({
  required List<MediaItem> items,
  required List<MediaLibrary> libraries,
  required String query,
  required int limit,
  required MediaServerClient? Function(ServerId serverId) clientFor,
  required AbortController abort,
  required void Function(Map<String, String> names) onNames,
}) async {
  final byKind = {
    for (final kind in const [MediaKind.movie, MediaKind.show]) kind: libraries.where((l) => l.kind == kind).toList(),
  };
  final named = items.where((i) => (byKind[_libraryKindOf(i)]?.length ?? 0) > 1).toList();

  final fromItem = {
    for (final item in named)
      if (item.backend != MediaBackend.jellyfin)
        for (final library in byKind[_libraryKindOf(item)]!)
          if (library.serverId == item.serverId && library.id == item.libraryId) item.globalKey: library.title,
  };
  if (fromItem.isNotEmpty) onNames(fromItem);

  final lookups = <({MediaLibrary library, JellyfinClient client, List<MediaItem> wanted})>[];
  for (final entry in byKind.entries) {
    for (final library in entry.value) {
      final serverId = library.serverId;
      if (serverId == null) continue;
      final client = clientFor(ServerId(serverId));
      if (client is! JellyfinClient) continue;
      final wanted = named.where((i) => i.serverId == serverId && _libraryKindOf(i) == entry.key).toList();
      if (wanted.isNotEmpty) lookups.add((library: library, client: client, wanted: wanted));
    }
  }

  var complete = true;
  await collectInBatches(
    lookups,
    concurrency: 4,
    isCancelled: () => abort.isAborted,
    lookup: (lookup) async {
      try {
        final ids = await lookup.client.searchItemIdsInLibrary(
          query,
          libraryId: lookup.library.id,
          includeItemTypes: lookup.library.kind == MediaKind.movie
              ? 'Movie'
              : lookup.wanted.any((i) => i.kind == MediaKind.episode)
              ? 'Series,Episode'
              : 'Series',
          limit: limit,
          abort: abort,
        );
        if (abort.isAborted) return null;
        final names = {
          for (final item in lookup.wanted)
            if (ids.contains(item.id)) item.globalKey: lookup.library.title,
        };
        if (names.isNotEmpty) onNames(names);
      } catch (e) {
        complete = false;
        if (!abort.isAborted) appLogger.d('Search library names: one library did not answer', error: e);
      }
      return null;
    },
  );
  return complete && !abort.isAborted;
}
