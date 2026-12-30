import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/models/trackers/tracker_context.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/ids.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/media_server_client.dart';
import 'package:scrunchee/media/server_capabilities.dart';
import 'package:scrunchee/providers/discover_watched_cache.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/hide_watched_scope.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/services/scrob/scrob_client.dart';
import 'package:scrunchee/services/scrunch_sync_client.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/trackers/tracker.dart';
import 'package:scrunchee/services/trackers/tracker_settings.dart';
import 'package:scrunchee/services/watch_state/watch_state_service.dart';

import '../test_helpers/prefs.dart';

DiscoverMediaItem _discoverItem(int tmdbId, {DiscoverMediaKind mediaType = DiscoverMediaKind.movie}) =>
    DiscoverMediaItem(
      tmdbId: tmdbId,
      title: 'title-$tmdbId',
      mediaType: mediaType,
      requestStatus: RequestStatus.notRequested,
      source: DiscoverSource.seerr,
    );

MediaItem _libraryItem(String id, {int? viewCount}) => MediaItem(
  id: id,
  backend: MediaBackend.plex,
  kind: MediaKind.movie,
  title: id,
  serverId: 'server_1',
  serverName: 'Server',
  viewCount: viewCount,
);

class _FakeJellyfinClient implements MediaServerClient, TmdbLookupClient {
  final Map<int, MediaItem> index;
  int callCount = 0;
  _FakeJellyfinClient(this.index);

  @override
  ServerId get serverId => ServerId('server_1');
  @override
  String? get serverName => 'Server';
  @override
  MediaBackend get backend => MediaBackend.jellyfin;
  @override
  ServerCapabilities get capabilities => ServerCapabilities.jellyfin;

