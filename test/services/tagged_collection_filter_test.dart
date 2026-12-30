import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/services/tagged_collection_filter.dart';

MediaItem _collection(String id, {List<String>? labels}) =>
    MediaItem(id: id, backend: MediaBackend.jellyfin, kind: MediaKind.collection, title: id, labels: labels);

void main() {
  group('TaggedCollectionFilter.filterForContext', () {
    test('excludes a collection with no matching context tag', () {
      final result = TaggedCollectionFilter.filterForContext(
        [
          _collection('a', labels: ['lib-movies']),
        ],
        context: TaggedCollectionContext.home,
        currentUserName: 'sarah',
      );
      expect(result, isEmpty);
    });

    test('includes an untagged-by-user collection that matches the context tag', () {
      final result = TaggedCollectionFilter.filterForContext(
        [
          _collection('a', labels: ['home']),
        ],
        context: TaggedCollectionContext.home,
        currentUserName: 'sarah',
      );
      expect(result.map((i) => i.id), ['a']);
    });

    test('context tag match is case-insensitive', () {
      final result = TaggedCollectionFilter.filterForContext(
        [
          _collection('a', labels: ['HOME']),
        ],
        context: TaggedCollectionContext.home,
        currentUserName: 'sarah',
      );
      expect(result.map((i) => i.id), ['a']);
    });

    test('includes a collection restricted to the current user (case-insensitive)', () {
      final result = TaggedCollectionFilter.filterForContext(
        [
          _collection('a', labels: ['home', 'Sarah']),
        ],
        context: TaggedCollectionContext.home,
        currentUserName: 'sarah',
      );
      expect(result.map((i) => i.id), ['a']);
    });

    test('excludes a collection restricted to a different user', () {
      final result = TaggedCollectionFilter.filterForContext(
        [
          _collection('a', labels: ['home', 'bob']),
        ],
        context: TaggedCollectionContext.home,
        currentUserName: 'sarah',
      );
      expect(result, isEmpty);
    });

    test('silently excludes a stale username tag matching nobody, no error', () {
      expect(
        () => TaggedCollectionFilter.filterForContext(
          [
            _collection('a', labels: ['home', 'deleted-user']),
          ],
          context: TaggedCollectionContext.home,
          currentUserName: 'sarah',
        ),
        returnsNormally,
      );
      final result = TaggedCollectionFilter.filterForContext(
        [
          _collection('a', labels: ['home', 'deleted-user']),
        ],
        context: TaggedCollectionContext.home,
        currentUserName: 'sarah',
      );
      expect(result, isEmpty);
    });

    test('a collection can combine multiple context tags, independently evaluated', () {
      final item = _collection('a', labels: ['home', 'lib-movies', 'sarah']);
      expect(
        TaggedCollectionFilter.filterForContext(
          [item],
          context: TaggedCollectionContext.home,
          currentUserName: 'sarah',
        ),
        hasLength(1),
      );
      expect(
        TaggedCollectionFilter.filterForContext(
          [item],
          context: TaggedCollectionContext.libraryMovies,
          currentUserName: 'sarah',
        ),
        hasLength(1),
      );
      expect(
        TaggedCollectionFilter.filterForContext(
          [item],
          context: TaggedCollectionContext.libraryTv,
          currentUserName: 'sarah',
        ),
        isEmpty,
      );
    });

    test('preserves input order (server-side SortName order) rather than re-sorting', () {
      final result = TaggedCollectionFilter.filterForContext(
        [
          _collection('z', labels: ['home']),
          _collection('a', labels: ['home']),
        ],
        context: TaggedCollectionContext.home,
        currentUserName: 'sarah',
      );
      expect(result.map((i) => i.id), ['z', 'a']);
    });

    test('a collection with no labels at all is excluded (no context tag)', () {
      final result = TaggedCollectionFilter.filterForContext(
        [_collection('a', labels: null)],
        context: TaggedCollectionContext.home,
        currentUserName: 'sarah',
      );
      expect(result, isEmpty);
    });

    test('empty input returns empty output', () {
      final result = TaggedCollectionFilter.filterForContext(
        [],
        context: TaggedCollectionContext.home,
        currentUserName: 'sarah',
      );
      expect(result, isEmpty);
    });
  });
}
