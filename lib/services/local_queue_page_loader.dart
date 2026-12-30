import '../media/library_query.dart';
import '../media/media_item.dart';
import '../media/paged_media_list_state.dart';
import '../utils/app_logger.dart';
import '../utils/media_server_http_client.dart';

/// Backend-neutral "fetch page 0 fast, keep filling in the background"
/// helper for local (non-server-tracked) play queues — collections,
/// playlists, and folders on Jellyfin. Deliberately not [State]-bound (unlike
/// `PaginatedItemLoader`, which is `mixin on State<W>`): this runs from
/// [JellyfinSequentialLauncher], a plain class with no widget lifecycle.
class LocalQueuePageLoader {
  LocalQueuePageLoader({required this.fetchPage, this.pageSize = 100});

  final Future<LibraryPage<MediaItem>> Function(int start, int size, AbortController? abort) fetchPage;
  final int pageSize;

  final _abort = AbortController();

  /// Cancel any further background paging (e.g. the queue was replaced).
  void cancel() => _abort.abort();

  /// Fetch page 0. If [startItem] is null, returns immediately with just
  /// that page. If [startItem] is given, keeps fetching subsequent pages
  /// sequentially — accumulating them — until the item is found or the
  /// list is exhausted, matching the pre-existing "fall back to index 0"
  /// semantics, just resolved against true exhaustion instead of scanning
  /// an already-fully-fetched list.
  Future<LocalQueueFirstResult> loadFirst({MediaItem? startItem}) async {
    var state = const PagedMediaListState<MediaItem>().startInitialLoad();
    final firstPage = await fetchPage(0, pageSize, _abort);
    state = state.completeInitialLoad(firstPage.items, firstPage.totalCount);

    if (startItem == null) {
      return LocalQueueFirstResult(
        itemsFetchedSoFar: state.items,
        startIndex: 0,
        totalCount: state.totalCount,
        exhaustedWithoutMatch: false,
      );
    }

    var startIndex = state.items.indexWhere((it) => it.id == startItem.id);
    while (startIndex < 0 && state.items.length < state.totalCount) {
      final page = await fetchPage(state.items.length, pageSize, _abort);
      if (page.items.isEmpty) break;
      state = state.completeLoadMore(expectedOffset: state.items.length, pageItems: page.items, total: page.totalCount);
      startIndex = state.items.indexWhere((it) => it.id == startItem.id);
    }

    final found = startIndex >= 0;
    return LocalQueueFirstResult(
      itemsFetchedSoFar: state.items,
      startIndex: found ? startIndex : 0,
      totalCount: state.totalCount,
      exhaustedWithoutMatch: !found,
    );
  }

  /// Continue fetching from [initial] onward, invoking [onPage] with each
  /// new page's items and running total, until exhausted or cancelled.
  /// Errors are logged by the caller's own try/catch expectations — this
  /// just stops the loop; whatever was fetched already stays valid.
  Future<void> continueInBackground({
    required PagedMediaListState<MediaItem> initial,
    required void Function(List<MediaItem> newItems, int totalCount) onPage,
    required void Function() onDone,
  }) async {
    var state = initial;
    try {
      while (state.hasMore) {
        if (_abort.isAborted) return;
        final page = await fetchPage(state.items.length, pageSize, _abort);
        if (page.items.isEmpty) break;
        state = state.completeLoadMore(
          expectedOffset: state.items.length,
          pageItems: page.items,
          total: page.totalCount,
        );
        onPage(page.items, state.totalCount);
      }
    } catch (e, stack) {
      appLogger.e('LocalQueuePageLoader: background page fetch failed, stopping', error: e, stackTrace: stack);
    } finally {
      onDone();
    }
  }
}

class LocalQueueFirstResult {
  const LocalQueueFirstResult({
    required this.itemsFetchedSoFar,
    required this.startIndex,
    required this.totalCount,
    required this.exhaustedWithoutMatch,
  });

  /// Everything fetched while locating the start item (or just page 0, if
  /// no start item was requested).
  final List<MediaItem> itemsFetchedSoFar;

  /// Index into [itemsFetchedSoFar], or 0 if no start item was requested or
  /// it was never found.
  final int startIndex;

  final int totalCount;

  /// True only when a start item was given and exhaustively not found.
  final bool exhaustedWithoutMatch;
}