  @override
  Future<MediaItem?> findByTmdbId(int tmdbId, {required bool isShow}) async {
    callCount++;
    return index[tmdbId];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A default tracker (Feature 42 / BACKLOG-AA34) that records marks and can
/// be told to refuse some.
class _FakeDefaultTracker implements Tracker, WatchedListTracker {
  TrackerWatchedIds watched;
  final Set<int> refuse;
  final List<int> marked = [];
  _FakeDefaultTracker({this.watched = const TrackerWatchedIds(), this.refuse = const {}});

  @override
  String get name => 'fake';
  @override
  bool supports(TrackerContext ctx) => true;
  @override
  Future<TrackerWatchedIds> fetchWatchedIds() async => watched;
  @override
  Future<void> markWatched(TrackerContext ctx) async {
    final id = ctx.external.tmdb!;
    if (refuse.contains(id)) throw StateError('refused');
    marked.add(id);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeJellyfinClient client;
  late DiscoverWatchedCache cache;

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();

    client = _FakeJellyfinClient({1: _libraryItem('a', viewCount: 1), 2: _libraryItem('b', viewCount: 0)});
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    final multiServer = MultiServerProvider(manager, DataAggregationService(manager));
    cache = DiscoverWatchedCache(multiServer);
  });

  test('isWatched returns null before resolving, then the real answer after', () async {
    expect(cache.isWatched(1, isShow: false), isNull);
    await Future<void>.delayed(Duration.zero);
    expect(cache.isWatched(1, isShow: false), isTrue);
  });

  test('unmatched tmdbId resolves to false (not in library)', () async {
    cache.isWatched(999, isShow: false);
    await Future<void>.delayed(Duration.zero);
    expect(cache.isWatched(999, isShow: false), isFalse);
  });

  test('a resolved id is never looked up again', () async {
    cache.isWatched(1, isShow: false);
    await Future<void>.delayed(Duration.zero);
    cache.isWatched(1, isShow: false);
    cache.isWatched(1, isShow: false);
    await Future<void>.delayed(Duration.zero);
    expect(client.callCount, 1);
  });

  // UI-04: Discovery shows a title the library has as available, from the same lookup.
  test('isInLibrary shares the watched lookup: null, then whether a server has the title', () async {
    expect(cache.isInLibrary(2, isShow: false), isNull);
    expect(cache.isInLibrary(999, isShow: false), isNull);
    await Future<void>.delayed(Duration.zero);
    expect(cache.isInLibrary(2, isShow: false), isTrue, reason: 'in the library, unwatched');
    expect(cache.isInLibrary(999, isShow: false), isFalse);
    expect(cache.isWatched(2, isShow: false), isFalse);
    expect(client.callCount, 2, reason: 'one lookup per title, shared with isWatched');
  });

  test('a mark made before the library lookup answers is not overwritten by it', () async {
    expect(cache.isInLibrary(2, isShow: false), isNull);
    cache.applyMark(const WatchMark(tmdbId: 2, isShow: false, watched: true, origin: WatchOrigin.discovery));
    await Future<void>.delayed(Duration.zero);
    expect(cache.isWatched(2, isShow: false), isTrue);
    expect(cache.isInLibrary(2, isShow: false), isTrue);
  });

  test('notifies listeners once a lookup resolves', () async {
    var notified = 0;
    cache.addListener(() => notified++);
    cache.isWatched(1, isShow: false);
    await Future<void>.delayed(Duration.zero);
    expect(notified, 1);
  });

  group('filterWatchedDiscoverItems', () {
    test('returns items unchanged when hideWatchedContent is off (default)', () {
      final items = [_discoverItem(1)];
      expect(filterWatchedDiscoverItems(items, cache), items);
    });

    test('drops only items already resolved as watched', () async {
      await SettingsService.instance.write(SettingsService.hideWatchedContent, true);
      cache.isWatched(1, isShow: false);
      await Future<void>.delayed(Duration.zero);

      final items = [_discoverItem(1), _discoverItem(2), _discoverItem(3)];
      // id 1 is resolved+watched -> dropped. id 2/3 unresolved -> kept (id 2
      // will resolve to unwatched anyway; id 3 has no library match).
      expect(filterWatchedDiscoverItems(items, cache).map((i) => i.tmdbId), [2, 3]);
    });

    test('drops marked-watched titles even with hideWatchedContent off', () {
      cache.applyMark(const WatchMark(tmdbId: 3, isShow: false, watched: true, origin: WatchOrigin.discovery));
      final items = [_discoverItem(1), _discoverItem(3), _discoverItem(3, mediaType: DiscoverMediaKind.tv)];
      // Only the movie with id 3 was marked; the show sharing its TMDB id stays.
      expect(filterWatchedDiscoverItems(items, cache).map((i) => (i.tmdbId, i.mediaType)), [
        (1, DiscoverMediaKind.movie),
        (3, DiscoverMediaKind.tv),
      ]);
    });

    test('marking unwatched brings the title back', () {
      cache.applyMark(const WatchMark(tmdbId: 3, isShow: false, watched: true, origin: WatchOrigin.discovery));
      cache.applyMark(const WatchMark(tmdbId: 3, isShow: false, watched: false, origin: WatchOrigin.discovery));
      expect(filterWatchedDiscoverItems([_discoverItem(3)], cache).map((i) => i.tmdbId), [3]);
    });
  });

  // Real bug (2026-10-15): a library Mark as Watched joined Discovery's own
  // marked-watched list — saved to the plugin as a Discovery mark, and
  // hiding the title from Discovery regardless of Hide Watched Content.
  test('a library mark is not saved as a Discovery mark', () async {
    final manager = MultiServerManager();
    final multiServer = MultiServerProvider(manager, DataAggregationService(manager));
    final cache = DiscoverWatchedCache(multiServer, profileId: 'p1');
    cache.applyMark(const WatchMark(tmdbId: 8, isShow: false, watched: true, origin: WatchOrigin.library));
    await Future<void>.delayed(Duration.zero);

    expect(cache.isMarkedWatched(8, isShow: false), isFalse);
    expect(cache.isHiddenFromDiscovery(8, isShow: false), isFalse);
    // Still shows as watched straight away (badge, menu offers Unwatch).
    expect(cache.isWatched(8, isShow: false), isTrue);
    expect(SettingsService.instance.read(SettingsService.discoverMarkedWatchedForProfile('p1')), isEmpty);
  });

  test('unwatching in the library takes a Discovery mark off the list', () async {
    final manager = MultiServerManager();
    final multiServer = MultiServerProvider(manager, DataAggregationService(manager));
    final cache = DiscoverWatchedCache(multiServer, profileId: 'p1');
    cache.applyMark(const WatchMark(tmdbId: 9, isShow: true, watched: true, origin: WatchOrigin.discovery));
    cache.applyMark(const WatchMark(tmdbId: 9, isShow: true, watched: false, origin: WatchOrigin.library));
    await Future<void>.delayed(Duration.zero);
    expect(cache.isMarkedWatched(9, isShow: true), isFalse);
  });

  test('marks persist per profile across cache instances', () async {
    final manager = MultiServerManager();
    final multiServer = MultiServerProvider(manager, DataAggregationService(manager));
    final first = DiscoverWatchedCache(multiServer, profileId: 'p1');
    first.applyMark(const WatchMark(tmdbId: 7, isShow: true, watched: true, origin: WatchOrigin.discovery));
    await Future<void>.delayed(Duration.zero);

    final reopened = DiscoverWatchedCache(multiServer, profileId: 'p1');
    expect(reopened.isMarkedWatched(7, isShow: true), isTrue);
    expect(reopened.isWatched(7, isShow: true), isTrue);
    expect(DiscoverWatchedCache(multiServer, profileId: 'p2').isMarkedWatched(7, isShow: true), isFalse);
  });

  group('scrob and Not interested (Feature 46)', () {
    late List<http.Request> scrobCalls;
    late int dropStatus;

    ScrobClient fakeScrob() => ScrobClient(
      baseUrl: 'http://scrob.test',
      apiKey: 'k',
      httpClient: MockClient((request) async {
        scrobCalls.add(request);
        if (request.url.path.endsWith('/history/watched-ids')) {
          return http.Response(
            jsonEncode({
              'movies': [10],
              'shows': [20],
              'dropped_movies': [30],
              'dropped_shows': [],
            }),
            200,
          );
        }
        return http.Response('{}', dropStatus);
      }),
    );

    late DiscoverWatchedCache scrobCache;

    setUp(() async {
      scrobCalls = [];
      dropStatus = 200;
      final manager = MultiServerManager();
      scrobCache = DiscoverWatchedCache(
        MultiServerProvider(manager, DataAggregationService(manager)),
        profileId: 'p1',
        scrobClient: fakeScrob,
      );
      await Future<void>.delayed(Duration.zero);
    });

    test('scrob watched and dropped titles hide; badge sees scrob watched', () {
      final items = [
        _discoverItem(10),
        _discoverItem(20, mediaType: DiscoverMediaKind.tv),
        _discoverItem(30),
        _discoverItem(40),
      ];
      expect(filterWatchedDiscoverItems(items, scrobCache).map((i) => i.tmdbId), [40]);
      expect(scrobCache.isWatched(20, isShow: true), isTrue);
      expect(scrobCache.isNotInterested(30, isShow: false), isTrue);
    });

    test('unwatching a scrob-watched title brings it back', () {
      scrobCache.applyMark(const WatchMark(tmdbId: 10, isShow: false, watched: false, origin: WatchOrigin.discovery));
      expect(filterWatchedDiscoverItems([_discoverItem(10)], scrobCache).map((i) => i.tmdbId), [10]);
    });

    test('Not interested hides, drops in scrob and persists; Undo reverses all three', () async {
      final ok = await scrobCache.setNotInterested(50, isShow: true, notInterested: true);
      expect(ok, isTrue);
      expect(scrobCache.isHiddenFromDiscovery(50, isShow: true), isTrue);
      expect(scrobCalls.last.method, 'POST');
      expect(scrobCalls.last.url.path, '/api/proxy/history/drop/show');
      expect(SettingsService.instance.read(SettingsService.discoverNotInterestedForProfile('p1')), contains('s:50'));

      await scrobCache.setNotInterested(50, isShow: true, notInterested: false);
      expect(scrobCache.isHiddenFromDiscovery(50, isShow: true), isFalse);
      expect(scrobCalls.last.method, 'DELETE');
      expect(SettingsService.instance.read(SettingsService.discoverNotInterestedForProfile('p1')), isEmpty);
    });

    test('Undo also clears a drop scrob reported', () async {
      await scrobCache.setNotInterested(30, isShow: false, notInterested: false);
      expect(scrobCache.isHiddenFromDiscovery(30, isShow: false), isFalse);
    });

    test('a failed scrob drop still hides locally and reports false', () async {
      dropStatus = 500;
      final ok = await scrobCache.setNotInterested(60, isShow: false, notInterested: true);
      expect(ok, isFalse);
      expect(scrobCache.isHiddenFromDiscovery(60, isShow: false), isTrue);
    });
  });

  test('Not interested works with no scrob at all', () async {
    final ok = await cache.setNotInterested(70, isShow: false, notInterested: true);
    expect(ok, isTrue);
    expect(filterWatchedDiscoverItems([_discoverItem(70)], cache), isEmpty);
  });

  group('hide-watched scope and hide everywhere (BACKLOG-AA28)', () {
    late DiscoverWatchedCache profileCache;

    setUp(() async {
      final manager = MultiServerManager()..debugRegisterClientForTesting(client);
      profileCache = DiscoverWatchedCache(
        MultiServerProvider(manager, DataAggregationService(manager)),
        profileId: 'p1',
      );
      profileCache.isWatched(1, isShow: false);
      await Future<void>.delayed(Duration.zero);
    });

    test('the old global switch is the default scope (on = both)', () async {
      expect(activeHideWatchedScope(profileId: 'p1'), WatchStateScope.off);
      await SettingsService.instance.write(SettingsService.hideWatchedContent, true);
      expect(activeHideWatchedScope(profileId: 'p1'), WatchStateScope.both);
    });

    test('Library only keeps library-watched titles in Discovery rows', () async {
      await SettingsService.instance.write(hideWatchedScopePref('p1'), WatchStateScope.library);
      expect(filterWatchedDiscoverItems([_discoverItem(1)], profileCache).map((i) => i.tmdbId), [1]);
      await SettingsService.instance.write(hideWatchedScopePref('p1'), WatchStateScope.discovery);
      expect(filterWatchedDiscoverItems([_discoverItem(1)], profileCache), isEmpty);
    });

    test('Search keeps turned-down and watched titles by default', () async {
      profileCache.applyMark(const WatchMark(tmdbId: 3, isShow: false, watched: true, origin: WatchOrigin.discovery));
      await profileCache.setNotInterested(4, isShow: false, notInterested: true);
      final items = [_discoverItem(1), _discoverItem(3), _discoverItem(4), _discoverItem(5)];
      expect(filterDiscoverSearchResults(items, profileCache).map((i) => i.tmdbId), [1, 3, 4, 5]);
      expect(profileCache.notInterestedLocked, isFalse);
    });

    test('hide everywhere drops them from Search too, and locks the way back', () async {
      profileCache.applyMark(const WatchMark(tmdbId: 3, isShow: false, watched: true, origin: WatchOrigin.discovery));
      await profileCache.setNotInterested(4, isShow: false, notInterested: true);
      final items = [_discoverItem(1), _discoverItem(3), _discoverItem(4), _discoverItem(5)];

      await SettingsService.instance.write(hideNotInterestedEverywherePref('p1'), true);
      expect(filterDiscoverSearchResults(items, profileCache).map((i) => i.tmdbId), [1, 3, 5]);
      expect(profileCache.notInterestedLocked, isTrue);

      await SettingsService.instance.write(hideWatchedScopePref('p1'), WatchStateScope.discovery);
      // 1 is library-watched, 3 marked watched.
      expect(filterDiscoverSearchResults(items, profileCache).map((i) => i.tmdbId), [5]);
    });
  });

  group('plugin-saved lists (BACKLOG-AA27)', () {
    late Map<String, Set<String>> server;
    late List<Map<String, dynamic>> posts;
    late int status;

    ScrunchSyncClient fakePlugin() => ScrunchSyncClient(
      baseUrl: 'http://jf.test',
      accessToken: 't',
      deviceId: 'd',
      httpClient: MockClient((request) async {
        if (status != 200) return http.Response('', status);
        if (request.method == 'POST') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          posts.add(body);
          for (final c in (body['Changes'] as List).cast<Map<String, dynamic>>()) {
            final list = server[c['List']]!;
            c['Remove'] == true ? list.remove(c['Key']) : list.add(c['Key'] as String);
          }
        }
        return http.Response(
          jsonEncode({
            'NotInterested': [
              for (final k in server['notInterested']!) {'Key': k, 'Title': ''},
            ],
            'MarkedWatched': [
              for (final k in server['markedWatched']!) {'Key': k, 'Title': ''},
            ],
          }),
          200,
        );
      }),
    );

    DiscoverWatchedCache build() {
      final manager = MultiServerManager();
      return DiscoverWatchedCache(
        MultiServerProvider(manager, DataAggregationService(manager)),
        profileId: 'p1',
        hiddenTitlesClient: fakePlugin,
      );
    }

    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    setUp(() {
      server = {'notInterested': {}, 'markedWatched': {}};
      posts = [];
      status = 200;
    });

    test('the first sync uploads what the device already has', () async {
      await SettingsService.instance.write(SettingsService.discoverNotInterestedForProfile('p1'), ['m:1']);
      await SettingsService.instance.write(SettingsService.discoverMarkedWatchedForProfile('p1'), ['s:2']);
      final c = build();
      await c.syncHiddenTitles();
      expect(server['notInterested'], {'m:1'});
      expect(server['markedWatched'], {'s:2'});
      expect(SettingsService.instance.read(SettingsService.discoverHiddenSyncedForProfile('p1')), isTrue);
      c.dispose();
    });

    test('each change is saved with its title; the queue empties', () async {
      final c = build();
      await c.syncHiddenTitles();
      await c.setNotInterested(5, isShow: true, notInterested: true, title: 'Show Five');
      await settle();
      expect(server['notInterested'], {'s:5'});
      final change = (posts.last['Changes'] as List).single as Map<String, dynamic>;
      expect(change['Title'], 'Show Five');
      expect(SettingsService.instance.read(SettingsService.discoverHiddenPendingForProfile('p1')), isEmpty);

      c.applyMark(const WatchMark(tmdbId: 6, isShow: false, watched: true, origin: WatchOrigin.discovery));
      await settle();
      expect(server['markedWatched'], {'m:6'});
      c.dispose();
    });

    test('the plugin wins: a removal made elsewhere shows the title again', () async {
      server['notInterested']!.add('m:7');
      server['markedWatched']!.add('m:8');
      final c = build();
      await c.syncHiddenTitles();
      expect(c.isNotInterested(7, isShow: false), isTrue);
      expect(c.isMarkedWatched(8, isShow: false), isTrue);

      // The admin removes both on the plugin's page.
      server['notInterested']!.clear();
      server['markedWatched']!.clear();
      await c.syncHiddenTitles();
      expect(c.isNotInterested(7, isShow: false), isFalse);
      expect(c.isMarkedWatched(8, isShow: false), isFalse);
      expect(SettingsService.instance.read(SettingsService.discoverNotInterestedForProfile('p1')), isEmpty);
      c.dispose();
    });

    test('offline: changes queue and go up on the next sync', () async {
      final c = build();
      await c.syncHiddenTitles();
      status = 503;
      await c.setNotInterested(9, isShow: false, notInterested: true);
      await settle();
      expect(server['notInterested'], isEmpty);
      expect(SettingsService.instance.read(SettingsService.discoverHiddenPendingForProfile('p1')), hasLength(1));
      expect(c.isNotInterested(9, isShow: false), isTrue, reason: 'still hidden locally');

      status = 200;
      await c.syncHiddenTitles();
      expect(server['notInterested'], {'m:9'});
      expect(SettingsService.instance.read(SettingsService.discoverHiddenPendingForProfile('p1')), isEmpty);
      c.dispose();
    });

    test('no plugin: local lists only, queue dropped, upload deferred', () async {
      status = 404;
      // A change queued in an earlier session is dropped, not kept forever.
      await SettingsService.instance.write(SettingsService.discoverHiddenPendingForProfile('p1'), [
        'notInterested|+|m:11|',
      ]);
      final c = build();
      await c.syncHiddenTitles();
      expect(SettingsService.instance.read(SettingsService.discoverHiddenPendingForProfile('p1')), isEmpty);
      await c.setNotInterested(10, isShow: false, notInterested: true);
      await settle();
      expect(c.isNotInterested(10, isShow: false), isTrue);
      expect(SettingsService.instance.read(SettingsService.discoverHiddenPendingForProfile('p1')), isEmpty);
      expect(SettingsService.instance.read(SettingsService.discoverHiddenSyncedForProfile('p1')), isFalse);

      // The plugin gets installed later: the next session's first sync
      // uploads the list.
      c.dispose();
      status = 200;
      final next = build();
      await next.syncHiddenTitles();
      expect(server['notInterested'], {'m:10'});
      next.dispose();
    });
  });

