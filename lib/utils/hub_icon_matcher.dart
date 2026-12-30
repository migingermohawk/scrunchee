import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/widgets.dart' show IconData;

/// Title-text-based icon guess for a generic library/discover hub row
/// ("Continue Watching", "Recently Added", "Popular", a genre name, ...).
///
/// BACKLOG-Y9 phase 3.1 follow-up (2026-09-20): `discover_screen.dart` and
/// `library_recommended_tab.dart` each hand-rolled their own version of
/// this — a real device report caught them disagreeing on the exact same
/// hub ("Recently Added in Movies": a clock on Home, a "NEW" badge on
/// Library's Recommended tab) since nothing kept them in sync. One function
/// both now call. Ordered most-specific-first; falls through to a generic
/// default for anything unrecognized.
IconData hubIconFor(String title) {
  final lowerTitle = title.toLowerCase();

  if (lowerTitle.contains('continue watching') || lowerTitle.contains('on deck')) {
    return Symbols.play_circle_rounded;
  }

  // Trending/Popular content
  if (lowerTitle.contains('trending')) {
    return Symbols.trending_up_rounded;
  }
  if (lowerTitle.contains('popular') || lowerTitle.contains('imdb')) {
    return Symbols.whatshot_rounded;
  }

  // Seasonal/Time-based
  if (lowerTitle.contains('seasonal')) {
    return Symbols.calendar_month_rounded;
  }
  if (lowerTitle.contains('newly') || lowerTitle.contains('new release')) {
    return Symbols.new_releases_rounded;
  }
  if (lowerTitle.contains('recently released') || lowerTitle.contains('recent')) {
    return Symbols.schedule_rounded;
  }

  if (lowerTitle.contains('recommended')) {
    return Symbols.thumb_up_rounded;
  }

  // Top/Rated content
  if (lowerTitle.contains('top rated') || lowerTitle.contains('highest rated')) {
    return Symbols.star_rounded;
  }
  if (lowerTitle.contains('top ')) {
    return Symbols.military_tech_rounded;
  }

  if (lowerTitle.contains('genre')) {
    return Symbols.category_rounded;
  }

  // Genre-specific
  if (lowerTitle.contains('thriller')) {
    return Symbols.warning_amber_rounded;
  }
  if (lowerTitle.contains('comedy') || lowerTitle.contains('comedier')) {
    return Symbols.mood_rounded;
  }
  if (lowerTitle.contains('action')) {
    return Symbols.flash_on_rounded;
  }
  if (lowerTitle.contains('drama')) {
    return Symbols.theater_comedy_rounded;
  }
  if (lowerTitle.contains('fantasy')) {
    return Symbols.auto_fix_high_rounded;
  }
  if (lowerTitle.contains('science') || lowerTitle.contains('sci-fi')) {
    return Symbols.rocket_launch_rounded;
  }
  if (lowerTitle.contains('horror') || lowerTitle.contains('skräck')) {
    return Symbols.nights_stay_rounded;
  }
  if (lowerTitle.contains('romance') || lowerTitle.contains('romantic')) {
    return Symbols.favorite_border_rounded;
  }
  if (lowerTitle.contains('adventure') || lowerTitle.contains('äventyr')) {
    return Symbols.explore_rounded;
  }

  // Watchlist/Playlists
  if (lowerTitle.contains('playlist') || lowerTitle.contains('watchlist')) {
    return Symbols.playlist_play_rounded;
  }
  if (lowerTitle.contains('unwatched') || lowerTitle.contains('unplayed')) {
    return Symbols.visibility_off_rounded;
  }
  if (lowerTitle.contains('watched') || lowerTitle.contains('played')) {
    return Symbols.visibility_rounded;
  }

  // Network/Studio
  if (lowerTitle.contains('network') || lowerTitle.contains('more from')) {
    return Symbols.tv_rounded;
  }

  // Actor/Director
  if (lowerTitle.contains('actor') || lowerTitle.contains('director')) {
    return Symbols.person_rounded;
  }

  // Year-based (80s, 90s, etc.)
  if (lowerTitle.contains('80') || lowerTitle.contains('90') || lowerTitle.contains('00')) {
    return Symbols.history_rounded;
  }

  // Rediscover/Start Watching
  if (lowerTitle.contains('rediscover') || lowerTitle.contains('start watching')) {
    return Symbols.play_arrow_rounded;
  }

  return Symbols.auto_awesome_rounded;
}
