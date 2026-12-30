import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/connection/request_service_connection.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/profiles/profile_request_service_connection.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/providers/trakt_account_provider.dart';
import 'package:scrunchee/providers/trakt_recommendations_provider.dart';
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

/// A connected TraktAccountProvider, built the same way
/// trakt_account_provider_test.dart does — pre-seed the store, then load it,
/// so no real network call is needed.
Future<TraktAccountProvider> _connectedTraktAccount() async {
  const uuid = 'profile-1';
  await _store.save(uuid, _session());
  final p = TraktAccountProvider();
  await p.onActiveProfileChanged(uuid);
  return p;
}

SeerrProvider _unconfiguredSeerr() {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  return SeerrProvider(registry: RequestServiceRegistry(db), profileRegistry: ProfileRequestServiceRegistry(db));
}

/// A "configured" SeerrProvider — real DB-backed registry rows for a base
/// connection + profile login. `isConfigured` only means "a base connection
/// and a profile login both exist," independent of whether the login itself
/// succeeds (see `SeerrProvider._rebind`'s catch branch), so a doomed login
/// against a reserved `.invalid` host (RFC 2606 — fails fast, no real
/// network round trip) is enough to get `isConfigured == true` without a
/// working client. That's all `TraktRecommendationsProvider.isAvailable`
/// needs; it never calls `getMovieDetail`/`getTvDetail` in these tests.
Future<SeerrProvider> _configuredSeerr({required String profileId}) async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final registry = RequestServiceRegistry(db);
  final profileRegistry = ProfileRequestServiceRegistry(db);
  await registry.upsert(
    RequestServiceConnection(
      id: 'conn-1',
      kind: RequestServiceKind.seerr,
      displayName: 'Test Seerr',
      baseUrl: 'http://seerr.example.invalid',
      // BACKLOG-D1: the only supported auth path is now the admin API key +
      // a resolved Seerr user id — email/password was fully replaced, not
      // kept as a fallback (see SeerrProvider._rebind's own doc comment).
      // Stale fixture from before that shipped.
      apiKey: 'test-api-key',
      isDefault: true,
      createdAt: DateTime.now(),
    ),
  );
  await profileRegistry.upsert(
    ProfileRequestServiceConnection(profileId: profileId, requestServiceConnectionId: 'conn-1', seerrUserId: 1),
  );
  final seerr = SeerrProvider(registry: registry, profileRegistry: profileRegistry);
  await seerr.onActiveProfileChanged(profileId);
  return seerr;
}

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  group('TraktRecommendationsProvider isAvailable (BACKLOG-U1)', () {
    test('false when nothing is connected/configured and toggle is off (default)', () {
      final p = TraktRecommendationsProvider();
      final trakt = TraktAccountProvider();
      final seerr = _unconfiguredSeerr();

      p.onDependenciesChanged(trakt, seerr);

      expect(p.isAvailable, isFalse);
      p.dispose();
      trakt.dispose();
      seerr.dispose();
    });

    test('false when Trakt is connected but Seerr is not configured, even with the toggle on', () async {
      await SettingsService.instance.write(SettingsService.showTraktRecommendations, true);
      final p = TraktRecommendationsProvider();
      final trakt = await _connectedTraktAccount();
      final seerr = _unconfiguredSeerr();

      p.onDependenciesChanged(trakt, seerr);

      expect(trakt.isConnected, isTrue);
      expect(seerr.isConfigured, isFalse);
      expect(p.isAvailable, isFalse);
      p.dispose();
      trakt.dispose();
      seerr.dispose();
    });

    test('false when Trakt and Seerr are both fine but the toggle is off', () async {
      final p = TraktRecommendationsProvider();
      final trakt = await _connectedTraktAccount();
      final seerr = _unconfiguredSeerr();

      p.onDependenciesChanged(trakt, seerr);

      expect(SettingsService.instance.read(SettingsService.showTraktRecommendations), isFalse);
      expect(p.isAvailable, isFalse);
      p.dispose();
      trakt.dispose();
      seerr.dispose();
    });

    test('onToggleChanged clears movies/tv when flipped off', () async {
      final p = TraktRecommendationsProvider();
      final trakt = TraktAccountProvider();
      final seerr = _unconfiguredSeerr();
      p.onDependenciesChanged(trakt, seerr);

      // isAvailable is already false here (nothing connected), so
      // onToggleChanged should just no-op into the "clear" branch rather
      // than throw reaching for a null client.
      p.onToggleChanged();

      expect(p.movies, isEmpty);
      expect(p.tv, isEmpty);
      p.dispose();
      trakt.dispose();
      seerr.dispose();
    });

    test('regression: cold start with everything already connected triggers refresh on the '
        'very first onDependenciesChanged call (BACKLOG-U1 follow-up, 2026-09-01)', () async {
      // Simulates a real app relaunch: Trakt connected, Seerr configured,
      // and the toggle already on, all from persisted state — nothing
      // "changes" during this test run except the provider seeing them
      // for the first time, which is exactly what a fresh app launch
      // looks like. Before the fix, this never triggered refresh() at
      // all, because the old wasAvailable/nowAvailable comparison read
      // both values off the same already-mutated dependency objects.
      await SettingsService.instance.write(SettingsService.showTraktRecommendations, true);
      const profileId = 'profile-1';
      final p = TraktRecommendationsProvider();
      final trakt = await _connectedTraktAccount();
      final seerr = await _configuredSeerr(profileId: profileId);
      expect(trakt.isConnected, isTrue);
      expect(seerr.isConfigured, isTrue);

      p.onDependenciesChanged(trakt, seerr);

      // refresh()'s synchronous prefix (up to its first await) runs
      // immediately when onDependenciesChanged calls it via
      // `unawaited(refresh())` — isLoading flips true before
      // onDependenciesChanged even returns control here.
      expect(p.isLoading, isTrue);

      p.dispose();
      trakt.dispose();
      seerr.dispose();
    });

    test('refresh() is a no-op (does not throw) when not available', () async {
      final p = TraktRecommendationsProvider();
      final trakt = TraktAccountProvider();
      final seerr = _unconfiguredSeerr();
      p.onDependenciesChanged(trakt, seerr);

      await p.refresh();

      expect(p.movies, isEmpty);
      expect(p.tv, isEmpty);
      expect(p.isLoading, isFalse);
      p.dispose();
      trakt.dispose();
      seerr.dispose();
    });
  });
}
