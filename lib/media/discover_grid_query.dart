import '../i18n/strings.g.dart';
import 'discover_media_item.dart';
import 'media_filter.dart';
import 'media_sort.dart';

/// Feature 49 / BACKLOG-AA22: one Seerr `/discover/movies|tv` query behind a
/// Discovery View All grid — a landing-page row's base query, before (or
/// after) the grid's Filters and Sort are applied. Mirrors
/// `SeerrClient.discoverFiltered`'s parameters.
class DiscoverGridQuery {
  final DiscoverMediaKind kind;
  final int? genre;
  final int? studio;
  final int? network;
  final int? watchProvider;
  final String? watchRegion;
  final String sortBy;
  final DateTime? releasedFrom;
  final DateTime? releasedTo;
  final int? voteCountGte;
  final double? voteAverageGte;
  final int? runtimeGte;
  final int? runtimeLte;

  /// UK certification ceiling (`certificationLte`, GB) — the profile's cap,
  /// or a stricter one picked in Filters.
  final String? maxCertification;

  const DiscoverGridQuery({
    required this.kind,
    this.genre,
    this.studio,
    this.network,
    this.watchProvider,
    this.watchRegion,
    this.sortBy = 'popularity.desc',
    this.releasedFrom,
    this.releasedTo,
    this.voteCountGte,
    this.voteAverageGte,
    this.runtimeGte,
    this.runtimeLte,
    this.maxCertification,
  });

  /// This query with the grid's [sort] (null = the row's own order) and
  /// [filters] (keys from [DiscoverGridFilters]) applied. Filters only ever
  /// narrow the row: a decade intersects its release window, an age rating
  /// can't exceed the profile's cap.
  DiscoverGridQuery applying({MediaSort? sort, bool descending = true, Map<String, String> filters = const {}}) {
    var from = releasedFrom;
    var to = releasedTo;
    final decade = DiscoverGridFilters.decadeRange(filters[DiscoverGridFilters.decade]);
    if (decade != null) {
      final (decadeFrom, decadeTo) = decade;
      if (decadeFrom != null && (from == null || decadeFrom.isAfter(from))) from = decadeFrom;
      if (to == null || decadeTo.isBefore(to)) to = decadeTo;
    }

    var votes = voteCountGte;
    int atLeast(int floor) {
      final current = votes;
      return current == null || current < floor ? floor : current;
    }

    final score = double.tryParse(filters[DiscoverGridFilters.score] ?? '');
    if (score != null) votes = atLeast(DiscoverGridFilters.scoreMinVotes);

    var sortBy = this.sortBy;
    if (sort != null) {
      final direction = descending ? 'desc' : 'asc';
      switch (sort.key) {
        case DiscoverGridSorts.popularity:
          sortBy = 'popularity.$direction';
        case DiscoverGridSorts.rating:
          sortBy = 'vote_average.$direction';
          // Without a vote floor a rating sort is led by 1-vote titles.
          votes = atLeast(DiscoverGridSorts.ratingMinVotes);
        case DiscoverGridSorts.releaseDate:
          sortBy = '${kind == DiscoverMediaKind.movie ? 'primary_release_date' : 'first_air_date'}.$direction';
          // Newest first would otherwise open on titles years from release.
          if (to == null) {
            final now = DateTime.now();
            to = DateTime(now.year, now.month, now.day);
          }
      }
    }

    final (runtimeGte, runtimeLte) = DiscoverGridFilters.runtimeRange(kind, filters[DiscoverGridFilters.runtime]);
    final rating = filters[DiscoverGridFilters.ageRating];

    return DiscoverGridQuery(
      kind: kind,
      genre: genre,
      studio: studio,
      network: network,
      watchProvider: watchProvider,
      watchRegion: watchRegion,
      sortBy: sortBy,
      releasedFrom: from,
      releasedTo: to,
      voteCountGte: votes,
      voteAverageGte: score ?? voteAverageGte,
      runtimeGte: runtimeGte ?? this.runtimeGte,
      runtimeLte: runtimeLte ?? this.runtimeLte,
      maxCertification: rating ?? maxCertification,
    );
  }
}

/// The Sort sheet's options for a Discovery grid. Seerr can only sort titles
/// by their original-language title, so there's no title sort.
abstract final class DiscoverGridSorts {
  static const popularity = 'popularity';
  static const rating = 'rating';
  static const releaseDate = 'releaseDate';

  static const ratingMinVotes = 200;

  /// [local]: a cast member's credits, sorted on the device — no popularity
  /// figure there, their list already opens best known first.
  static List<MediaSort> options({bool local = false}) => [
    if (!local) MediaSort(key: popularity, title: t.discoverGrid.sort.popularity, defaultDirection: 'desc'),
    MediaSort(key: rating, title: t.discoverGrid.sort.rating, defaultDirection: 'desc'),
    MediaSort(key: releaseDate, title: t.discoverGrid.sort.releaseDate, defaultDirection: 'desc'),
  ];
}

