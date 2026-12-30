/// TMDB ids from scrob-scrunchee's `GET /history/watched-ids` (Feature 46,
/// BACKLOG-AA19): watched movies, **fully** watched shows (scrob counts every
/// aired episode), and everything dropped. Feeds `DiscoverWatchedCache` so
/// Discovery rows skip what the account has already seen or turned down.
class ScrobWatchedIds {
  final Set<int> movies;
  final Set<int> shows;
  final Set<int> droppedMovies;
  final Set<int> droppedShows;

  const ScrobWatchedIds({
    this.movies = const {},
    this.shows = const {},
    this.droppedMovies = const {},
    this.droppedShows = const {},
  });

  static const empty = ScrobWatchedIds();

  factory ScrobWatchedIds.fromJson(Map<String, dynamic> json) {
    Set<int> ids(String key) => ((json[key] as List?) ?? const []).whereType<int>().toSet();
    return ScrobWatchedIds(
      movies: ids('movies'),
      shows: ids('shows'),
      droppedMovies: ids('dropped_movies'),
      droppedShows: ids('dropped_shows'),
    );
  }
}
