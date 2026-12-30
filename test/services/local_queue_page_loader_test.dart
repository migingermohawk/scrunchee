import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/library_query.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/paged_media_list_state.dart';
import 'package:scrunchee/services/local_queue_page_loader.dart';
import 'package:scrunchee/utils/media_server_http_client.dart';

MediaItem _ep(String id) => MediaItem(id: id, backend: MediaBackend.jellyfin, kind: MediaKind.episode);

/// Fixed source list, paged in [pageSize]-sized chunks — mirrors the real
/// client methods' offset/limit/totalCount contract.
Future<LibraryPage<MediaItem>> Function(int, int, AbortController?) _source(List<MediaItem> all) {
  return (start, size, abort) async {
    if (start >= all.length) return LibraryPage<MediaItem>(items: const [], totalCount: all.length, offset: start);
    final end = (start + size).clamp(0, all.length);
    return LibraryPage<MediaItem>(items: all.sublist(start, end), totalCount: all.length, offset: start);
  };
}

void main() {
  group('LocalQueuePageLoader', () {
    test('loadFirst with no startItem returns just page 0', () async {
      final all = List.generate(25, (i) => _ep('e$i'));
      final loader = LocalQueuePageLoader(pageSize: 10, fetchPage: _source(all));

      final result = await loader.loadFirst();

      expect(result.itemsFetchedSoFar.map((m) => m.id).toList(), List.generate(10, (i) => 'e$i'));
      expect(result.startIndex, 0);
      expect(result.totalCount, 25);
      expect(result.exhaustedWithoutMatch, isFalse);
    });

    test('loadFirst with startItem on page 0 stops after page 0', () async {
      final all = List.generate(25, (i) => _ep('e$i'));
      var fetchCount = 0;
      final loader = LocalQueuePageLoader(
        pageSize: 10,
        fetchPage: (start, size, abort) {
          fetchCount++;
          return _source(all)(start, size, abort);
        },
      );

      final result = await loader.loadFirst(startItem: _ep('e5'));

      expect(result.startIndex, 5);
      expect(result.itemsFetchedSoFar, hasLength(10));
      expect(fetchCount, 1);
      expect(result.exhaustedWithoutMatch, isFalse);
    });

    test('loadFirst with startItem beyond page 0 keeps paging until found', () async {
      final all = List.generate(25, (i) => _ep('e$i'));
      final loader = LocalQueuePageLoader(pageSize: 10, fetchPage: _source(all));

      final result = await loader.loadFirst(startItem: _ep('e17'));

      // 3 pages needed to reach index 17 (0-9, 10-19, done).
      expect(result.itemsFetchedSoFar, hasLength(20));
      expect(result.startIndex, 17);
      expect(result.exhaustedWithoutMatch, isFalse);
    });

    test('loadFirst with startItem never found exhausts and falls back to index 0', () async {
      final all = List.generate(15, (i) => _ep('e$i'));
      final loader = LocalQueuePageLoader(pageSize: 10, fetchPage: _source(all));

      final result = await loader.loadFirst(startItem: _ep('not-in-list'));

      expect(result.itemsFetchedSoFar, hasLength(15));
      expect(result.startIndex, 0);
      expect(result.exhaustedWithoutMatch, isTrue);
    });

    test('continueInBackground fetches remaining pages and reports running totals', () async {
      final all = List.generate(25, (i) => _ep('e$i'));
      final loader = LocalQueuePageLoader(pageSize: 10, fetchPage: _source(all));
      final first = await loader.loadFirst();

      final pages = <List<String>>[];
      var doneCalled = false;
      await loader.continueInBackground(
        initial: const PagedMediaListState<MediaItem>().completeInitialLoad(first.itemsFetchedSoFar, first.totalCount),
        onPage: (items, total) {
          pages.add(items.map((m) => m.id).toList());
          expect(total, 25);
        },
        onDone: () => doneCalled = true,
      );

      expect(pages, [List.generate(10, (i) => 'e${i + 10}'), List.generate(5, (i) => 'e${i + 20}')]);
      expect(doneCalled, isTrue);
    });

    test('continueInBackground calls onDone even when the source throws', () async {
      final loader = LocalQueuePageLoader(
        pageSize: 10,
        fetchPage: (start, size, abort) async => throw Exception('network error'),
      );

      var doneCalled = false;
      await loader.continueInBackground(
        initial: const PagedMediaListState<MediaItem>().completeInitialLoad(const [], 30),
        onPage: (_, _) => fail('onPage should not be called when the fetch throws'),
        onDone: () => doneCalled = true,
      );

      expect(doneCalled, isTrue);
    });

    test('cancel() stops continueInBackground from issuing further fetches', () async {
      final all = List.generate(25, (i) => _ep('e$i'));
      var fetchCount = 0;
      final loader = LocalQueuePageLoader(
        pageSize: 10,
        fetchPage: (start, size, abort) {
          fetchCount++;
          return _source(all)(start, size, abort);
        },
      );
      final first = await loader.loadFirst();
      fetchCount = 0;
      loader.cancel();

      await loader.continueInBackground(
        initial: const PagedMediaListState<MediaItem>().completeInitialLoad(first.itemsFetchedSoFar, first.totalCount),
        onPage: (_, _) => fail('onPage should not run after cancel()'),
        onDone: () {},
      );

      expect(fetchCount, 0);
    });
  });
}
