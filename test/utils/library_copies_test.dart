import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/utils/library_copies.dart';

void main() {
  test('a title is found by kind and TMDB id, so a movie and a show with one id stay apart', () {
    final movieCopy = MediaItem(id: 'm', backend: MediaBackend.jellyfin, kind: MediaKind.movie, title: 'M');
    final index = <(bool, int), MediaItem>{(false, 7): movieCopy};

    DiscoverMediaItem item(DiscoverMediaKind kind) =>
        DiscoverMediaItem(tmdbId: 7, title: 'x', mediaType: kind, source: DiscoverSource.scrobProfile);

    expect(index.copyOf(item(DiscoverMediaKind.movie)), same(movieCopy));
    expect(index.copyOf(item(DiscoverMediaKind.tv)), isNull);
  });

  test('no server or no titles means an empty index without a lookup', () async {
    expect(await indexLibraryCopies(null, const []), isEmpty);
  });
}