  group('default tracker (Feature 42 / BACKLOG-AA34)', () {
    late _FakeDefaultTracker tracker;
    Tracker? current;

    DiscoverWatchedCache build() {
      final manager = MultiServerManager();
      return DiscoverWatchedCache(
        MultiServerProvider(manager, DataAggregationService(manager)),
        profileId: 'p1',
        defaultTracker: () => current,
      );
    }

    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    setUp(() {
      tracker = _FakeDefaultTracker(
        watched: const TrackerWatchedIds(movies: {10}, shows: {20}),
      );
      current = tracker;
    });

    test("the default's watched list hides titles and counts as watched", () async {
      final c = build();
      await settle();
      expect(c.isHiddenFromDiscovery(10, isShow: false), isTrue);
      expect(c.isHiddenFromDiscovery(20, isShow: true), isTrue);
      expect(c.isHiddenFromDiscovery(20, isShow: false), isFalse);
      expect(c.isWatched(10, isShow: false), isTrue);
      c.dispose();
    });

    test('a Discovery mark hides the title without joining the device list', () async {
      final c = build();
      await settle();
      c.applyMark(const WatchMark(tmdbId: 5, isShow: false, watched: true, origin: WatchOrigin.discovery));
      expect(c.isHiddenFromDiscovery(5, isShow: false), isTrue);
      expect(c.isMarkedWatched(5, isShow: false), isFalse);
      expect(SettingsService.instance.read(SettingsService.discoverMarkedWatchedForProfile('p1')), isEmpty);
      c.applyMark(const WatchMark(tmdbId: 10, isShow: false, watched: false, origin: WatchOrigin.library));
      expect(c.isHiddenFromDiscovery(10, isShow: false), isFalse);
      c.dispose();
    });

    test('picking a default moves the old list in; refused titles stay for a retry', () async {
      current = null;
      await SettingsService.instance.write(SettingsService.discoverMarkedWatchedForProfile('p1'), [
        'm:1',
        's:2',
        'm:3',
      ]);
      final c = build();
      await settle();
      tracker = _FakeDefaultTracker(refuse: {3});
      current = tracker;

      expect(await c.useDefaultTracker(), 2);
      expect(tracker.marked, unorderedEquals([1, 2]));
      expect(SettingsService.instance.read(SettingsService.discoverMarkedWatchedForProfile('p1')), ['m:3']);
      // Moved titles stay hidden through the tracker's list.
      expect(c.isHiddenFromDiscovery(1, isShow: false), isTrue);
      expect(c.isHiddenFromDiscovery(2, isShow: true), isTrue);
      expect(c.isHiddenFromDiscovery(3, isShow: false), isTrue);
      c.dispose();
    });

    test('no default: nothing moves and Discovery keeps its own list', () async {
      current = null;
      final c = build();
      await settle();
      expect(await c.migrateToDefaultTracker(), 0);
      c.applyMark(const WatchMark(tmdbId: 5, isShow: false, watched: true, origin: WatchOrigin.discovery));
      expect(c.isMarkedWatched(5, isShow: false), isTrue);
      c.dispose();
    });
  });
}
