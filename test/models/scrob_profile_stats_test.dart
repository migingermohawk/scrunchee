import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/models/scrob/scrob_profile_stats.dart';

void main() {
  test('parses the Insights fields scrob sends and tolerates their absence', () {
    final stats = ScrobProfileStats.fromJson({
      'total_watch_minutes': 100,
      'watch_activity': [
        {'month': '2026-09', 'movies': 3, 'episodes': 10},
      ],
      'weekday_activity': [
        {'day': 'Mon', 'avg': 1.5},
      ],
      'rating_distribution': [
        {'rating': 8.0, 'count': 4},
      ],
      'rating_distribution_movies': [
        {'rating': 8.0, 'count': 1},
      ],
      'rating_distribution_shows': [
        {'rating': 8.0, 'count': 3},
      ],
      'avg_movie_rating': 7.25,
    });
    expect(stats.ratingDistributionMovies.single.count, 1);
    expect(stats.ratingDistributionShows.single.count, 3);
    expect(stats.watchActivity.single.episodes, 10);
    expect(stats.weekdayActivity.single.avg, 1.5);
    expect(stats.ratingDistribution.single.count, 4);
    expect(stats.avgMovieRating, 7.25);
    expect(stats.avgShowRating, isNull);

    final empty = ScrobProfileStats.fromJson(const {});
    expect(empty.watchActivity, isEmpty);
    expect(empty.ratingDistribution, isEmpty);
    expect(empty.ratingDistributionMovies, isEmpty);
  });
}
