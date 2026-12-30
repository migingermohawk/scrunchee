import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/models/trakt/trakt_ids.dart';
import 'package:scrunchee/providers/trakt_account_provider.dart';
import 'package:scrunchee/providers/trakt_comments_provider.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/trackers/tracker_account_store.dart';
import 'package:scrunchee/services/trackers/tracker_constants.dart';
import 'package:scrunchee/services/trackers/tracker_exceptions.dart';
import 'package:scrunchee/services/trackers/tracker_session.dart';

import '../test_helpers/prefs.dart';

final _store = trackerAccountStore(TrackerService.trakt);

TrackerSession _session() {
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return TrackerSession(
    accessToken: 'at',
    refreshToken: 'rt',
    expiresAt: now + 3600,
    scope: 'public',
    createdAt: now,
    username: 'alice',
  );
}

/// Same pattern as trakt_recommendations_provider_test.dart's
/// _connectedTraktAccount: pre-seed the store, then load it, so no real
/// network call is needed to get a connected TraktAccountProvider.
Future<TraktAccountProvider> _connectedTraktAccount() async {
  const uuid = 'profile-1';
  await _store.save(uuid, _session());
  final p = TraktAccountProvider();
  await p.onActiveProfileChanged(uuid);
  return p;
}

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  group('TraktCommentsProvider.isAvailable', () {
    test('false when nothing is connected and the toggle is off (default)', () {
      final p = TraktCommentsProvider();
      p.onDependenciesChanged(TraktAccountProvider());

      expect(p.isAvailable, isFalse);
    });

    test('false when Trakt is connected but the toggle is off', () async {
      final traktAccount = await _connectedTraktAccount();
      final p = TraktCommentsProvider();

      p.onDependenciesChanged(traktAccount);

      expect(p.isAvailable, isFalse);
    });

    test('true when Trakt is connected and the toggle is on', () async {
      final traktAccount = await _connectedTraktAccount();
      await SettingsService.instance.write(SettingsService.showTraktComments, true);
      final p = TraktCommentsProvider();

      p.onDependenciesChanged(traktAccount);

      expect(p.isAvailable, isTrue);
    });

    test('onToggleChanged notifies listeners', () {
      final p = TraktCommentsProvider();
      var notified = false;
      p.addListener(() => notified = true);

      p.onToggleChanged();

      expect(notified, isTrue);
    });
  });

  group('TraktCommentsProvider fallbacks when unavailable', () {
    test('fetchComments returns an empty page without a connected account', () async {
      final p = TraktCommentsProvider();
      p.onDependenciesChanged(TraktAccountProvider());

      final result = await p.fetchComments(ids: const TraktIds(tmdb: 1), isShow: false);

      expect(result.comments, isEmpty);
      expect(result.hasMore, isFalse);
    });

    test('fetchReplies returns an empty list without a connected account', () async {
      final p = TraktCommentsProvider();
      p.onDependenciesChanged(TraktAccountProvider());

      final result = await p.fetchReplies(1);

      expect(result, isEmpty);
    });

    test('friendTraktIds returns an empty set without a connected account', () async {
      final p = TraktCommentsProvider();
      p.onDependenciesChanged(TraktAccountProvider());

      final result = await p.friendTraktIds();

      expect(result, isEmpty);
    });

    test('likeComment/unlikeComment return false without a connected account', () async {
      final p = TraktCommentsProvider();
      p.onDependenciesChanged(TraktAccountProvider());

      expect(await p.likeComment(1), isFalse);
      expect(await p.unlikeComment(1), isFalse);
    });

    test('postComment throws TraktCommentActionException without a connected account', () async {
      final p = TraktCommentsProvider();
      p.onDependenciesChanged(TraktAccountProvider());

      expect(
        () => p.postComment(ids: const TraktIds(tmdb: 1), isShow: false, comment: 'hi', spoiler: false),
        throwsA(isA<TraktCommentActionException>()),
      );
    });

    test('deleteComment returns false without a connected account', () async {
      final p = TraktCommentsProvider();
      p.onDependenciesChanged(TraktAccountProvider());

      expect(await p.deleteComment(1), isFalse);
    });

    test('getOwnRating returns null without a connected account', () async {
      final p = TraktCommentsProvider();
      p.onDependenciesChanged(TraktAccountProvider());

      final result = await p.getOwnRating(ids: const TraktIds(tmdb: 1), isShow: false);

      expect(result, isNull);
    });

    test('setOwnRating returns false without a connected account', () async {
      final p = TraktCommentsProvider();
      p.onDependenciesChanged(TraktAccountProvider());

      final result = await p.setOwnRating(ids: const TraktIds(tmdb: 1), isShow: false, rating: 8);

      expect(result, isFalse);
    });
  });

  group('TraktCommentsProvider.ownUsername', () {
    test('null when nothing is connected', () {
      final p = TraktCommentsProvider();
      p.onDependenciesChanged(TraktAccountProvider());

      expect(p.ownUsername, isNull);
    });

    test('matches the connected account\'s username', () async {
      final traktAccount = await _connectedTraktAccount();
      final p = TraktCommentsProvider();

      p.onDependenciesChanged(traktAccount);

      expect(p.ownUsername, 'alice');
    });
  });

  group('traktValidationMessageForTesting (BACKLOG-U4 follow-up)', () {
    test('extracts the real message from a live 422 (found 2026-09-02, undocumented by Trakt)', () {
      const e = TrackerApiException(
        service: TrackerService.trakt,
        statusCode: 422,
        body: '{"errors":{"comment":["must be at least 5 words"]}}',
      );

      expect(traktValidationMessageForTesting(e), 'must be at least 5 words');
    });

    test('joins multiple field errors', () {
      const e = TrackerApiException(
        service: TrackerService.trakt,
        statusCode: 422,
        body: '{"errors":{"comment":["too short"],"spoiler":["is required"]}}',
      );

      expect(traktValidationMessageForTesting(e), 'too short, is required');
    });

    test('returns null for a non-4xx status', () {
      const e = TrackerApiException(service: TrackerService.trakt, statusCode: 500, body: 'server error');

      expect(traktValidationMessageForTesting(e), isNull);
    });

    test('returns null when the body has no errors object', () {
      const e = TrackerApiException(service: TrackerService.trakt, statusCode: 404, body: 'not found');

      expect(traktValidationMessageForTesting(e), isNull);
    });

    test('returns null for malformed JSON rather than throwing', () {
      const e = TrackerApiException(service: TrackerService.trakt, statusCode: 422, body: 'not json');

      expect(traktValidationMessageForTesting(e), isNull);
    });
  });
}
