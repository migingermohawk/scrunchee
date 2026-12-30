import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/discover_grid_query.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/media_sort.dart';

/// Feature 49 / BACKLOG-AA22: a Discovery View All grid's Filters and Sort,
/// applied to its landing-row query (server side) or to a cast member's
/// credits (on the device).
void main() {
  const movieRow = DiscoverGridQuery(kind: DiscoverMediaKind.movie, genre: 27, maxCertification: '15');
  const tvRow = DiscoverGridQuery(kind: DiscoverMediaKind.tv, network: 213);
  const rating = MediaSort(key: DiscoverGridSorts.rating, title: 'Rating');
  const releaseDate = MediaSort(key: DiscoverGridSorts.releaseDate, title: 'Release date');
  const popularity = MediaSort(key: DiscoverGridSorts.popularity, title: 'Popularity');

  test('no choices keeps the row query as it is', () {
    final q = movieRow.applying();
    expect(q.sortBy, 'popularity.desc');
    expect(q.genre, 27);
    expect(q.maxCertification, '15');
    expect(q.releasedFrom, isNull);
    expect(q.releasedTo, isNull);
  });

  test('sorts map to Seerr sortBy per kind and direction', () {
    expect(movieRow.applying(sort: popularity, descending: false).sortBy, 'popularity.asc');
    expect(movieRow.applying(sort: rating).sortBy, 'vote_average.desc');
    expect(movieRow.applying(sort: releaseDate).sortBy, 'primary_release_date.desc');
    expect(tvRow.applying(sort: releaseDate, descending: false).sortBy, 'first_air_date.asc');
  });

  test('rating sort gets a vote floor; release-date sort stops at today', () {
    expect(movieRow.applying(sort: rating).voteCountGte, DiscoverGridSorts.ratingMinVotes);
    final today = DateTime.now();
    final to = movieRow.applying(sort: releaseDate).releasedTo!;
    expect((to.year, to.month, to.day), (today.year, today.month, today.day));
  });

  test("a decade narrows the row's own window, never widens it", () {
    final q = movieRow.applying(filters: {DiscoverGridFilters.decade: '1980'});
    expect(q.releasedFrom, DateTime(1980));
    expect(q.releasedTo, DateTime(1989, 12, 31));

    final comingSoon = DiscoverGridQuery(
      kind: DiscoverMediaKind.movie,
      releasedFrom: DateTime(2026, 10, 18),
      releasedTo: DateTime(2027, 10, 17),
    ).applying(filters: {DiscoverGridFilters.decade: '2020'});
    expect(comingSoon.releasedFrom, DateTime(2026, 10, 18));
    expect(comingSoon.releasedTo, DateTime(2027, 10, 17));

    final older = movieRow.applying(filters: {DiscoverGridFilters.decade: DiscoverGridFilters.older});
    expect(older.releasedFrom, isNull);
    expect(older.releasedTo, DateTime(1979, 12, 31));
  });

  test('runtime is a film length for movies and an episode length for TV', () {
    final movie = movieRow.applying(filters: {DiscoverGridFilters.runtime: 'short'});
    expect((movie.runtimeGte, movie.runtimeLte), (null, 89));
    final tv = tvRow.applying(filters: {DiscoverGridFilters.runtime: 'long'});
    expect((tv.runtimeGte, tv.runtimeLte), (61, null));
  });

  test('a minimum rating sets voteAverageGte with a vote floor', () {
    final q = movieRow.applying(filters: {DiscoverGridFilters.score: '7'});
    expect(q.voteAverageGte, 7);
    expect(q.voteCountGte, DiscoverGridFilters.scoreMinVotes);
  });

  test('an age rating replaces the cap, and the picker never offers more than the cap', () {
    expect(movieRow.applying(filters: {DiscoverGridFilters.ageRating: 'PG'}).maxCertification, 'PG');

    final capped = DiscoverGridFilters.values(DiscoverGridFilters.ageRating, DiscoverMediaKind.movie, capRank: 2);
    expect(capped.map((v) => v.key), ['U', 'PG', '12A']);
    final tv = DiscoverGridFilters.values(DiscoverGridFilters.ageRating, DiscoverMediaKind.tv);
    expect(tv.map((v) => v.key), ['U', 'PG', '12', '15', '18']);
  });

  test('a cast list sorts and filters on the device, ties keep their order', () {
    DiscoverMediaItem item(int id, int year, double score) => DiscoverMediaItem(
      tmdbId: id,
      title: '$id',
      mediaType: DiscoverMediaKind.movie,
      releaseDate: DateTime(year),
      voteAverage: score,
    );
    final credits = [item(1, 1994, 7.2), item(2, 2013, 7.7), item(3, 1985, 5.0), item(4, 2009, 7.7)];

    List<int> ids(List<DiscoverMediaItem> items) => [for (final i in items) i.tmdbId];

    expect(ids(DiscoverGridFilters.applyLocally(credits)), [1, 2, 3, 4]);
    expect(ids(DiscoverGridFilters.applyLocally(credits, sort: releaseDate)), [2, 4, 1, 3]);
    expect(ids(DiscoverGridFilters.applyLocally(credits, sort: releaseDate, descending: false)), [3, 1, 4, 2]);
    expect(ids(DiscoverGridFilters.applyLocally(credits, sort: rating)), [2, 4, 1, 3]);
    expect(ids(DiscoverGridFilters.applyLocally(credits, filters: {DiscoverGridFilters.decade: '2000'})), [4]);
    expect(ids(DiscoverGridFilters.applyLocally(credits, filters: {DiscoverGridFilters.score: '7'})), [1, 2, 4]);
  });
}
