import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/models/comments/unified_comment.dart';
import 'package:scrunchee/models/trackers/tracker_context.dart';
import 'package:scrunchee/models/trakt/trakt_ids.dart';
import 'package:scrunchee/services/comments/comment_fan_out.dart';
import 'package:scrunchee/services/scrob/scrob_client.dart';
import 'package:scrunchee/services/scrob/scrob_tracker.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/trackers/tracker.dart';
import 'package:scrunchee/services/trackers/tracker_constants.dart';
import 'package:scrunchee/services/trackers/tracker_exceptions.dart';
import 'package:scrunchee/services/trackers/tracker_settings.dart';
import 'package:scrunchee/services/trakt/trakt_constants.dart';
import 'package:scrunchee/services/trakt/trakt_sync_queue.dart';
import 'package:scrunchee/services/trakt/trakt_sync_service.dart';
import 'package:scrunchee/utils/external_ids.dart';
import 'package:scrunchee/widgets/comment_composer_sheet.dart';
import 'package:scrunchee/widgets/trakt_comments_section.dart';

import '../test_helpers/prefs.dart';

class _FakeCommenter extends TrackerBase implements CommentingTracker {
  @override
  final TrackerService service;
  @override
  String get displayName => service.name;
  @override
  String get name => service.name;
  @override
  Set<TrackerCapability> get capabilities => TrackerCapability.values.toSet();
  @override
  bool get isConnected => true;
  @override
  bool canWriteCommentsNow = true;
  bool fail = false;
  final List<String> calls = [];

  _FakeCommenter(this.service);

  @override
  Future<void> markWatched(TrackerContext ctx) async {}
  @override
  Future<void> markUnwatched(TrackerContext ctx) async {}

  UnifiedComment _comment(String content) => UnifiedComment(
    source: service == TrackerService.trakt ? CommentSource.trakt : CommentSource.scrob,
    id: '1',
    displayName: 'me',
    content: content,
    isSpoiler: false,
    createdAt: DateTime(2026),
  );

  @override
  Future<UnifiedComment> postComment(CommentTarget target, {required String content, required bool spoiler}) async {
    calls.add('post:$content');
    if (fail) throw Exception('nope');
    return _comment(content);
  }

  @override
  Future<void> updateComment(UnifiedComment comment, {required String content, required bool spoiler}) async =>
      calls.add('update:${comment.id}');

  @override
  Future<void> deleteComment(UnifiedComment comment) async => calls.add('delete:${comment.id}');
}

