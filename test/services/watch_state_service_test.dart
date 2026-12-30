import 'dart:convert';
import 'package:scrunchee/media/ids.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/media_server_client.dart';
import 'package:scrunchee/models/trackers/tracker_context.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/trackers/simkl/simkl_tracker.dart';
import 'package:scrunchee/services/trackers/tracker.dart';
import 'package:scrunchee/services/trackers/tracker_constants.dart';
import 'package:scrunchee/services/trackers/tracker_exceptions.dart';
import 'package:scrunchee/services/trackers/tracker_registry.dart';
import 'package:scrunchee/services/trackers/tracker_settings.dart';
import 'package:scrunchee/services/watch_state/watch_state_service.dart';
import 'package:scrunchee/services/trakt/trakt_tracker.dart';

import '../test_helpers/prefs.dart';
import 'package:scrunchee/services/trackers/tracker_coordinator.dart';
import 'package:scrunchee/services/trackers/tracker_session.dart';
import 'package:scrunchee/utils/external_ids.dart';

class _FakeMediaServerClient implements MediaServerClient {
  @override
  final ServerId serverId;
  @override
  String? get serverName => null;

  final Map<String, ExternalIds> externalIdsByItem;
  final Map<String, List<MediaItem>> descendantsByParent;
  final List<String> externalIdCalls = [];
  final List<String> descendantCalls = [];

  @override
  final double watchedThreshold;

  _FakeMediaServerClient({
    ServerId? serverId,
    required this.externalIdsByItem,
    required this.descendantsByParent,
    this.watchedThreshold = 0.9,
  }) : serverId = serverId ?? ServerId('server-1');

  @override
  MediaBackend get backend => MediaBackend.plex;

  @override
  Future<ExternalIds> fetchExternalIds(String itemId) async {
    externalIdCalls.add(itemId);
    return externalIdsByItem[itemId] ?? const ExternalIds();
  }

