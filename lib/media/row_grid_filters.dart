import '../i18n/strings.g.dart';
import 'discover_grid_query.dart';
import 'discover_media_item.dart';
import 'media_filter.dart';
import 'media_item.dart';

/// Feature 51 / BACKLOG-AA45: the Filters sheet for a row's own list opened
/// in the unified grid (a library row's View All — Recently Added, Continue
/// Watching, a tag or collection row, More Like This). There's no server
/// query behind such a list, so it's narrowed on the device from what each
/// title carries — the same shape as Feature 49's [DiscoverGridFilters] for
/// a cast member's credits, in the form Library's `FiltersBottomSheet` takes.
abstract final class RowGridFilters {
  static const decade = DiscoverGridFilters.decade;
  static const genre = 'genre';
  static const score = DiscoverGridFilters.score;
  static const watched = 'watched';

  static const notWatched = 'notWatched';
  static const watchedOnly = 'watchedOnly';

  /// The filters [items] can be narrowed by — Genre only when some carry one.
  static List<MediaFilter> filters(List<MediaItem> items) {
    MediaFilter filter(String key, String title) =>
        MediaFilter(filter: key, filterType: 'string', key: key, title: title, type: 'filter');
    return [
      filter(decade, t.discoverGrid.filter.decade),
      if (items.any((item) => item.genres?.isNotEmpty ?? false)) filter(genre, t.discoverGrid.filter.genre),
      filter(score, t.discoverGrid.filter.score),
      filter(watched, t.discoverGrid.filter.watched),
    ];
  }

  /// [filter]'s values; a genre's come from the titles themselves.
  static List<MediaFilterValue> values(String filter, List<MediaItem> items) {
    MediaFilterValue value(String key, String title) => MediaFilterValue(key: key, title: title);
    switch (filter) {
      case genre:
        final genres = {for (final item in items) ...?item.genres}.toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
        return [for (final g in genres) value(g, g)];
      case watched:
        return [
          value(notWatched, t.discoverGrid.filter.notWatched),
          value(watchedOnly, t.discoverGrid.filter.watchedOnly),
        ];
      case decade:
      case score:
        return DiscoverGridFilters.values(filter, DiscoverMediaKind.movie);
    }
    return const [];
  }

  /// [items] narrowed by [filters] (keys above), keeping their order.
  static List<MediaItem> apply(List<MediaItem> items, Map<String, String> filters) {
    if (filters.isEmpty) return items;
    final range = DiscoverGridFilters.decadeRange(filters[decade]);
    final pickedGenre = filters[genre];
    final minScore = double.tryParse(filters[score] ?? '');
    final watchedPick = filters[watched];
    return items.where((item) {
      if (range != null) {
        final year = item.year ?? int.tryParse((item.originallyAvailableAt ?? '').split('-').first);
        if (year == null) return false;
        final (from, to) = range;
        if (from != null && year < from.year) return false;
        if (year > to.year) return false;
      }
      if (pickedGenre != null && !(item.genres?.contains(pickedGenre) ?? false)) return false;
      if (minScore != null && (item.rating ?? 0) < minScore) return false;
      if (watchedPick == notWatched && item.isWatched) return false;
      if (watchedPick == watchedOnly && !item.isWatched) return false;
      return true;
    }).toList();
  }
}