Future<void> _write(Pref<bool> pref, bool v) => SettingsService.instance.write(pref, v);

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    TrackerSettings.activeProfileId = null;
  });

  tearDown(() {
    CommentFanOut.debugTrackers = null;
    ScrobTracker.instance.debugClientFactory = null;
  });

  group('CommentFanOut', () {
    test('posts to every tracker with Post comments on; one failure is reported, not fatal', () async {
      final scrob = _FakeCommenter(TrackerService.scrob);
      final trakt = _FakeCommenter(TrackerService.trakt)..fail = true;
      final simkl = _FakeCommenter(TrackerService.simkl);
      CommentFanOut.debugTrackers = () => [scrob, trakt, simkl];
      await _write(TrackerSettings.capabilityPref(TrackerService.scrob, TrackerCapability.writeComments), true);
      await _write(TrackerSettings.capabilityPref(TrackerService.trakt, TrackerCapability.writeComments), true);

      expect(CommentFanOut.writers().map((t) => t.service), [TrackerService.scrob, TrackerService.trakt]);
      final outcomes = await CommentFanOut.post(
        const CommentTarget(ids: ExternalIds(tmdb: 603), isShow: false),
        content: 'great film',
        spoiler: false,
      );

      expect(outcomes.where((o) => o.ok).map((o) => o.displayName), ['scrob']);
      expect(outcomes.where((o) => !o.ok).map((o) => o.displayName), ['trakt']);
      expect(simkl.calls, isEmpty);
    });

    test('a tracker that cannot write right now (signed out) is left out', () async {
      final trakt = _FakeCommenter(TrackerService.trakt)..canWriteCommentsNow = false;
      CommentFanOut.debugTrackers = () => [trakt];
      await _write(TrackerSettings.capabilityPref(TrackerService.trakt, TrackerCapability.writeComments), true);
      expect(CommentFanOut.writers(), isEmpty);
    });

    test('edits and deletes go to the comment\'s own tracker', () async {
      final scrob = _FakeCommenter(TrackerService.scrob);
      final trakt = _FakeCommenter(TrackerService.trakt);
      CommentFanOut.debugTrackers = () => [scrob, trakt];
      final comment = UnifiedComment(
        source: CommentSource.trakt,
        id: '42',
        displayName: 'me',
        content: 'x',
        isSpoiler: false,
        createdAt: DateTime(2026),
      );
      await CommentFanOut.ownerOf(comment)!.deleteComment(comment);
      expect(trakt.calls, ['delete:42']);
      expect(scrob.calls, isEmpty);
    });
  });

  group('ScrobTracker', () {
    late List<http.Request> sent;

    setUp(() {
      sent = [];
      ScrobTracker.instance.debugClientFactory = () => ScrobClient(
        baseUrl: 'http://scrob',
        apiKey: 'k',
        httpClient: MockClient((request) async {
          sent.add(request);
          if (request.url.path.endsWith('/session/start')) {
            return http.Response(jsonEncode({'session_key': 'manual-1-2'}), 200);
          }
          return http.Response('{}', 200);
        }),
      );
    });

    test('watch-state routes per kind', () async {
      final scrob = ScrobTracker.instance;
      await scrob.markWatched(TrackerContext.fromTmdb(603, isShow: false));
      await scrob.markWatched(TrackerContext.fromTmdb(1399, isShow: true));
      await scrob.markWatched(
        TrackerContext.episode(
          external: const ExternalIds(tmdb: 1399, tvdb: 121361),
          ratingKey: 'e',
          libraryGlobalKey: null,
          season: 2,
          episodeNumber: 3,
        ),
      );
      await scrob.markUnwatched(TrackerContext.fromTmdb(603, isShow: false));
      await scrob.markUnwatched(TrackerContext.fromTmdb(1399, isShow: true));

      expect(sent.map((r) => '${r.method} ${r.url.path}'), [
        'POST /api/proxy/history',
        'POST /api/proxy/history/show-all',
        'POST /api/proxy/history',
        'DELETE /api/proxy/history/item',
        'DELETE /api/proxy/history/show-all',
      ]);
      expect(jsonDecode(sent[0].body), {'media_type': 'movie', 'tmdb_id': 603});
      expect(jsonDecode(sent[1].body), {'series_tmdb_id': 1399});
      expect(jsonDecode(sent[2].body), {
        'tmdb_id': 0,
        'media_type': 'episode',
        'series_tmdb_id': 1399,
        'series_tvdb_id': 121361,
        'season_number': 2,
        'episode_number': 3,
      });
      expect(sent[3].url.queryParameters, {'tmdb_id': '603', 'media_type': 'movie', 'api_key': 'k'});
      expect(sent[4].url.queryParameters['series_tmdb_id'], '1399');
    });

    test('unwatching a single episode is unsupported, not an error call', () async {
      expect(
        () => ScrobTracker.instance.markUnwatched(
          TrackerContext.episode(
            external: const ExternalIds(tmdb: 1),
            ratingKey: 'e',
            libraryGlobalKey: null,
            season: 1,
            episodeNumber: 1,
          ),
        ),
        throwsA(isA<TrackerOperationUnsupported>()),
      );
      expect(sent, isEmpty);
    });

    test('is connected only with base URL and API key for the active profile', () async {
      ScrobTracker.instance.debugClientFactory = null;
      TrackerSettings.activeProfileId = 'p1';
      expect(ScrobTracker.instance.isConnected, isFalse);
      await SettingsService.instance.write(SettingsService.scrobBaseUrlForProfile('p1'), 'http://scrob');
      await SettingsService.instance.write(SettingsService.scrobApiKeyForProfile('p1'), 'k');
      expect(ScrobTracker.instance.isConnected, isTrue);
      TrackerSettings.activeProfileId = 'p2';
      expect(ScrobTracker.instance.isConnected, isFalse);
    });
  });

  group('TraktSyncService.historyBodyFor', () {
    TraktSyncQueueItem item(TraktMediaKind kind, {int? season, int? number}) => TraktSyncQueueItem(
      op: TraktSyncOp.add,
      ratingKey: 'r',
      serverId: '',
      kind: kind,
      ids: const TraktIds(tmdb: 1399),
      watchedAtIso: 'now',
      season: season,
      number: number,
    );

    test('show, season and round-trip through the queue', () {
      expect(TraktSyncService.historyBodyFor(item(TraktMediaKind.show)), {
        'shows': [
          {
            'ids': {'tmdb': 1399},
          },
        ],
      });
      expect(TraktSyncService.historyBodyFor(item(TraktMediaKind.season, season: 2)), {
        'shows': [
          {
            'ids': {'tmdb': 1399},
            'seasons': [
              {'number': 2},
            ],
          },
        ],
      });
      final restored = TraktSyncQueueItem.fromJson(item(TraktMediaKind.season, season: 2).toJson());
      expect(restored.kind, TraktMediaKind.season);
      expect(restored.season, 2);
    });
  });

  testWidgets('composer lists where a new comment goes', (tester) async {
    final scrob = _FakeCommenter(TrackerService.scrob);
    CommentFanOut.debugTrackers = () => [scrob];
    await _write(TrackerSettings.capabilityPref(TrackerService.scrob, TrackerCapability.writeComments), true);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CommentComposerSheet(target: CommentTarget(ids: ExternalIds(tmdb: 603), isShow: false)),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('scrob'), findsWidgets);
    // Keeps the comments row (and its composer wiring) compiling.
    expect(TraktCommentsSection, isNotNull);
  });
}