/// The Filters sheet's options for a Discovery grid, in the shape Library's
/// `FiltersBottomSheet` takes. Selected values are plain keys.
abstract final class DiscoverGridFilters {
  static const decade = 'decade';
  static const ageRating = 'ageRating';
  static const runtime = 'runtime';
  static const score = 'score';

  /// Vote floor once a minimum rating is picked, so it isn't met by a
  /// handful of votes.
  static const scoreMinVotes = 50;

  static const _decades = ['2020', '2010', '2000', '1990', '1980'];
  static const older = 'older';

  /// [local]: only what a list item carries (release year, rating) — a cast
  /// member's credits have no runtime or age rating.
  static List<MediaFilter> filters({bool local = false}) {
    MediaFilter filter(String key, String title) =>
        MediaFilter(filter: key, filterType: 'string', key: key, title: title, type: 'filter');
    return [
      filter(decade, t.discoverGrid.filter.decade),
      if (!local) filter(ageRating, t.discoverGrid.filter.ageRating),
      if (!local) filter(runtime, t.discoverGrid.filter.runtime),
      filter(score, t.discoverGrid.filter.score),
    ];
  }

  /// [filter]'s values for [kind]. Age ratings stop at [capRank] (the
  /// profile's UK cap, see `DiscoveryRestrictions.capRank`).
  static List<MediaFilterValue> values(String filter, DiscoverMediaKind kind, {int? capRank}) {
    MediaFilterValue value(String key, String title) => MediaFilterValue(key: key, title: title);
    switch (filter) {
      case decade:
        return [
          for (final d in _decades) value(d, t.discoverGrid.filter.decadeValue(decade: d)),
          value(older, t.discoverGrid.filter.older),
        ];
      case ageRating:
        final ratings = kind == DiscoverMediaKind.movie
            ? const ['U', 'PG', '12A', '15', '18']
            : const ['U', 'PG', '12', '15', '18'];
        return [
          for (final (rank, rating) in ratings.indexed)
            if (capRank == null || rank <= capRank) value(rating, t.discoverGrid.filter.ratingUpTo(rating: rating)),
        ];
      case runtime:
        final movie = kind == DiscoverMediaKind.movie;
        return [
          value('short', movie ? t.discoverGrid.filter.movieShort : t.discoverGrid.filter.tvShort),
          value('medium', movie ? t.discoverGrid.filter.movieMedium : t.discoverGrid.filter.tvMedium),
          value('long', movie ? t.discoverGrid.filter.movieLong : t.discoverGrid.filter.tvLong),
        ];
      case score:
        return [
          for (final s in const ['6', '7', '8']) value(s, t.discoverGrid.filter.scoreValue(score: s)),
        ];
    }
    return const [];
  }

  /// A decade key's release window: (from, to), from null for [older].
  static (DateTime?, DateTime)? decadeRange(String? key) {
    if (key == null) return null;
    if (key == older) return (null, DateTime(1979, 12, 31));
    final start = int.tryParse(key);
    if (start == null) return null;
    return (DateTime(start), DateTime(start + 9, 12, 31));
  }

  /// A runtime key's bounds in minutes — a film's length, or a TV episode's.
  static (int?, int?) runtimeRange(DiscoverMediaKind kind, String? key) {
    final movie = kind == DiscoverMediaKind.movie;
    return switch (key) {
      'short' => (null, movie ? 89 : 29),
      'medium' => (movie ? 90 : 30, movie ? 120 : 60),
      'long' => (movie ? 121 : 61, null),
      _ => (null, null),
    };
  }

  /// [items] narrowed by [filters] and ordered by [sort] on the device — for
  /// a list with no query behind it (a cast member's credits). Null [sort]
  /// keeps the list's own order.
  static List<DiscoverMediaItem> applyLocally(
    List<DiscoverMediaItem> items, {
    MediaSort? sort,
    bool descending = true,
    Map<String, String> filters = const {},
  }) {
    final range = decadeRange(filters[decade]);
    final minScore = double.tryParse(filters[score] ?? '');
    final kept = items.where((item) {
      if (range != null) {
        final year = item.year ?? item.releaseDate?.year;
        if (year == null) return false;
        final (from, to) = range;
        if (from != null && year < from.year) return false;
        if (year > to.year) return false;
      }
      if (minScore != null && (item.voteAverage ?? 0) < minScore) return false;
      return true;
    }).toList();
    if (sort == null) return kept;
    int compare(DiscoverMediaItem a, DiscoverMediaItem b) => switch (sort.key) {
      DiscoverGridSorts.rating => (a.voteAverage ?? 0).compareTo(b.voteAverage ?? 0),
      _ => (a.releaseDate ?? DateTime(a.year ?? 0)).compareTo(b.releaseDate ?? DateTime(b.year ?? 0)),
    };
    // Stable, so ties keep the list's own (best known first) order.
    final indexed = kept.indexed.toList()
      ..sort((a, b) {
        final c = descending ? compare(b.$2, a.$2) : compare(a.$2, b.$2);
        return c != 0 ? c : a.$1.compareTo(b.$1);
      });
    return [for (final (_, item) in indexed) item];
  }
}
