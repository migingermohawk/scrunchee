import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/services/search/phrase_query.dart';
import 'package:scrunchee/services/search/theme_search.dart';

DiscoverMediaItem _item(int id, DiscoverMediaKind kind, RequestStatus status) =>
    DiscoverMediaItem(tmdbId: id, title: 't$id', mediaType: kind, requestStatus: status);

void main() {
  final query = PhraseQuery.parse('Halloween movies and shows');

  test('splits by Seerr availability, interleaving movies and shows in TMDB order', () {
    final movies = [
      _item(1, DiscoverMediaKind.movie, RequestStatus.available),
      _item(2, DiscoverMediaKind.movie, RequestStatus.notRequested),
      _item(3, DiscoverMediaKind.movie, RequestStatus.pending),
    ];
    final shows = [
      _item(10, DiscoverMediaKind.tv, RequestStatus.partiallyAvailable),
      _item(11, DiscoverMediaKind.tv, RequestStatus.notRequested),
    ];
    final r = ThemeSearchResult.split(query, [movies, shows]);
    expect(r.inLibrary.map((i) => i.tmdbId), [1, 10]);
    expect(r.toRequest.map((i) => i.tmdbId), [2, 11, 3]);
  });

  test('drops a title repeated across pages', () {
    final movies = [
      _item(1, DiscoverMediaKind.movie, RequestStatus.notRequested),
      _item(1, DiscoverMediaKind.movie, RequestStatus.notRequested),
    ];
    expect(ThemeSearchResult.split(query, [movies]).toRequest, hasLength(1));
  });

  test('a movie and a show sharing a TMDB id are both kept', () {
    final r = ThemeSearchResult.split(query, [
      [_item(5, DiscoverMediaKind.movie, RequestStatus.notRequested)],
      [_item(5, DiscoverMediaKind.tv, RequestStatus.notRequested)],
    ]);
    expect(r.toRequest, hasLength(2));
  });
}
