import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:scrunchee/models/scrob/scrob_profile_stats.dart';
import 'package:scrunchee/screens/profile/insight_charts.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  test('a month label puts the year under the month, a day label the day and month over it', () {
    expect(WatchActivityChart.periodLabel('2026-10', 'en'), 'Oct\n2026');
    expect(WatchActivityChart.periodLabel('2026-01-05', 'en'), '5 Jan\n2026');
    expect(WatchActivityChart.periodLabel('garbage', 'en'), 'garbage');
  });

  test('movies and shows have different colours', () {
    expect(InsightColors.movies, isNot(InsightColors.shows));
  });

  testWidgets('genres draw as one readable name per row, capped at eight', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HorizontalBarList(
            items: [for (var i = 0; i < 10; i++) ScrobGenreCount(name: 'Science Fiction $i', count: 10 - i)],
            color: InsightColors.movies,
          ),
        ),
      ),
    );
    expect(find.textContaining('Science Fiction'), findsNWidgets(HorizontalBarList.maxItems));
    expect(find.text('10'), findsOneWidget);
  });

  testWidgets('split ratings show a total for movies and for TV in the legend', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RatingDistributionChart(
            buckets: [ScrobRatingBucket(rating: 8, count: 4)],
            movies: [ScrobRatingBucket(rating: 8, count: 1)],
            shows: [ScrobRatingBucket(rating: 7, count: 2), ScrobRatingBucket(rating: 8, count: 3)],
          ),
        ),
      ),
    );
    expect(find.textContaining('· 1'), findsOneWidget);
    expect(find.textContaining('· 5'), findsOneWidget);
  });

  testWidgets('an older scrob without the split still draws the combined ratings', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: RatingDistributionChart(buckets: [ScrobRatingBucket(rating: 8, count: 4)])),
      ),
    );
    expect(find.textContaining('·'), findsNothing);
    expect(find.byType(RatingDistributionChart), findsOneWidget);
  });
}
