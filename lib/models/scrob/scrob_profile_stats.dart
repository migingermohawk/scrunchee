/// One genre's watched-item count, from `top_movie_genres`/`top_show_genres`
/// on `GET /profile/{id}/stats` — already sorted server-side, highest count
/// first.
class ScrobGenreCount {
  final String name;
  final int count;

  const ScrobGenreCount({required this.name, required this.count});

  factory ScrobGenreCount.fromJson(Map<String, dynamic> json) =>
      ScrobGenreCount(name: json['name'] as String? ?? '', count: json['count'] as int? ?? 0);
}

/// One period of `watch_activity`: titles watched in that day or month
/// (`granularity` says which; with no date range the backend sends months).
class ScrobActivityPoint {
  final String period;
  final int movies;
  final int episodes;

  const ScrobActivityPoint({required this.period, required this.movies, required this.episodes});

  factory ScrobActivityPoint.fromJson(Map<String, dynamic> json) => ScrobActivityPoint(
    period: json['month'] as String? ?? '',
    movies: json['movies'] as int? ?? 0,
    episodes: json['episodes'] as int? ?? 0,
  );
}

/// One weekday of `weekday_activity`: average titles watched on that day.
class ScrobWeekdayPoint {
  final String day;
  final double avg;

  const ScrobWeekdayPoint({required this.day, required this.avg});

  factory ScrobWeekdayPoint.fromJson(Map<String, dynamic> json) =>
      ScrobWeekdayPoint(day: json['day'] as String? ?? '', avg: (json['avg'] as num?)?.toDouble() ?? 0);
}

/// One bucket of `rating_distribution`: how many titles got [rating].
class ScrobRatingBucket {
  final double rating;
  final int count;

  const ScrobRatingBucket({required this.rating, required this.count});

  factory ScrobRatingBucket.fromJson(Map<String, dynamic> json) =>
      ScrobRatingBucket(rating: (json['rating'] as num?)?.toDouble() ?? 0, count: json['count'] as int? ?? 0);
}

/// The slice of scrob's `GET /profile/{user_id}/stats` response this app
/// actually surfaces: BACKLOG-X2's watch-time/genre charts, and the activity
/// timeline, weekday and rating charts of the Insights tab (Feature 55).
/// Top titles/networks/people are left unparsed.
class ScrobProfileStats {
  final int totalWatchMinutes;
  final int movieWatchMinutes;
  final int showWatchMinutes;
  final List<ScrobGenreCount> topMovieGenres;
  final List<ScrobGenreCount> topShowGenres;

  /// Feature 55 / BACKLOG-AA12 (Insights tab).
  final List<ScrobActivityPoint> watchActivity;
  final List<ScrobWeekdayPoint> weekdayActivity;
  final List<ScrobRatingBucket> ratingDistribution;

  /// The same split by movies and shows (scrob-scrunchee PR #22+); empty on
  /// an older scrob, which only sends the combined [ratingDistribution].
  final List<ScrobRatingBucket> ratingDistributionMovies;
  final List<ScrobRatingBucket> ratingDistributionShows;
  final double? avgMovieRating;
  final double? avgShowRating;

  const ScrobProfileStats({
    this.totalWatchMinutes = 0,
    this.movieWatchMinutes = 0,
    this.showWatchMinutes = 0,
    this.topMovieGenres = const [],
    this.topShowGenres = const [],
    this.watchActivity = const [],
    this.weekdayActivity = const [],
    this.ratingDistribution = const [],
    this.ratingDistributionMovies = const [],
    this.ratingDistributionShows = const [],
    this.avgMovieRating,
    this.avgShowRating,
  });

  factory ScrobProfileStats.fromJson(Map<String, dynamic> json) => ScrobProfileStats(
    totalWatchMinutes: json['total_watch_minutes'] as int? ?? 0,
    movieWatchMinutes: json['movie_watch_minutes'] as int? ?? 0,
    showWatchMinutes: json['show_watch_minutes'] as int? ?? 0,
    topMovieGenres: (json['top_movie_genres'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ScrobGenreCount.fromJson)
        .toList(),
    topShowGenres: (json['top_show_genres'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ScrobGenreCount.fromJson)
        .toList(),
    watchActivity: _list(json['watch_activity'], ScrobActivityPoint.fromJson),
    weekdayActivity: _list(json['weekday_activity'], ScrobWeekdayPoint.fromJson),
    ratingDistribution: _list(json['rating_distribution'], ScrobRatingBucket.fromJson),
    ratingDistributionMovies: _list(json['rating_distribution_movies'], ScrobRatingBucket.fromJson),
    ratingDistributionShows: _list(json['rating_distribution_shows'], ScrobRatingBucket.fromJson),
    avgMovieRating: (json['avg_movie_rating'] as num?)?.toDouble(),
    avgShowRating: (json['avg_show_rating'] as num?)?.toDouble(),
  );

  static List<T> _list<T>(Object? raw, T Function(Map<String, dynamic>) parse) =>
      (raw as List? ?? const []).whereType<Map<String, dynamic>>().map(parse).toList();
}
