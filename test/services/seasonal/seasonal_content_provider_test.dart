import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/services/search/library_theme_search.dart';
import 'package:scrunchee/services/seasonal/seasonal_content_provider.dart';
import 'package:scrunchee/services/seasonal/seasons.dart';
import 'package:scrunchee/services/settings_service.dart';

import '../../test_helpers/prefs.dart';

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  group('effectSeason', () {
    test('the default Halloween window plays in October, nothing in September', () {
      expect(
        SeasonalContentProvider(profileId: 'p', clock: () => DateTime(2026, 10, 15)).effectSeason,
        Season.halloween,
      );
      expect(SeasonalContentProvider(profileId: 'p', clock: () => DateTime(2026, 9, 15)).effectSeason, isNull);
    });

    test('when two overlap, the one that started most recently wins', () async {
      await SettingsService.instance.write(
        seasonWindowsPref('p'),
        encodeSeasonWindows(const [
          SeasonWindow(Season.christmas, startMonth: 12, startDay: 1, endMonth: 12, endDay: 26),
          SeasonWindow(Season.newYear, startMonth: 12, startDay: 20, endMonth: 1, endDay: 2),
        ]),
      );
      expect(SeasonalContentProvider(profileId: 'p', clock: () => DateTime(2026, 12, 22)).effectSeason, Season.newYear);
      expect(
        SeasonalContentProvider(profileId: 'p', clock: () => DateTime(2026, 12, 10)).effectSeason,
        Season.christmas,
      );
    });

    test('off when Seasonal effects is off', () async {
      await SettingsService.instance.write(seasonalEffectsPref('p'), false);
      expect(SeasonalContentProvider(profileId: 'p', clock: () => DateTime(2026, 10, 15)).effectSeason, isNull);
    });
  });

  test('no titles outside a season, and no fetch without Seerr or servers', () async {
    final provider = SeasonalContentProvider(profileId: 'p', clock: () => DateTime(2026, 9, 15));
    provider.ensureFresh();
    await Future<void>.delayed(Duration.zero);
    expect(provider.titles, isEmpty);
  });

  test('library titles merge once each, the same film in two libraries included', () {
    MediaItem item(String id, {int? tmdb, String server = 's1'}) => MediaItem(
      id: id,
      backend: MediaBackend.jellyfin,
      kind: MediaKind.movie,
      title: id,
      serverId: server,
      raw: {
        'ProviderIds': {'Tmdb': ?tmdb?.toString()},
      },
    );
    final merged = mergeSeasonalLibrary(
      [item('addams-kids', tmdb: 2907), item('beetlejuice', tmdb: 4011)],
      LibraryThemeResult(
        tagged: [item('addams-movies', tmdb: 2907), item('no-tmdb'), item('no-tmdb'), item('casper', tmdb: 8839)],
      ),
    );
    expect(merged.map((i) => i.id), ['addams-kids', 'beetlejuice', 'no-tmdb', 'casper']);
  });

  group('seasonalNeedsFetch (log #137: refetch loop on server reconnects)', () {
    const key = (2026, 10, 16, 'halloween', true);

    test('a server dropping out or reconnecting does not refetch', () {
      expect(seasonalNeedsFetch(key: key, fetchedFor: key, online: {}, fetchedServers: {'s1'}), isFalse);
      expect(seasonalNeedsFetch(key: key, fetchedFor: key, online: {'s1'}, fetchedServers: {'s1'}), isFalse);
    });

    test('a server the titles have not seen yet does', () {
      expect(seasonalNeedsFetch(key: key, fetchedFor: key, online: {'s1'}, fetchedServers: {}), isTrue);
      expect(seasonalNeedsFetch(key: key, fetchedFor: key, online: {'s1', 's2'}, fetchedServers: {'s1'}), isTrue);
    });

    test('changed inputs do (a new day, other seasons, Seerr set up)', () {
      expect(
        seasonalNeedsFetch(
          key: (2026, 10, 17, 'halloween', true),
          fetchedFor: key,
          online: {'s1'},
          fetchedServers: {'s1'},
        ),
        isTrue,
      );
      expect(seasonalNeedsFetch(key: key, fetchedFor: null, online: {}, fetchedServers: {}), isTrue);
    });
  });

  group('Seerr "to request" rows (user report 2026-10-16: missing for Halloween and Christmas)', () {
    DiscoverMediaItem request(int id) =>
        DiscoverMediaItem(tmdbId: id, title: 't$id', mediaType: DiscoverMediaKind.movie);
    MediaItem owned(String id) => MediaItem(id: id, backend: MediaBackend.jellyfin, kind: MediaKind.movie, title: id);

    test('a fetch that finds nothing to request keeps the row that was showing', () {
      final kept = keepSeasonalTitles(
        previous: [
          SeasonalTitles(Season.halloween, library: [owned('a')], toRequest: [request(1)]),
        ],
        fetched: [
          SeasonalTitles(Season.halloween, library: [owned('b')]),
          SeasonalTitles(Season.christmas, toRequest: [request(2)]),
        ],
      );
      expect(kept.map((t) => t.season), [Season.halloween, Season.christmas]);
      expect(kept[0].library.single.id, 'b');
      expect(kept[0].toRequest.single.tmdbId, 1);
      expect(kept[1].toRequest.single.tmdbId, 2);
    });

    test('a season that ended or found nothing at all is dropped', () {
      final kept = keepSeasonalTitles(
        previous: [
          SeasonalTitles(Season.halloween, toRequest: [request(1)]),
        ],
        fetched: [SeasonalTitles(Season.christmas)],
      );
      expect(kept, isEmpty);
    });

    test('a Seerr miss is retried after a minute, at most five times', () {
      final at = DateTime(2026, 10, 16, 20);
      bool due({bool missed = true, int retries = 0, Duration since = const Duration(minutes: 1)}) =>
          seasonalSeerrRetryDue(
            missed: missed,
            retries: retries,
            maxRetries: 5,
            lastFetchAt: at,
            now: at.add(since),
            retryAfter: const Duration(minutes: 1),
          );
      expect(due(), isTrue);
      expect(due(since: const Duration(seconds: 20)), isFalse);
      expect(due(retries: 5), isFalse);
      expect(due(missed: false), isFalse);
    });
  });
}
