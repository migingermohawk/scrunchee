import 'dart:convert';

import 'package:drift/native.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/connection/request_service_connection.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/seerr_media_detail.dart';
import 'package:scrunchee/profiles/profile_request_service_connection.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/scrob_recommendations_provider.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/services/scrob/scrob_capabilities.dart';
import 'package:scrunchee/services/settings_service.dart';

import '../test_helpers/prefs.dart';

SeerrProvider _unconfiguredSeerr() {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  return SeerrProvider(registry: RequestServiceRegistry(db), profileRegistry: ProfileRequestServiceRegistry(db));
}

/// A "configured" SeerrProvider — real DB-backed registry rows for a base
/// connection + profile login, under the current BACKLOG-D1 auth model
/// (admin API key + a resolved Seerr user id — the old per-profile
/// email+password login was fully replaced, not kept as a fallback; see
/// `SeerrProvider._rebind`'s own doc comment). `isConfigured` only means
/// "a base connection and a profile login both exist," independent of
/// whether the login itself succeeds, so a doomed auth call against a
/// reserved `.invalid` host (RFC 2606 — fails fast, no real network round
/// trip) is enough to get `isConfigured == true` without a working client.
/// That's all `ScrobRecommendationsProvider.isAvailable` needs; it never
/// calls `getMovieDetail`/`getTvDetail` in these tests.
///
/// `trakt_recommendations_provider_test.dart`'s own identically-named
/// helper still builds the old email+password shape, which no longer
/// satisfies `_rebind`'s `apiKey`/`seerrUserId` check at all — confirmed
/// live while writing this file (its "cold start" test fails even on a
/// clean `dev` checkout with no changes applied, previously assumed to be
/// an unrelated pre-existing flake). Not fixed here — out of scope for
/// BACKLOG-U8, flagged in the backlog instead.
Future<_CountingSeerr> _configuredSeerr({required String profileId, Set<int> owned = const {}}) async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final registry = RequestServiceRegistry(db);
  final profileRegistry = ProfileRequestServiceRegistry(db);
  await registry.upsert(
    RequestServiceConnection(
      id: 'conn-1',
      kind: RequestServiceKind.seerr,
      displayName: 'Test Seerr',
      baseUrl: 'http://seerr.example.invalid',
      apiKey: 'admin-key',
      isDefault: true,
      createdAt: DateTime.now(),
    ),
  );
  await profileRegistry.upsert(
    ProfileRequestServiceConnection(profileId: profileId, requestServiceConnectionId: 'conn-1', seerrUserId: 1),
  );
  final seerr = _CountingSeerr(registry: registry, profileRegistry: profileRegistry, owned: owned);
  await seerr.onActiveProfileChanged(profileId);
  return seerr;
}

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  group('ScrobRecommendationsProvider isAvailable (BACKLOG-U8)', () {
    test('false when nothing is configured and toggle is off (default)', () {
      final p = ScrobRecommendationsProvider();
      final seerr = _unconfiguredSeerr();

      p.onDependenciesChanged(seerr);

      expect(p.isAvailable, isFalse);
      p.dispose();
      seerr.dispose();
    });

    test('false when scrob base URL/key are set but Seerr is not configured', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.scrobBaseUrl, 'http://scrob.example.invalid');
      await settings.write(SettingsService.scrobApiKey, 'k');
      await settings.write(SettingsService.showScrobRecommendations, true);
      final p = ScrobRecommendationsProvider();
      final seerr = _unconfiguredSeerr();

      p.onDependenciesChanged(seerr);

      expect(p.isAvailable, isFalse);
      p.dispose();
      seerr.dispose();
    });

    test('false when Seerr is configured but the toggle is off', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.scrobBaseUrl, 'http://scrob.example.invalid');
      await settings.write(SettingsService.scrobApiKey, 'k');
      final p = ScrobRecommendationsProvider();
      final seerr = await _configuredSeerr(profileId: 'profile-1');

      p.onDependenciesChanged(seerr);

      expect(p.isAvailable, isFalse);
      p.dispose();
      seerr.dispose();
    });

    test('true once scrob base URL/key, Seerr, and the toggle are all set', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.scrobBaseUrl, 'http://scrob.example.invalid');
      await settings.write(SettingsService.scrobApiKey, 'k');
      await settings.write(SettingsService.showScrobRecommendations, true);
      final p = ScrobRecommendationsProvider();
      final seerr = await _configuredSeerr(profileId: 'profile-1');

      p.onDependenciesChanged(seerr);

      expect(p.isAvailable, isTrue);
      p.dispose();
      seerr.dispose();
    });

    // The Home row never appeared: the toggle in Settings > Comments and the
    // plugin both write the active profile's pref, but this provider read the
    // global one.
    test('with a profile, the profile\'s own toggle and scrob settings decide, not the global ones', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.scrobBaseUrlForProfile('profile-1'), 'http://scrob.example.invalid');
      await settings.write(SettingsService.scrobApiKeyForProfile('profile-1'), 'k');
      final p = ScrobRecommendationsProvider(profileId: 'profile-1');
      final seerr = await _configuredSeerr(profileId: 'profile-1');
      p.onDependenciesChanged(seerr);
      expect(p.isAvailable, isFalse);

      // The global toggle doesn't count for a profile.
      await settings.write(SettingsService.showScrobRecommendations, true);
      expect(p.isAvailable, isFalse);

      await settings.write(SettingsService.showScrobRecommendationsForProfile('profile-1'), true);
      expect(p.isAvailable, isTrue);
      p.dispose();
      seerr.dispose();
    });

    test('refresh() is a no-op (does not throw) when not available', () async {
      final p = ScrobRecommendationsProvider();
      final seerr = _unconfiguredSeerr();
      p.onDependenciesChanged(seerr);

      await p.refresh();

      expect(p.movies, isEmpty);
      expect(p.tv, isEmpty);
      expect(p.isLoading, isFalse);
      p.dispose();
      seerr.dispose();
    });

    test('regression: cold start with everything already configured triggers refresh on the very first '
        'onDependenciesChanged call (same before/after-comparison bug BACKLOG-U1 hit, 2026-09-01)', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.scrobBaseUrl, 'http://scrob.example.invalid');
      await settings.write(SettingsService.scrobApiKey, 'k');
      await settings.write(SettingsService.showScrobRecommendations, true);
      final p = ScrobRecommendationsProvider();
      final seerr = await _configuredSeerr(profileId: 'profile-1');

      p.onDependenciesChanged(seerr);

      // unawaited(refresh()) — isLoading flips true before
      // onDependenciesChanged even returns control here.
      expect(p.isLoading, isTrue);

      p.dispose();
      seerr.dispose();
    });
  });

  group('ScrobRecommendationsProvider lookups (SP-06)', () {
    test('looks titles up four at a time, movies and shows together, in order, owned ones dropped', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.scrobBaseUrl, 'http://scrob.example.invalid');
      await settings.write(SettingsService.scrobApiKey, 'k');
      await settings.write(SettingsService.showScrobRecommendations, true);
      final recommended = [
        for (var id = 1; id <= 12; id++) {'tmdb_id': id, 'type': 'movie', 'title': 'Movie $id'},
        for (var id = 101; id <= 112; id++) {'tmdb_id': id, 'type': 'series', 'title': 'Show $id'},
      ];
      final p = ScrobRecommendationsProvider(
        capabilities: ScrobCapabilities(read: () => '', write: (_) {}),
        debugHttpClient: MockClient((_) async => http.Response(jsonEncode({'results': recommended}), 200)),
      );
      final seerr = await _configuredSeerr(profileId: 'profile-1', owned: {2, 103});

      p.onDependenciesChanged(seerr);
      await p.refresh();

      expect(p.movies.map((i) => i.tmdbId), [1, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]);
      expect(p.tv.map((i) => i.tmdbId), [101, 102, 104, 105, 106, 107, 108, 109, 110, 111, 112]);
      expect(seerr.maxInFlight, 8, reason: 'four movies and four shows at once');
      p.dispose();
      seerr.dispose();
    });
  });
}

/// Seerr answering detail lookups itself, counting how many run at once.
class _CountingSeerr extends SeerrProvider {
  _CountingSeerr({required super.registry, required super.profileRegistry, required this.owned});

  final Set<int> owned;
  int _inFlight = 0;
  int maxInFlight = 0;

  Future<SeerrMediaDetail?> _detail(int tmdbId, DiscoverMediaKind kind) async {
    _inFlight++;
    if (_inFlight > maxInFlight) maxInFlight = _inFlight;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    _inFlight--;
    final status = owned.contains(tmdbId) ? RequestStatus.available : RequestStatus.notRequested;
    return SeerrMediaDetail(
      item: DiscoverMediaItem(tmdbId: tmdbId, title: 'Title $tmdbId', mediaType: kind, requestStatus: status),
    );
  }

  @override
  Future<SeerrMediaDetail?> getMovieDetail(int tmdbId) => _detail(tmdbId, DiscoverMediaKind.movie);

  @override
  Future<SeerrMediaDetail?> getTvDetail(int tmdbId) => _detail(tmdbId, DiscoverMediaKind.tv);
}
