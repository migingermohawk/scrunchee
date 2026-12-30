import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/models/trakt/trakt_ids.dart';
import 'package:scrunchee/providers/trakt_account_provider.dart';
import 'package:scrunchee/providers/trakt_friends_activity_provider.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/trackers/tracker_account_store.dart';
import 'package:scrunchee/services/trackers/tracker_constants.dart';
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

/// Same pattern as trakt_comments_provider_test.dart's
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

  group('TraktFriendsActivityProvider.isAvailable', () {
    test('false when nothing is connected and the toggle is off (default)', () {
      final p = TraktFriendsActivityProvider();
      p.onDependenciesChanged(TraktAccountProvider());

      expect(p.isAvailable, isFalse);
    });

    test('false when Trakt is connected but the toggle is off', () async {
      final traktAccount = await _connectedTraktAccount();
      final p = TraktFriendsActivityProvider();

      p.onDependenciesChanged(traktAccount);

      expect(p.isAvailable, isFalse);
    });

    test('true when Trakt is connected and the toggle is on', () async {
      final traktAccount = await _connectedTraktAccount();
      await SettingsService.instance.write(SettingsService.showTraktFriendsActivity, true);
      final p = TraktFriendsActivityProvider();

      p.onDependenciesChanged(traktAccount);

      expect(p.isAvailable, isTrue);
    });

    test('onToggleChanged notifies listeners', () {
      final p = TraktFriendsActivityProvider();
      var notified = false;
      p.addListener(() => notified = true);

      p.onToggleChanged();

      expect(notified, isTrue);
    });
  });

  group('TraktFriendsActivityProvider fallbacks when unavailable', () {
    test('ensureLoaded is a no-op', () async {
      final p = TraktFriendsActivityProvider();
      p.onDependenciesChanged(TraktAccountProvider());

      await p.ensureLoaded();

      expect(p.isLoading, isFalse);
    });

    test('activityFor returns an empty list', () async {
      final p = TraktFriendsActivityProvider();
      p.onDependenciesChanged(TraktAccountProvider());

      final result = await p.activityFor(ids: const TraktIds(tmdb: 1), isShow: false);

      expect(result, isEmpty);
    });

    test('clearCache does not throw when never loaded', () async {
      final p = TraktFriendsActivityProvider();
      p.onDependenciesChanged(TraktAccountProvider());

      await p.clearCache();
    });
  });
}