  @override
  Future<List<MediaItem>> fetchPlayableDescendants(String parentId) async {
    descendantCalls.add(parentId);
    return descendantsByParent[parentId] ?? const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MediaItem _season() => MediaItem(
  id: 'season-1',
  backend: MediaBackend.plex,
  kind: MediaKind.season,
  title: 'Season 1',
  serverId: ServerId('server-1'),
  libraryId: 'lib-1',
  index: 1,
  parentId: 'show-1',
);

MediaItem _episode(int number, {int season = 1}) => MediaItem(
  id: 'episode-$season-$number',
  backend: MediaBackend.plex,
  kind: MediaKind.episode,
  title: 'Episode $number',
  serverId: ServerId('server-1'),
  libraryId: 'lib-1',
  parentIndex: season,
  index: number,
);

MediaItem _movie() => MediaItem(
  id: 'movie-1',
  backend: MediaBackend.plex,
  kind: MediaKind.movie,
  title: 'Movie 1',
  serverId: ServerId('server-1'),
  libraryId: 'lib-1',
);

TrackerSession _simklSession() {
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return TrackerSession(accessToken: 'token', createdAt: now);
}

/// Configurable stand-in tracker. Uses a real [TrackerService] value so the
/// real per-profile settings gate it.
class _FakeTracker extends TrackerBase {
  @override
  final TrackerService service;
  @override
  final String displayName;
  @override
  final Set<TrackerCapability> capabilities;
  @override
  final bool prefersWholeShow;
  @override
  bool isConnected;
  Object? Function(TrackerContext ctx)? failWith;
  Duration delay;
  final List<(String, TrackerContext)> calls = [];

  _FakeTracker(
    this.service, {
    String? displayName,
    this.capabilities = const {TrackerCapability.watchState, TrackerCapability.scrobble},
    this.prefersWholeShow = true,
    this.isConnected = true,
    this.delay = Duration.zero,
  }) : displayName = displayName ?? service.name;

  @override
  String get name => displayName;

  Future<void> _record(String op, TrackerContext ctx) async {
    calls.add((op, ctx));
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    final error = failWith?.call(ctx);
    if (error != null) throw error;
  }

  @override
  Future<void> markWatched(TrackerContext ctx) => _record('watched', ctx);

  @override
  Future<void> markUnwatched(TrackerContext ctx) => _record('unwatched', ctx);
}

class _FakeLiveTracker extends _FakeTracker implements LiveScrobbler {
  final List<String> events = [];
  _FakeLiveTracker(super.service);

  @override
  Future<void> startPlayback(MediaItem metadata, MediaServerClient client, {bool isLive = false}) async =>
      events.add('start:${metadata.id}');
  @override
  void updatePosition(Duration position) => events.add('pos:${position.inSeconds}');
  @override
  void updateDuration(Duration duration) => events.add('dur:${duration.inSeconds}');
  @override
  Future<void> pausePlayback() async => events.add('pause');
  @override
  Future<void> resumePlayback() async => events.add('resume');
  @override
  Future<void> stopPlayback() async => events.add('stop');
  @override
  void cancelInFlight() => events.add('cancel');
}

Future<void> _setScope(TrackerService service, WatchStateScope scope) =>
    SettingsService.instance.write(TrackerSettings.watchScopePref(service), scope);

Future<void> _setScrobble(TrackerService service, bool on) =>
    SettingsService.instance.write(TrackerSettings.capabilityPref(service, TrackerCapability.scrobble), on);

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    TrackerSettings.activeProfileId = null;
  });

  tearDown(() {
    TrackerRegistry.debugOverride(null);
    TrackerCoordinator.instance.cancelInFlight();
  });

  group('TrackerSettings', () {
    test('new capabilities start off; legacy toggles carry over', () async {
      expect(TrackerSettings.watchScope(TrackerService.scrob), WatchStateScope.off);
      expect(TrackerSettings.isEnabled(TrackerService.scrob, TrackerCapability.scrobble), isFalse);
      // enableSimklScrobble defaults on, and gated both scrobble and manual marks.
      expect(TrackerSettings.isEnabled(TrackerService.simkl, TrackerCapability.scrobble), isTrue);
      expect(TrackerSettings.watchScope(TrackerService.simkl), WatchStateScope.library);
      expect(TrackerSettings.watchScope(TrackerService.trakt), WatchStateScope.off);
      await SettingsService.instance.write(SettingsService.enableTraktWatchedSync, true);
      expect(TrackerSettings.watchScope(TrackerService.trakt), WatchStateScope.library);
    });

    test('per-profile values are separate', () async {
      TrackerSettings.activeProfileId = 'p1';
      await SettingsService.instance.write(
        TrackerSettings.watchScopePref(TrackerService.scrob, profileId: 'p1'),
        WatchStateScope.discovery,
      );
      expect(TrackerSettings.watchScope(TrackerService.scrob), WatchStateScope.discovery);
      TrackerSettings.activeProfileId = 'p2';
      expect(TrackerSettings.watchScope(TrackerService.scrob), WatchStateScope.off);
    });

    test('WatchStateScope.covers', () {
      expect(WatchStateScope.library.covers(WatchOrigin.discovery), isFalse);
      expect(WatchStateScope.discovery.covers(WatchOrigin.discovery), isTrue);
      expect(WatchStateScope.both.covers(WatchOrigin.library), isTrue);
      expect(WatchStateScope.off.covers(WatchOrigin.library), isFalse);
    });
  });

  group('WatchStateService.markTrackers (Discovery titles)', () {
    test('only trackers whose scope covers Discovery get the mark, as a whole show', () async {
      final scrob = _FakeTracker(TrackerService.scrob);
      final trakt = _FakeTracker(TrackerService.trakt);
      await _setScope(TrackerService.scrob, WatchStateScope.discovery);
      await _setScope(TrackerService.trakt, WatchStateScope.library);
      final service = WatchStateService(trackers: [scrob, trakt]);

      final outcomes = await service.markTrackers(TrackerContext.fromTmdb(1399, isShow: true), watched: true);

      expect(outcomes.map((o) => o.displayName), ['scrob']);
      expect(outcomes.single.status, WatchServiceStatus.done);
      expect(scrob.calls.single.$2.isShow, isTrue);
      expect(scrob.calls.single.$2.external.tmdb, 1399);
      expect(trakt.calls, isEmpty);
    });

    test('a disconnected tracker is skipped entirely', () async {
      final scrob = _FakeTracker(TrackerService.scrob, isConnected: false);
      await _setScope(TrackerService.scrob, WatchStateScope.both);
      final outcomes = await WatchStateService(
        trackers: [scrob],
      ).markTrackers(TrackerContext.fromTmdb(1, isShow: false), watched: true);
      expect(outcomes, isEmpty);
    });

    test('one failure is reported by name and does not stop the others', () async {
      final scrob = _FakeTracker(TrackerService.scrob)..failWith = (_) => Exception('boom');
      final simkl = _FakeTracker(TrackerService.simkl);
      final trakt = _FakeTracker(TrackerService.trakt)..failWith = (_) => TraktQueuedException();
      for (final s in [TrackerService.scrob, TrackerService.simkl, TrackerService.trakt]) {
        await _setScope(s, WatchStateScope.both);
      }
      final outcomes = await WatchStateService(
        trackers: [scrob, simkl, trakt],
      ).markTrackers(TrackerContext.fromTmdb(603, isShow: false), watched: false);
      final result = WatchStateResult(outcomes);

      expect(
        {for (final o in outcomes) o.displayName: o.status},
        {'scrob': WatchServiceStatus.failed, 'simkl': WatchServiceStatus.done, 'trakt': WatchServiceStatus.queued},
      );
      expect(result.failures.map((o) => o.displayName), ['scrob']);
      expect(result.allFailed, isFalse);
      expect(simkl.calls.single.$1, 'unwatched');
    });

    test('an unsupported operation is skipped, not failed', () async {
      final scrob = _FakeTracker(TrackerService.scrob)
        ..failWith = (_) => const TrackerOperationUnsupported(service: TrackerService.scrob, operation: 'x');
      await _setScope(TrackerService.scrob, WatchStateScope.both);
      final outcomes = await WatchStateService(
        trackers: [scrob],
      ).markTrackers(TrackerContext.fromTmdb(1, isShow: false), watched: false);
      expect(outcomes.single.status, WatchServiceStatus.skipped);
    });

    test('a tracker slower than the budget is reported pending', () async {
      final slow = _FakeTracker(TrackerService.scrob, delay: const Duration(milliseconds: 200));
      await _setScope(TrackerService.scrob, WatchStateScope.both);
      final outcomes = await WatchStateService(
        trackers: [slow],
        budget: const Duration(milliseconds: 20),
      ).markTrackers(TrackerContext.fromTmdb(1, isShow: false), watched: true);
      expect(outcomes.single.status, WatchServiceStatus.pending);
    });
  });

  group('WatchStateService.fanOutLibrary', () {
    test('a whole season goes to a whole-show tracker in one call (real Simkl body)', () async {
      final simkl = SimklTracker.instance;
      final bodies = <Map<String, dynamic>>[];
      simkl.rebindSession(
        _simklSession(),
        onSessionInvalidated: () {},
        httpClient: MockClient((request) async {
          expect(request.url.path, '/sync/history/remove');
          bodies.add((json.decode(request.body) as Map).cast<String, dynamic>());
          return http.Response('{}', 200);
        }),
      );
      addTearDown(() => simkl.rebindSession(null, onSessionInvalidated: () {}));

      final client = _FakeMediaServerClient(
        externalIdsByItem: {'show-1': const ExternalIds(tvdb: 12345)},
        descendantsByParent: {
          'season-1': [_episode(1), _episode(2)],
        },
      );

      await WatchStateService(
        trackers: [simkl],
      ).fanOutLibrary(_season(), client, watched: false, origin: AutomaticWatchOrigin.offlineReplay);

      expect(client.descendantCalls, isEmpty);
      expect(bodies.single['shows'], [
        {
          'ids': {'tvdb': 12345},
          'seasons': [
            {'number': 1},
          ],
        },
      ]);
    });

    test('a per-episode tracker gets the season expanded', () async {
      final perEpisode = _FakeTracker(TrackerService.scrob, prefersWholeShow: false);
      await _setScope(TrackerService.scrob, WatchStateScope.library);
      final client = _FakeMediaServerClient(
        externalIdsByItem: {'show-1': const ExternalIds(tvdb: 12345)},
        descendantsByParent: {
          'season-1': [_episode(1), _episode(2)],
        },
      );

      await WatchStateService(
        trackers: [perEpisode],
      ).fanOutLibrary(_season(), client, watched: true, origin: AutomaticWatchOrigin.offlineReplay);

      expect(client.descendantCalls, ['season-1']);
      expect(perEpisode.calls.map((c) => (c.$2.season, c.$2.episodeNumber)), [(1, 1), (1, 2)]);
    });

    test('playback origin goes to scrobbling trackers, offline replay to watch-state ones', () async {
      final scrobbler = _FakeTracker(TrackerService.scrob);
      final marker = _FakeTracker(TrackerService.simkl);
      await _setScrobble(TrackerService.scrob, true);
      await _setScope(TrackerService.scrob, WatchStateScope.off);
      await _setScrobble(TrackerService.simkl, false);
      await _setScope(TrackerService.simkl, WatchStateScope.library);
      final service = WatchStateService(trackers: [scrobbler, marker]);
      final client = _FakeMediaServerClient(
        externalIdsByItem: {'movie-1': const ExternalIds(tmdb: 603)},
        descendantsByParent: const {},
      );

      await service.fanOutLibrary(_movie(), client, watched: true, origin: AutomaticWatchOrigin.playback);
      expect(scrobbler.calls, hasLength(1));
      expect(marker.calls, isEmpty);

      await service.fanOutLibrary(_movie(), client, watched: true, origin: AutomaticWatchOrigin.offlineReplay);
      expect(scrobbler.calls, hasLength(1));
      expect(marker.calls, hasLength(1));
    });

    test('a library-scoped mark emits a WatchMark with the TMDB id', () async {
      final tracker = _FakeTracker(TrackerService.scrob);
      await _setScope(TrackerService.scrob, WatchStateScope.library);
      final service = WatchStateService(trackers: [tracker]);
      final client = _FakeMediaServerClient(
        externalIdsByItem: {'movie-1': const ExternalIds(tmdb: 603)},
        descendantsByParent: const {},
      );
      final marks = <WatchMark>[];
      final sub = service.marks.listen(marks.add);
      addTearDown(sub.cancel);

      await service.fanOutLibrary(_movie(), client, watched: true, origin: AutomaticWatchOrigin.offlineReplay);
      await pumpEventQueue();

      expect(marks.single.tmdbId, 603);
      expect(marks.single.isShow, isFalse);
    });
  });

  group('TrackerCoordinator playback', () {
    final coordinator = TrackerCoordinator.instance;

    test('live scrobblers with Scrobble on get the player lifecycle', () async {
      final on = _FakeLiveTracker(TrackerService.scrob);
      final off = _FakeLiveTracker(TrackerService.trakt);
      await _setScrobble(TrackerService.scrob, true);
      TrackerRegistry.debugOverride([on, off]);
      final client = _FakeMediaServerClient(externalIdsByItem: const {}, descendantsByParent: const {});

      await coordinator.startPlayback(_movie(), client);
      await pumpEventQueue();
      coordinator.updateDuration(const Duration(seconds: 100));
      coordinator.updatePosition(const Duration(seconds: 10));
      await coordinator.pausePlayback();
      await coordinator.resumePlayback();
      await coordinator.stopPlayback();

      expect(on.events, ['start:movie-1', 'dur:100', 'pos:10', 'pause', 'resume', 'stop']);
      expect(off.events, isEmpty);
    });

    test('playback resolver is recreated when the server client changes', () async {
      final simkl = SimklTracker.instance;
      simkl.rebindSession(
        _simklSession(),
        onSessionInvalidated: () {},
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );
      addTearDown(() => simkl.rebindSession(null, onSessionInvalidated: () {}));
      TrackerRegistry.debugOverride([simkl]);

      final firstClient = _FakeMediaServerClient(
        serverId: ServerId('server-a'),
        externalIdsByItem: {'show-a': const ExternalIds(tvdb: 111)},
        descendantsByParent: const {},
      );
      final secondClient = _FakeMediaServerClient(
        serverId: ServerId('server-b'),
        externalIdsByItem: {'show-b': const ExternalIds(tvdb: 222)},
        descendantsByParent: const {},
      );
      final firstEpisode = _episode(
        1,
      ).copyWith(id: 'episode-a', serverId: ServerId('server-a'), grandparentId: 'show-a');
      final secondEpisode = _episode(
        1,
      ).copyWith(id: 'episode-b', serverId: ServerId('server-b'), grandparentId: 'show-b');

      await coordinator.startPlayback(firstEpisode, firstClient);
      await coordinator.startPlayback(secondEpisode, secondClient);

      expect(firstClient.externalIdCalls, ['show-a']);
      expect(secondClient.externalIdCalls, ['show-b']);
    });

    test('threshold trackers mark watched at the server threshold, not the tracker default', () async {
      final simkl = SimklTracker.instance;
      final posts = <Map<String, dynamic>>[];
      simkl.rebindSession(
        _simklSession(),
        onSessionInvalidated: () {},
        httpClient: MockClient((request) async {
          expect(request.url.path, '/sync/history');
          posts.add((json.decode(request.body) as Map).cast<String, dynamic>());
          return http.Response('{}', 200);
        }),
      );
      addTearDown(() => simkl.rebindSession(null, onSessionInvalidated: () {}));
      TrackerRegistry.debugOverride([simkl]);

      final client = _FakeMediaServerClient(
        externalIdsByItem: {'movie-1': const ExternalIds(tmdb: 603)},
        descendantsByParent: const {},
        watchedThreshold: 0.95,
      );

      await coordinator.startPlayback(_movie(), client);
      coordinator.updateDuration(const Duration(seconds: 100));

      // 90% — past the old hardcoded 80% tracker default but below the server's 95%.
      coordinator.updatePosition(const Duration(seconds: 90));
      await pumpEventQueue();
      expect(posts, isEmpty);

      // 95% — crosses the server threshold; fires exactly once.
      coordinator.updatePosition(const Duration(seconds: 95));
      await pumpEventQueue();
      expect(posts, hasLength(1));
      expect(posts.single['movies'], [
        {
          'ids': {'tmdb': 603},
        },
      ]);
    });

    test('threshold trackers stay quiet with Scrobble off', () async {
      final simkl = SimklTracker.instance;
      var calls = 0;
      simkl.rebindSession(
        _simklSession(),
        onSessionInvalidated: () {},
        httpClient: MockClient((_) async {
          calls++;
          return http.Response('{}', 200);
        }),
      );
      addTearDown(() => simkl.rebindSession(null, onSessionInvalidated: () {}));
      TrackerRegistry.debugOverride([simkl]);
      await _setScrobble(TrackerService.simkl, false);

      final client = _FakeMediaServerClient(
        externalIdsByItem: {'movie-1': const ExternalIds(tmdb: 603)},
        descendantsByParent: const {},
      );
      await coordinator.startPlayback(_movie(), client);
      coordinator.updateDuration(const Duration(seconds: 100));
      coordinator.updatePosition(const Duration(seconds: 99));
      await coordinator.stopPlayback();
      expect(calls, 0);
    });
  });
}
