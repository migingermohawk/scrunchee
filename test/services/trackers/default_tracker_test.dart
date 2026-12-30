import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/trackers/default_tracker.dart';
import 'package:scrunchee/services/trackers/simkl/simkl_client.dart';
import 'package:scrunchee/services/trackers/tracker_constants.dart';
import 'package:scrunchee/services/trackers/tracker_settings.dart';
import 'package:scrunchee/services/trakt/trakt_client.dart';

import '../../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  group('DefaultTracker (Feature 42 / BACKLOG-AA34)', () {
    test('choosing a default widens its watch-state scope to Discovery', () async {
      final scope = TrackerSettings.watchScopePref(TrackerService.trakt, profileId: 'p1');
      await SettingsService.instance.write(scope, WatchStateScope.library);
      await DefaultTracker.choose('p1', TrackerService.trakt);
      expect(DefaultTracker.chosen('p1'), TrackerService.trakt);
      expect(SettingsService.instance.read(scope), WatchStateScope.both);
      expect(DefaultTracker.chosen('p2'), isNull);
    });

    test('withDiscovery keeps Discovery in every scope', () {
      expect(DefaultTracker.withDiscovery(WatchStateScope.off), WatchStateScope.discovery);
      expect(DefaultTracker.withDiscovery(WatchStateScope.discovery), WatchStateScope.discovery);
      expect(DefaultTracker.withDiscovery(WatchStateScope.library), WatchStateScope.both);
      expect(DefaultTracker.withDiscovery(WatchStateScope.both), WatchStateScope.both);
    });

    test('choosing none clears it', () async {
      await DefaultTracker.choose('p1', TrackerService.simkl);
      await DefaultTracker.choose('p1', null);
      expect(DefaultTracker.chosen('p1'), isNull);
    });
  });

  test('Trakt: movies, and shows only once every aired non-special episode is watched', () {
    final ids = parseTraktWatched(
      movies: [
        {
          'movie': {
            'ids': {'tmdb': 603},
          },
        },
        {
          'movie': {'ids': <String, dynamic>{}},
        },
      ],
      shows: [
        {
          'show': {
            'ids': {'tmdb': 1},
            'aired_episodes': 2,
          },
          'seasons': [
            {
              'number': 0,
              'episodes': [{}, {}],
            },
            {
              'number': 1,
              'episodes': [{}, {}],
            },
          ],
        },
        {
          // Specials don't count toward the aired total.
          'show': {
            'ids': {'tmdb': 2},
            'aired_episodes': 3,
          },
          'seasons': [
            {
              'number': 0,
              'episodes': [{}],
            },
            {
              'number': 1,
              'episodes': [{}, {}],
            },
          ],
        },
      ],
    );
    expect(ids.movies, {603});
    expect(ids.shows, {1});
  });

  test('Simkl: completed movies, shows and anime by TMDB id; empty lists are null', () {
    final ids = parseSimklCompleted(
      movies: {
        'movies': [
          {
            'movie': {
              'ids': {'tmdb': '603'},
            },
          },
        ],
      },
      shows: {
        'shows': [
          {
            'show': {
              'ids': {'tmdb': '1399'},
            },
          },
          {
            'show': {
              'ids': {'simkl': 5},
            },
          },
        ],
      },
      anime: null,
    );
    expect(ids.movies, {603});
    expect(ids.shows, {1399});
  });
}
