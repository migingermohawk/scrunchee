import 'package:flutter/material.dart';
import 'package:scrunchee/media/ids.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/library_query.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/media_server_client.dart';
import 'package:scrunchee/media/play_queue.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/providers/playback_state_provider.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/episode_navigation_service.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/utils/media_server_http_client.dart';
import 'package:provider/provider.dart';

// NOTE on coverage scope:
// `EpisodeNavigationService` has two methods:
//
//   1. `loadAdjacentEpisodes` — pure-ish: reads PlaybackStateProvider, asks for
//      next/prev episode, wraps the result. The interesting branch is the
//      "no queue active" short-circuit, which we exercise without any client
//      or network because PlaybackStateProvider can be constructed bare.
//
//   2. `navigateToEpisode` — performs full navigation through
//      [navigateToVideoPlayer], which depends on a Navigator, a
//      DownloadProvider, a MultiServerProvider, and the [SettingsService]
//      singleton. Skipped: not unit-testable without recreating the entire
//      app shell.
//
// We also cover the [AdjacentEpisodes] data class invariants since that's
// the public surface callers depend on.

MediaItem _meta(String id, {String? title}) =>
    MediaItem(id: id, backend: MediaBackend.plex, kind: MediaKind.episode, title: title ?? 'Episode $id');

MediaItem _jfEpisode(String id, {required String seriesId, ServerId? serverId}) => MediaItem(
  id: id,
  backend: MediaBackend.jellyfin,
  kind: MediaKind.episode,
  title: 'Episode $id',
  serverId: serverId ?? ServerId('srv-jf'),
  grandparentId: seriesId,
);

/// MultiServerManager subclass that returns a pre-supplied client without
/// going through the production add-connection flow. The base class doesn't
/// expose a way to inject clients into its private `_clients` map, so we
/// override the lookup directly.
class _StubManager extends MultiServerManager {
  _StubManager(this._client);
  final MediaServerClient? _client;
  @override
  MediaServerClient? getClient(String _) => _client;
}

/// Recording client whose `fetchClientSideEpisodeQueue` is observable —
/// callers can assert it was (or wasn't) hit.
class _RecordingClient implements MediaServerClient {
  _RecordingClient({required this.seriesEpisodes});
  final List<MediaItem> seriesEpisodes;
  final List<String> seriesQueueCalls = [];

  @override
  Future<List<MediaItem>?> fetchClientSideEpisodeQueue(String seriesId) async {
    seriesQueueCalls.add(seriesId);
    return seriesEpisodes;
  }

  @override
  MediaBackend get backend => MediaBackend.jellyfin;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MediaItem _jfEpisodeAt(String id, {required String seriesId, required int season, required int episode}) => MediaItem(
  id: id,
  backend: MediaBackend.jellyfin,
  kind: MediaKind.episode,
  title: 'Episode $id',
  serverId: ServerId('srv-jf'),
  grandparentId: seriesId,
  parentIndex: season,
  index: episode,
);

MediaItem _jfSeason(int number, {required int childCount}) => MediaItem(
  id: 'season-$number',
  backend: MediaBackend.jellyfin,
  kind: MediaKind.season,
  title: 'Season $number',
  index: number,
  childCount: childCount,
);

/// Recording client covering BACKLOG-B3's windowed-fetch path:
/// `fetchChildren` (seasons, for [estimateEpisodePosition]) and
/// `fetchClientSideEpisodeQueuePage` (the window itself), both observable.
/// [pageFetcher] lets individual tests control what a given window request
/// returns (including "doesn't contain the anchor episode", for the
/// fallback test) without a real server.
class _RecordingWindowClient implements MediaServerClient, EpisodeQueueWindowClient {
  _RecordingWindowClient({required this.seasons, required this.fullSeriesEpisodes, required this.pageFetcher});

  final List<MediaItem> seasons;
  final List<MediaItem> fullSeriesEpisodes;
  final LibraryPage<MediaItem> Function(int start, int size) pageFetcher;

  final List<String> seriesQueueCalls = [];
  final List<({int start, int size})> windowCalls = [];

  @override
  Future<List<MediaItem>?> fetchClientSideEpisodeQueue(String seriesId) async {
    seriesQueueCalls.add(seriesId);
    return fullSeriesEpisodes;
  }

  @override
  Future<LibraryPage<MediaItem>> fetchClientSideEpisodeQueuePage(
    String seriesId, {
    int? start,
    int? size,
    AbortController? abort,
  }) async {
    final s = start ?? 0;
    final sz = size ?? 200;
    windowCalls.add((start: s, size: sz));
    return pageFetcher(s, sz);
  }

