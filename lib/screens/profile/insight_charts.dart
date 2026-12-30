import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../i18n/strings.g.dart';
import '../../models/scrob/scrob_profile_stats.dart';
import '../../utils/formatters.dart';

/// Movies and shows have their own colours across every chart, so the two
/// can always be told apart (the theme's primary and secondary can be near
/// identical).
class InsightColors {
  InsightColors._();

  static const movies = Color(0xFF5B8DEF);
  static const shows = Color(0xFFF2A154);
}

/// The Insights tab's charts (Feature 55 / BACKLOG-AA12): bars only, no grid
/// lines, theme colours, read-only (nothing to focus, so a D-pad on TV just
/// stays on the tab chips).

/// Movies and episodes watched per period, newest [maxPeriods] shown.
class WatchActivityChart extends StatelessWidget {
  final List<ScrobActivityPoint> points;
  static const maxPeriods = 12;

  const WatchActivityChart({super.key, required this.points});

  /// An axis label for a period, month (or day and month) over the year:
  /// "2026-10" -> "Oct" / "2026"; "2026-10-21" -> "21 Oct" / "2026".
  static String periodLabel(String period, String locale) {
    final parts = period.split('-');
    if (parts.length < 2) return period;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    if (year == null || month == null || month < 1 || month > 12) return period;
    final monthName = DateFormat.MMM(locale).format(DateTime(year, month));
    final top = parts.length >= 3 ? '${int.tryParse(parts[2]) ?? parts[2]} $monthName' : monthName;
    return '$top\n$year';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = points.length > maxPeriods ? points.sublist(points.length - maxPeriods) : points;
    final maxValue = shown.fold<int>(0, (m, p) {
      final bigger = p.movies > p.episodes ? p.movies : p.episodes;
      return bigger > m ? bigger : m;
    });
    if (maxValue <= 0) return const SizedBox.shrink();
    final movieTotal = shown.fold<int>(0, (n, p) => n + p.movies);
    final showTotal = shown.fold<int>(0, (n, p) => n + p.episodes);

    // Side by side rather than stacked: with far more episodes than films
    // (or the reverse) a stack is one colour with a sliver of the other.
    return Column(
      crossAxisAlignment: .start,
      children: [
        SizedBox(
          height: 160,
          child: BarChart(
            BarChartData(
              maxY: maxValue * 1.2,
              alignment: BarChartAlignment.spaceAround,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(enabled: false),
              titlesData: _axisTitles(
                theme,
                (i) => i < shown.length ? periodLabel(shown[i].period, LocaleSettings.currentLocale.languageCode) : '',
                reservedSize: 34,
              ),
              barGroups: [
                for (var i = 0; i < shown.length; i++)
                  BarChartGroupData(
                    x: i,
                    barsSpace: 2,
                    barRods: [
                      BarChartRodData(
                        toY: shown[i].movies.toDouble(),
                        color: InsightColors.movies,
                        width: 7,
                        borderRadius: BorderRadius.circular(2),
                      ),
                      BarChartRodData(
                        toY: shown[i].episodes.toDouble(),
                        color: InsightColors.shows,
                        width: 7,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const _Dot(color: InsightColors.movies),
            const SizedBox(width: 6),
            Text('${t.scrobProfile.watchTimeMovies} · $movieTotal', style: theme.textTheme.labelMedium),
            const SizedBox(width: 16),
            const _Dot(color: InsightColors.shows),
            const SizedBox(width: 6),
            Text('${t.scrobProfile.insightShows} · $showTotal', style: theme.textTheme.labelMedium),
          ],
        ),
      ],
    );
  }
}

/// Average titles watched per weekday.
class WeekdayChart extends StatelessWidget {
  final List<ScrobWeekdayPoint> points;

  const WeekdayChart({super.key, required this.points});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxAvg = points.fold<double>(0, (m, p) => p.avg > m ? p.avg : m);
    if (maxAvg <= 0) return const SizedBox.shrink();
    return SizedBox(
      height: 140,
      child: BarChart(
        BarChartData(
          maxY: maxAvg * 1.2,
          alignment: BarChartAlignment.spaceAround,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          barTouchData: BarTouchData(enabled: false),
          titlesData: _axisTitles(theme, (i) => i < points.length ? points[i].day : ''),
          barGroups: [
            for (var i = 0; i < points.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: points[i].avg,
                    color: theme.colorScheme.primary,
                    width: 18,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// How many titles got each rating. With the split lists ([movies], [shows])
/// it draws the two side by side per rating, in their own colours, with each
/// total in the legend; without them (an older scrob) the combined counts in
/// one colour.
class RatingDistributionChart extends StatelessWidget {
  final List<ScrobRatingBucket> buckets;
  final List<ScrobRatingBucket> movies;
  final List<ScrobRatingBucket> shows;

  const RatingDistributionChart({super.key, required this.buckets, this.movies = const [], this.shows = const []});

  bool get _isSplit => movies.isNotEmpty || shows.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!_isSplit) return _combined(theme);

    int countAt(List<ScrobRatingBucket> list, double rating) =>
        list.where((b) => b.rating == rating).fold<int>(0, (n, b) => n + b.count);
    final ratings = {...movies.map((b) => b.rating), ...shows.map((b) => b.rating)}.toList()..sort();
    final maxValue = ratings.fold<int>(0, (m, r) {
      final bigger = countAt(movies, r) > countAt(shows, r) ? countAt(movies, r) : countAt(shows, r);
      return bigger > m ? bigger : m;
    });
    if (maxValue <= 0) return const SizedBox.shrink();
    final movieTotal = movies.fold<int>(0, (n, b) => n + b.count);
    final showTotal = shows.fold<int>(0, (n, b) => n + b.count);

    return Column(
      crossAxisAlignment: .start,
      children: [
        SizedBox(
          height: 140,
          child: BarChart(
            BarChartData(
              maxY: maxValue * 1.2,
              alignment: BarChartAlignment.spaceAround,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(enabled: false),
              titlesData: _axisTitles(theme, (i) => i < ratings.length ? formatRating(ratings[i]) : ''),
              barGroups: [
                for (var i = 0; i < ratings.length; i++)
                  BarChartGroupData(
                    x: i,
                    barsSpace: 2,
                    barRods: [
                      BarChartRodData(
                        toY: countAt(movies, ratings[i]).toDouble(),
                        color: InsightColors.movies,
                        width: 8,
                        borderRadius: BorderRadius.circular(2),
                      ),
                      BarChartRodData(
                        toY: countAt(shows, ratings[i]).toDouble(),
                        color: InsightColors.shows,
                        width: 8,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const _Dot(color: InsightColors.movies),
            const SizedBox(width: 6),
            Text('${t.scrobProfile.watchTimeMovies} · $movieTotal', style: theme.textTheme.labelMedium),
            const SizedBox(width: 16),
            const _Dot(color: InsightColors.shows),
            const SizedBox(width: 6),
            Text('${t.scrobProfile.insightShows} · $showTotal', style: theme.textTheme.labelMedium),
          ],
        ),
      ],
    );
  }

  Widget _combined(ThemeData theme) {
    final maxCount = buckets.fold<int>(0, (m, b) => b.count > m ? b.count : m);
    if (maxCount <= 0) return const SizedBox.shrink();
    return SizedBox(
      height: 140,
      child: BarChart(
        BarChartData(
          maxY: maxCount * 1.2,
          alignment: BarChartAlignment.spaceAround,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          barTouchData: BarTouchData(enabled: false),
          titlesData: _axisTitles(theme, (i) => i < buckets.length ? formatRating(buckets[i].rating) : ''),
          barGroups: [
            for (var i = 0; i < buckets.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: buckets[i].count.toDouble(),
                    color: Colors.amber.shade700,
                    width: 14,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

FlTitlesData _axisTitles(ThemeData theme, String Function(int index) label, {double reservedSize = 24}) => FlTitlesData(
  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
  bottomTitles: AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      reservedSize: reservedSize,
      getTitlesWidget: (value, meta) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          label(value.toInt()),
          style: theme.textTheme.labelSmall?.copyWith(fontSize: 10, height: 1.2),
          textAlign: TextAlign.center,
          maxLines: 2,
        ),
      ),
    ),
  ),
);

class _Dot extends StatelessWidget {
  final Color color;

  const _Dot({required this.color});

  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// A ranked list as horizontal bars: the name on the left (wide enough to
/// read), the bar in the middle, the count at the right. Used for genres,
/// where vertical bars squashed the names.
class HorizontalBarList extends StatelessWidget {
  final List<ScrobGenreCount> items;
  final Color color;
  static const maxItems = 8;

  const HorizontalBarList({super.key, required this.items, required this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = items.take(maxItems).toList();
    final maxCount = shown.fold<int>(0, (m, g) => g.count > m ? g.count : m);
    if (maxCount <= 0) return const SizedBox.shrink();
    return Column(
      children: [
        for (final genre in shown)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(
                  width: 110,
                  child: Text(
                    genre.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) => Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: (constraints.maxWidth * genre.count / maxCount).clamp(4.0, constraints.maxWidth),
                        height: 14,
                        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 32,
                  child: Text('${genre.count}', textAlign: TextAlign.right, style: theme.textTheme.labelMedium),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
