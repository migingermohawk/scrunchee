import 'package:scrunchee/media/media_hub.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/home_row_order.dart';

void main() {
  group('buildLiveHomeRowDescriptors', () {
    test('includes continue watching first, then hubs, then only available Seerr rows', () {
      final result = buildLiveHomeRowDescriptors(
        showContinueWatching: true,
        continueWatchingLabel: 'Continue Watching',
        hubs: [(id: 'home.recent', label: 'Recently Added'), (id: 'taggedRow.home.movies', label: 'Home')],
        showSeerrRows: true,
        trendingMoviesAvailable: true,
        trendingMoviesLabel: 'Trending Movies',
        trendingTvAvailable: false,
        trendingTvLabel: 'Trending TV Shows',
        myRequestsAvailable: true,
        myRequestsLabel: 'My Requests',
      );
      expect(result.map((d) => d.id), [
        continueWatchingRowId,
        'home.recent',
        'taggedRow.home.movies',
        seerrTrendingMoviesRowId,
        seerrMyRequestsRowId,
      ]);
    });

    test('omits continue watching and all Seerr rows when unavailable', () {
      final result = buildLiveHomeRowDescriptors(
        showContinueWatching: false,
        continueWatchingLabel: 'Continue Watching',
        hubs: [(id: 'home.recent', label: 'Recently Added')],
        showSeerrRows: false,
        trendingMoviesAvailable: true,
        trendingMoviesLabel: 'Trending Movies',
        trendingTvAvailable: true,
        trendingTvLabel: 'Trending TV Shows',
        myRequestsAvailable: true,
        myRequestsLabel: 'My Requests',
      );
      expect(result.map((d) => d.id), ['home.recent']);
    });
  });

  test('seasonal to-request rows are listed even with Seerr rows off (Feature 48)', () {
    final result = buildLiveHomeRowDescriptors(
      showContinueWatching: false,
      continueWatchingLabel: 'CW',
      hubs: const [],
      showSeerrRows: false,
      trendingMoviesAvailable: true,
      trendingMoviesLabel: 'TM',
      trendingTvAvailable: true,
      trendingTvLabel: 'TT',
      myRequestsAvailable: true,
      myRequestsLabel: 'MR',
      seasonalRequestRows: [(id: seasonalRequestRowId('halloween'), label: 'Halloween to request')],
    );
    expect(result.map((d) => d.id), [seasonalRequestRowId('halloween')]);
  });

  group('resolveHomeRowOrder', () {
    test('empty stored order and hidden set returns live rows unchanged', () {
      final result = resolveHomeRowOrder(liveRowIds: ['a', 'b', 'c'], storedOrder: [], hiddenIds: {});
      expect(result, ['a', 'b', 'c']);
    });

    test('applies stored order for rows that are still live', () {
      final result = resolveHomeRowOrder(liveRowIds: ['a', 'b', 'c'], storedOrder: ['c', 'a', 'b'], hiddenIds: {});
      expect(result, ['c', 'a', 'b']);
    });

    test('appends a new live row not yet in stored order, at the end', () {
      final result = resolveHomeRowOrder(liveRowIds: ['a', 'b', 'c'], storedOrder: ['b', 'a'], hiddenIds: {});
      expect(result, ['b', 'a', 'c']);
    });

    test('silently drops a stale stored-order entry for a row that no longer exists', () {
      final result = resolveHomeRowOrder(
        liveRowIds: ['a', 'b'],
        storedOrder: ['removed-tag-row', 'b', 'a'],
        hiddenIds: {},
      );
      expect(result, ['b', 'a']);
    });

    test('excludes hidden rows regardless of whether they are in stored order', () {
      final result = resolveHomeRowOrder(liveRowIds: ['a', 'b', 'c'], storedOrder: ['c', 'b', 'a'], hiddenIds: {'b'});
      expect(result, ['c', 'a']);
    });

    test('a newly-appeared row can also be hidden before ever being ordered', () {
      final result = resolveHomeRowOrder(liveRowIds: ['a', 'b'], storedOrder: ['a'], hiddenIds: {'b'});
      expect(result, ['a']);
    });

    test('a new seasonal row goes straight after Continue Watching (Feature 48)', () {
      final library = seasonalLibraryRowId('halloween');
      expect(
        resolveHomeRowOrder(liveRowIds: [continueWatchingRowId, library, 'a', 'b'], storedOrder: [], hiddenIds: {}),
        [continueWatchingRowId, library, 'a', 'b'],
      );
      expect(
        resolveHomeRowOrder(
          liveRowIds: [continueWatchingRowId, library, 'a', 'b'],
          storedOrder: ['b', continueWatchingRowId, 'a'],
          hiddenIds: {},
        ),
        ['b', continueWatchingRowId, library, 'a'],
      );
    });

    test('a new seasonal row goes first without Continue Watching, and stays where the user put it', () {
      final request = seasonalRequestRowId('christmas');
      expect(resolveHomeRowOrder(liveRowIds: [request, 'a', 'b'], storedOrder: ['b', 'a'], hiddenIds: {}), [
        request,
        'b',
        'a',
      ]);
      expect(resolveHomeRowOrder(liveRowIds: [request, 'a', 'b'], storedOrder: ['b', 'a', request], hiddenIds: {}), [
        'b',
        'a',
        request,
      ]);
      expect(resolveHomeRowOrder(liveRowIds: [request, 'a'], storedOrder: ['a'], hiddenIds: {request}), ['a']);
    });
  });

  group('tagged-rows slot (user, 2026-10-16)', () {
    const live = ['continue_watching', 's1:taggedRow.Kids.movies', 's1:taggedRow.Kids.tv', 's1:library.a.recent'];

    test('stands for every tagged row, in their natural order, where it sits', () {
      expect(
        resolveHomeRowOrder(
          liveRowIds: live,
          storedOrder: const ['continue_watching', 's1:library.a.recent', taggedRowsSlotId],
          hiddenIds: const {},
        ),
        ['continue_watching', 's1:library.a.recent', 's1:taggedRow.Kids.movies', 's1:taggedRow.Kids.tv'],
      );
    });

    test('whatever the tag is called: a renamed tag or a collection row fills the same slot', () {
      expect(
        resolveHomeRowOrder(
          liveRowIds: const ['s1:library.a.recent', 's1:taggedRow.abc123'],
          storedOrder: const [taggedRowsSlotId, 's1:library.a.recent'],
          hiddenIds: const {},
        ),
        ['s1:taggedRow.abc123', 's1:library.a.recent'],
      );
    });

    test('a tagged row named on its own keeps its place; hiding the slot hides the rest', () {
      expect(
        resolveHomeRowOrder(
          liveRowIds: live,
          storedOrder: const ['s1:taggedRow.Kids.tv', 'continue_watching', taggedRowsSlotId],
          hiddenIds: const {},
        ),
        ['s1:taggedRow.Kids.tv', 'continue_watching', 's1:taggedRow.Kids.movies', 's1:library.a.recent'],
      );
      expect(resolveHomeRowOrder(liveRowIds: live, storedOrder: const [], hiddenIds: const {taggedRowsSlotId}), [
        'continue_watching',
        's1:library.a.recent',
      ]);
    });
  });

  group('seasonal rows slot (user, 2026-10-16: one "Seasons" option)', () {
    final live = [
      'continue_watching',
      seasonalRequestRowId('christmas'),
      seasonalLibraryRowId('halloween'),
      seasonalRequestRowId('halloween'),
      's1:library.a.recent',
    ];

    test('stands for every season\'s rows, library row first, where it sits', () {
      expect(
        resolveHomeRowOrder(
          liveRowIds: live,
          storedOrder: const ['continue_watching', 's1:library.a.recent', seasonalRowsSlotId],
          hiddenIds: const {},
        ),
        [
          'continue_watching',
          's1:library.a.recent',
          seasonalRequestRowId('christmas'),
          seasonalLibraryRowId('halloween'),
          seasonalRequestRowId('halloween'),
        ],
      );
    });

    test('hiding the slot hides them all', () {
      expect(resolveHomeRowOrder(liveRowIds: live, storedOrder: const [], hiddenIds: const {seasonalRowsSlotId}), [
        'continue_watching',
        's1:library.a.recent',
      ]);
    });

    test('Home Row Order lists one entry per group, like the plugin', () {
      expect(homeRowOrderEntryId('s1:taggedRow.Kids.movies'), taggedRowsSlotId);
      expect(homeRowOrderEntryId(seasonalRequestRowId('halloween')), seasonalRowsSlotId);
      expect(homeRowOrderEntryId(seasonalLibraryRowId('christmas')), seasonalRowsSlotId);
      expect(homeRowOrderEntryId('s1:library.a.recent'), 's1:library.a.recent');
      // Its own grouped list keeps the slots as rows: a new Seasons entry
      // goes straight after Continue Watching, a saved one stays put.
      const grouped = ['continue_watching', 's1:library.a.recent', taggedRowsSlotId, seasonalRowsSlotId];
      expect(resolveHomeRowOrder(liveRowIds: grouped, storedOrder: const [], hiddenIds: const {}), [
        'continue_watching',
        seasonalRowsSlotId,
        's1:library.a.recent',
        taggedRowsSlotId,
      ]);
      expect(
        resolveHomeRowOrder(
          liveRowIds: grouped,
          storedOrder: const [taggedRowsSlotId, 'continue_watching', 's1:library.a.recent', seasonalRowsSlotId],
          hiddenIds: const {},
        ),
        [taggedRowsSlotId, 'continue_watching', 's1:library.a.recent', seasonalRowsSlotId],
      );
    });

    test('the plugin sends it as it is', () {
      expect(composePluginHomeRowId(seasonalRowsSlotId, 's1'), seasonalRowsSlotId);
    });
  });

  test('plugin row ids compose to Home\'s ids: only library rows get the server prefix', () {
    expect(composePluginHomeRowId('library.a.recent', 's1'), 's1:library.a.recent');
    expect(composePluginHomeRowId('seerrMyRequests', 's1'), 'seerrMyRequests');
    expect(composePluginHomeRowId('scrobRecommendations', 's1'), 'scrobRecommendations');
    expect(composePluginHomeRowId('continue_watching', 's1'), 'continue_watching');
    expect(composePluginHomeRowId(taggedRowsSlotId, 's1'), taggedRowsSlotId);
    expect(composePluginHomeRowId('seasonal_library_halloween', 's1'), seasonalLibraryRowId('halloween'));
    expect(composePluginHomeRowId('seasonal_request_halloween', 's1'), seasonalRequestRowId('halloween'));
  });

  test('the seasonal library row id is the synthetic hub\'s homeRowId (Feature 48)', () {
    final hub = MediaHub(
      id: seasonalLibraryHubIdentifier('halloween'),
      identifier: seasonalLibraryHubIdentifier('halloween'),
      title: 'Halloween in your library',
      type: 'mixed',
      size: 0,
      more: false,
      items: const [],
    );
    expect(hub.homeRowId, seasonalLibraryRowId('halloween'));
    expect(isSeasonalRowId(hub.homeRowId), isTrue);
    expect(isSeerrBlockRowId(hub.homeRowId), isFalse);
  });

  group('stripStaleServerPrefixes (AA36)', () {
    test('strips a server prefix from fixed ids, leaves library rows alone', () {
      expect(
        stripStaleServerPrefixes([
          's1:seerrMyRequests',
          's1:library.a.recent',
          's1:seasonal_request_x',
          ':seasonal_library_x',
        ]),
        ['seerrMyRequests', 's1:library.a.recent', 'seasonal_request_x', ':seasonal_library_x'],
      );
    });

    test('is idempotent and drops duplicates', () {
      final once = stripStaleServerPrefixes(['s1:seerrMyRequests', 'seerrMyRequests', 'continue_watching']);
      expect(once, ['seerrMyRequests', 'continue_watching']);
      expect(stripStaleServerPrefixes(once), once);
    });
  });
}