  @override
  Future<List<MediaItem>> fetchChildren(String parentId) async => seasons;

  @override
  MediaBackend get backend => MediaBackend.jellyfin;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ProbeWidget extends StatefulWidget {
  const _ProbeWidget({required this.metadata, required this.onResult});

  final MediaItem metadata;
  final void Function(AdjacentEpisodes) onResult;

  @override
  State<_ProbeWidget> createState() => _ProbeWidgetState();
}

class _ProbeWidgetState extends State<_ProbeWidget> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final svc = EpisodeNavigationService();
      final result = await svc.loadAdjacentEpisodes(context: context, metadata: widget.metadata);
      widget.onResult(result);
    });
  }

  @override
  Widget build(BuildContext context) =>
      const Directionality(textDirection: TextDirection.ltr, child: SizedBox.shrink());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ===========================================================
  // AdjacentEpisodes data class
  // ===========================================================

  group('AdjacentEpisodes', () {
    test('default constructor reports no neighbours', () {
      final ae = AdjacentEpisodes();
      expect(ae.next, isNull);
      expect(ae.previous, isNull);
      expect(ae.hasNext, isFalse);
      expect(ae.hasPrevious, isFalse);
    });

    test('next/previous flags reflect non-null fields', () {
      final ae = AdjacentEpisodes(next: _meta('n'), previous: _meta('p'));
      expect(ae.hasNext, isTrue);
      expect(ae.hasPrevious, isTrue);
      expect(ae.next!.id, 'n');
      expect(ae.previous!.id, 'p');
    });

    test('only-next variant', () {
      final ae = AdjacentEpisodes(next: _meta('n'));
      expect(ae.hasNext, isTrue);
      expect(ae.hasPrevious, isFalse);
    });

    test('only-previous variant', () {
      final ae = AdjacentEpisodes(previous: _meta('p'));
      expect(ae.hasNext, isFalse);
      expect(ae.hasPrevious, isTrue);
    });
  });

  // ===========================================================
  // loadAdjacentEpisodes: short-circuit without an active queue
  // ===========================================================

  group('loadAdjacentEpisodes', () {
    testWidgets('returns empty AdjacentEpisodes when no play queue is active', (tester) async {
      // Bare provider — no setPlaybackFromPlayQueue() call → isQueueActive = false.
      final playback = PlaybackStateProvider();
      addTearDown(playback.dispose);

      AdjacentEpisodes? result;
      await tester.pumpWidget(
        ChangeNotifierProvider<PlaybackStateProvider>.value(
          value: playback,
          child: _ProbeWidget(metadata: _meta('42'), onResult: (r) => result = r),
        ),
      );
      // Drain the post-frame callback and the awaited service call.
      await tester.pump();
      await tester.pump();

      expect(result, isNotNull);
      expect(result!.hasNext, isFalse);
      expect(result!.hasPrevious, isFalse);
    });

    testWidgets('catches downstream exceptions and returns empty AdjacentEpisodes', (tester) async {
      // PlaybackStateProvider not provided → context.read throws. The service
      // wraps the entire body in try/catch and returns AdjacentEpisodes() so
      // the UI never crashes when the queue subsystem is unavailable.
      AdjacentEpisodes? result;
      await tester.pumpWidget(_ProbeWidget(metadata: _meta('42'), onResult: (r) => result = r));
      await tester.pump();
      await tester.pump();

      expect(result, isNotNull);
      expect(result!.hasNext, isFalse);
      expect(result!.hasPrevious, isFalse);
    });

    testWidgets('preserves an active playlist/collection queue against series rebuild', (tester) async {
      // Reproduces the bug where playing an episode from a Jellyfin playlist
      // had next/prev walking the show's episodes instead of the playlist —
      // [_ensureLocalEpisodeQueue] used to overwrite the launcher-set queue
      // unconditionally. The guard now bails out when contextKey is set to
      // anything other than the seriesId.
      final ep1 = _jfEpisode('ep1', seriesId: 'series-A');
      final ep2 = _jfEpisode('ep2', seriesId: 'series-B');
      final ep3 = _jfEpisode('ep3', seriesId: 'series-A');

      final playback = PlaybackStateProvider();
      addTearDown(playback.dispose);
      playback.setPlaybackFromLocalQueue(
        LocalPlayQueue(
          id: 'jellyfin:playlist-X',
          items: [ep1, ep2, ep3],
          currentIndex: 1,
          backendId: MediaBackend.jellyfin.id,
        ),
        contextKey: 'playlist-X',
      );

      // Stub client returns fake series episodes that *include* ep2 — without
      // the guard, the service would replace the playlist queue with this
      // list and prev/next would point at sibling-X / sibling-Y.
      final client = _RecordingClient(
        seriesEpisodes: [
          _jfEpisode('sibling-X', seriesId: 'series-B'),
          ep2,
          _jfEpisode('sibling-Y', seriesId: 'series-B'),
        ],
      );
      final manager = _StubManager(client);
      final aggregation = DataAggregationService(manager);
      final serverProvider = MultiServerProvider(manager, aggregation);
      addTearDown(serverProvider.dispose);

      AdjacentEpisodes? result;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PlaybackStateProvider>.value(value: playback),
            ChangeNotifierProvider<MultiServerProvider>.value(value: serverProvider),
          ],
          child: _ProbeWidget(metadata: ep2, onResult: (r) => result = r),
        ),
      );
      await tester.pump();
      await tester.pump();

      // Guard short-circuits before the wire fetch.
      expect(client.seriesQueueCalls, isEmpty);
      // Queue items unchanged — still the playlist's three episodes.
      expect(playback.loadedItems.map((e) => e.id), ['ep1', 'ep2', 'ep3']);
      // Prev/next walk the playlist, not the series.
      expect(result, isNotNull);
      expect(result!.next?.id, 'ep3');
      expect(result!.previous?.id, 'ep1');
    });
  });

  // ===========================================================
  // loadAdjacentEpisodes: shuffled same-series queue (#1466)
  // ===========================================================

  group('loadAdjacentEpisodes with a shuffled same-series queue', () {
    // Mirrors JellyfinSequentialLauncher.launchShuffledShow: the full series
    // episode list, locally shuffled, published with contextKey == seriesId.
    // The regression under test: _ensureLocalEpisodeQueue used to rebuild a
    // sequential series queue whenever contextKey == seriesId, so shuffle
    // held for exactly one episode (#1466).
    final ep1 = _jfEpisode('ep1', seriesId: 'series-A');
    final ep2 = _jfEpisode('ep2', seriesId: 'series-A');
    final ep3 = _jfEpisode('ep3', seriesId: 'series-A');
    final ep4 = _jfEpisode('ep4', seriesId: 'series-A');
    final ep5 = _jfEpisode('ep5', seriesId: 'series-A');
    final shuffledOrder = [ep3, ep1, ep5, ep2, ep4];
    const shuffledIds = ['ep3', 'ep1', 'ep5', 'ep2', 'ep4'];

    // Stub server answers with the sequential list, so an (unwanted) queue
    // rebuild is observable both via seriesQueueCalls and via reordered
    // loadedItems.
    (PlaybackStateProvider, _RecordingClient, MultiServerProvider) buildShuffledSession() {
      final playback = PlaybackStateProvider();
      addTearDown(playback.dispose);
      playback.setPlaybackFromLocalQueue(
        LocalPlayQueue(
          id: 'jellyfin:series-A',
          items: shuffledOrder,
          currentIndex: 0,
          shuffled: true,
          backendId: MediaBackend.jellyfin.id,
        ),
        contextKey: 'series-A',
      );
      final client = _RecordingClient(seriesEpisodes: [ep1, ep2, ep3, ep4, ep5]);
      final manager = _StubManager(client);
      final serverProvider = MultiServerProvider(manager, DataAggregationService(manager));
      addTearDown(serverProvider.dispose);
      return (playback, client, serverProvider);
    }

    Future<AdjacentEpisodes?> probe(
      WidgetTester tester,
      PlaybackStateProvider playback,
      MultiServerProvider serverProvider,
      MediaItem metadata,
    ) async {
      AdjacentEpisodes? result;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PlaybackStateProvider>.value(value: playback),
            ChangeNotifierProvider<MultiServerProvider>.value(value: serverProvider),
          ],
          child: _ProbeWidget(metadata: metadata, onResult: (r) => result = r),
        ),
      );
      await tester.pump();
      await tester.pump();
      return result;
    }

    testWidgets('preserves the shuffled order instead of rebuilding sequentially', (tester) async {
      final (playback, client, serverProvider) = buildShuffledSession();

      final result = await probe(tester, playback, serverProvider, ep3);

      expect(client.seriesQueueCalls, isEmpty);
      expect(playback.loadedItems.map((e) => e.id), shuffledIds);
      expect(playback.isShuffleActive, isTrue);
      expect(playback.shuffleContextKey, 'series-A');
      expect(result!.next?.id, 'ep1');
      expect(result.previous, isNull);
    });

    testWidgets('continues the shuffled order after advancing to the next episode', (tester) async {
      final (playback, client, serverProvider) = buildShuffledSession();
      // What _reloadMediaInPlace does when the player swaps to the next item.
      playback.setCurrentItem(ep1);

      final result = await probe(tester, playback, serverProvider, ep1);

      expect(client.seriesQueueCalls, isEmpty);
      expect(playback.isShuffleActive, isTrue);
      expect(result!.next?.id, 'ep5');
      expect(result.previous?.id, 'ep3');
    });

    testWidgets('same-episode clone from a source switch does not clobber the queue', (tester) async {
      final (playback, client, serverProvider) = buildShuffledSession();

      // _switchPlaybackSource reloads with a copyWith clone of the playing
      // item; MediaItem compares by identity, so queue membership misses and
      // only the cursor-globalKey gate keeps the queue alive.
      final result = await probe(tester, playback, serverProvider, ep3.copyWith(viewOffsetMs: 42));

      expect(client.seriesQueueCalls, isEmpty);
      expect(playback.loadedItems.map((e) => e.id), shuffledIds);
      expect(playback.isShuffleActive, isTrue);
      expect(result!.next?.id, 'ep1');
    });

    testWidgets('still builds a sequential series queue when no queue is active', (tester) async {
      // Direct episode tap with no launcher: the preserve gates must not get
      // in the way of the normal series-queue build.
      final playback = PlaybackStateProvider();
      addTearDown(playback.dispose);
      final client = _RecordingClient(seriesEpisodes: [ep1, ep2, ep3, ep4, ep5]);
      final manager = _StubManager(client);
      final serverProvider = MultiServerProvider(manager, DataAggregationService(manager));
      addTearDown(serverProvider.dispose);

      final result = await probe(tester, playback, serverProvider, ep3);

      expect(client.seriesQueueCalls, ['series-A']);
      expect(playback.loadedItems.map((e) => e.id), ['ep1', 'ep2', 'ep3', 'ep4', 'ep5']);
      expect(playback.isShuffleActive, isFalse);
      expect(result!.next?.id, 'ep4');
      expect(result.previous?.id, 'ep2');
    });
  });

  // ===========================================================
  // BACKLOG-B3: windowed episode fetch for long-running series
  // ===========================================================

  group('windowed episode fetch (BACKLOG-B3)', () {
    Future<AdjacentEpisodes?> probeWith(
      WidgetTester tester,
      PlaybackStateProvider playback,
      _RecordingWindowClient client,
      MediaItem metadata,
    ) async {
      final manager = _StubManager(client);
      final serverProvider = MultiServerProvider(manager, DataAggregationService(manager));
      addTearDown(serverProvider.dispose);
      AdjacentEpisodes? result;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PlaybackStateProvider>.value(value: playback),
            ChangeNotifierProvider<MultiServerProvider>.value(value: serverProvider),
          ],
          child: _ProbeWidget(metadata: metadata, onResult: (r) => result = r),
        ),
      );
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('large series: fetches a window instead of the whole series', (tester) async {
      // 1 regular season, 100 episodes — well over the windowing threshold.
      final seasons = [_jfSeason(1, childCount: 100)];
      // Episode 50 → estimated position 49 → window [29, 69] (41 items).
      final current = _jfEpisodeAt('ep-50', seriesId: 'series-A', season: 1, episode: 50);

      final client = _RecordingWindowClient(
        seasons: seasons,
        fullSeriesEpisodes: const [], // must not be used
        pageFetcher: (start, size) {
          final items = [
            for (var i = start; i < start + size && i < 100; i++)
              _jfEpisodeAt('ep-${i + 1}', seriesId: 'series-A', season: 1, episode: i + 1),
          ];
          return LibraryPage<MediaItem>(items: items, totalCount: 100, offset: start);
        },
      );

      final playback = PlaybackStateProvider();
      addTearDown(playback.dispose);

      final result = await probeWith(tester, playback, client, current);

      expect(client.seriesQueueCalls, isEmpty, reason: 'should never fall back to the complete-list fetch');
      // Initial window (start 29, size 41) covers up to episode 70; reachable
      // total from here is 71 (100 - 29), so a second call background-fills
      // the remaining 30 episodes (71-41) before pumpAndSettle returns.
      expect(client.windowCalls, [(start: 29, size: 41), (start: 70, size: 200)]);
      expect(playback.loadedItems.first.id, 'ep-30');
      expect(playback.loadedItems.last.id, 'ep-100');
      expect(result!.next?.id, 'ep-51');
      expect(result.previous?.id, 'ep-49');
      expect(playback.queueStillLoading, isFalse, reason: 'background fill should have completed by pumpAndSettle');
      expect(playback.queueTotalCount, 71);
      expect(playback.loadedItems.length, 71);
    });

    testWidgets('small series: falls back to the complete-list fetch unchanged', (tester) async {
      final seasons = [_jfSeason(1, childCount: 10)]; // at the... under the threshold (60)
      final fullList = [
        for (var i = 1; i <= 10; i++) _jfEpisodeAt('ep-$i', seriesId: 'series-A', season: 1, episode: i),
      ];
      final current = fullList[4]; // ep-5

      final client = _RecordingWindowClient(
        seasons: seasons,
        fullSeriesEpisodes: fullList,
        pageFetcher: (start, size) => throw StateError('windowed fetch should not be called for a short series'),
      );

      final playback = PlaybackStateProvider();
      addTearDown(playback.dispose);

      final result = await probeWith(tester, playback, client, current);

      expect(client.windowCalls, isEmpty);
      expect(client.seriesQueueCalls, ['series-A']);
      expect(playback.loadedItems.length, 10);
      expect(result!.next?.id, 'ep-6');
      expect(result.previous?.id, 'ep-4');
    });

    testWidgets('estimate misses the window: falls back to the complete-list fetch', (tester) async {
      final seasons = [_jfSeason(1, childCount: 100)];
      final current = _jfEpisodeAt('ep-50', seriesId: 'series-A', season: 1, episode: 50);
      final fullList = [
        for (var i = 1; i <= 100; i++) _jfEpisodeAt('ep-$i', seriesId: 'series-A', season: 1, episode: i),
      ];

      final client = _RecordingWindowClient(
        seasons: seasons,
        fullSeriesEpisodes: fullList,
        // Simulates a badly-off estimate (e.g. a cluster of Specials shifting
        // true position well past this window): the returned page doesn't
        // contain 'ep-50' at all.
        pageFetcher: (start, size) {
          final items = [
            for (var i = 0; i < size; i++) _jfEpisodeAt('other-$i', seriesId: 'series-A', season: 1, episode: 1000 + i),
          ];
          return LibraryPage<MediaItem>(items: items, totalCount: 100, offset: start);
        },
      );

      final playback = PlaybackStateProvider();
      addTearDown(playback.dispose);

      final result = await probeWith(tester, playback, client, current);

      expect(client.windowCalls, isNotEmpty, reason: 'should have tried windowing first');
      expect(client.seriesQueueCalls, ['series-A'], reason: 'then fallen back to the complete-list fetch');
      expect(playback.loadedItems.length, 100);
      expect(result!.next?.id, 'ep-51');
      expect(result.previous?.id, 'ep-49');
    });

    testWidgets('background fill loads the rest of the reachable range and clears queueStillLoading', (tester) async {
      final seasons = [_jfSeason(1, childCount: 100)];
      // Episode 1 → estimated position 0 → window [0, 20] (21 items), leaving
      // 79 more to background-fill (reachable total = 100 - 0 = 100).
      final current = _jfEpisodeAt('ep-1', seriesId: 'series-A', season: 1, episode: 1);

      final client = _RecordingWindowClient(
        seasons: seasons,
        fullSeriesEpisodes: const [],
        pageFetcher: (start, size) {
          final items = [
            for (var i = start; i < start + size && i < 100; i++)
              _jfEpisodeAt('ep-${i + 1}', seriesId: 'series-A', season: 1, episode: i + 1),
          ];
          return LibraryPage<MediaItem>(items: items, totalCount: 100, offset: start);
        },
      );

      final playback = PlaybackStateProvider();
      addTearDown(playback.dispose);

      await probeWith(tester, playback, client, current);

      expect(playback.queueStillLoading, isFalse);
      expect(playback.loadedItems.length, 100);
      expect(playback.loadedItems.last.id, 'ep-100');
      expect(playback.queueTotalCount, 100);
      // Initial window (size 21) + one background-fill page covering the rest.
      expect(client.windowCalls.length, greaterThan(1));
    });
  });
}
