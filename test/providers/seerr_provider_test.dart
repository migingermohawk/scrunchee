import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/connection/request_service_connection.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/profiles/profile_request_service_connection.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/seerr_provider.dart';

import '../test_helpers/prefs.dart';

void main() {
  setUp(() {
    resetSharedPreferencesForTest();
  });

  group('SeerrProvider.connectionStatus', () {
    test('is notSet when no connection has ever been configured', () {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final seerr = SeerrProvider(
        registry: RequestServiceRegistry(db),
        profileRegistry: ProfileRequestServiceRegistry(db),
      );

      expect(seerr.connectionStatus, SeerrConnectionStatus.notSet);
    });

    // BACKLOG-D1 (2026-09-08): the API-key + resolved seerrUserId auth path
    // replaced the old per-profile email+password login entirely — a
    // connection missing either piece must stay notSet, not fall back to
    // any legacy login attempt.
    test('is notSet when the shared connection has no apiKey set', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final registry = RequestServiceRegistry(db);
      final profileRegistry = ProfileRequestServiceRegistry(db);
      await registry.upsert(
        RequestServiceConnection(
          id: 'conn-1',
          kind: RequestServiceKind.seerr,
          displayName: 'Seerr',
          baseUrl: 'https://seerr.example.com',
          createdAt: DateTime(2026),
        ),
      );
      await profileRegistry.upsert(
        const ProfileRequestServiceConnection(
          profileId: 'profile-1',
          requestServiceConnectionId: 'conn-1',
          seerrUserId: 7,
        ),
      );
      final seerr = SeerrProvider(registry: registry, profileRegistry: profileRegistry);

      await seerr.onActiveProfileChanged('profile-1');

      expect(seerr.connectionStatus, SeerrConnectionStatus.notSet);
    });

    test('is notSet when the active profile has no resolved seerrUserId', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final registry = RequestServiceRegistry(db);
      final profileRegistry = ProfileRequestServiceRegistry(db);
      await registry.upsert(
        RequestServiceConnection(
          id: 'conn-1',
          kind: RequestServiceKind.seerr,
          displayName: 'Seerr',
          baseUrl: 'https://seerr.example.com',
          apiKey: 'admin-key-123',
          createdAt: DateTime(2026),
        ),
      );
      final seerr = SeerrProvider(registry: registry, profileRegistry: profileRegistry);

      await seerr.onActiveProfileChanged('profile-1');

      expect(seerr.connectionStatus, SeerrConnectionStatus.notSet);
    });

    test('is notConnected when apiKey/seerrUserId are both set but authenticating against the server fails', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final registry = RequestServiceRegistry(db);
      final profileRegistry = ProfileRequestServiceRegistry(db);
      await registry.upsert(
        RequestServiceConnection(
          id: 'conn-1',
          kind: RequestServiceKind.seerr,
          displayName: 'Seerr',
          // Deliberately unreachable — this test only cares that a real
          // auth attempt is made and its failure surfaces as notConnected,
          // not notSet (which would mean auth was never attempted at all).
          baseUrl: 'https://seerr.invalid.example',
          apiKey: 'admin-key-123',
          createdAt: DateTime(2026),
        ),
      );
      await profileRegistry.upsert(
        const ProfileRequestServiceConnection(
          profileId: 'profile-1',
          requestServiceConnectionId: 'conn-1',
          seerrUserId: 7,
        ),
      );
      final seerr = SeerrProvider(registry: registry, profileRegistry: profileRegistry);

      await seerr.onActiveProfileChanged('profile-1');

      expect(seerr.connectionStatus, SeerrConnectionStatus.notConnected);
    });
  });

  // BACKLOG-X4 follow-ups (2026-10-12): the UK-strict rating cap for results
  // Seerr can't filter server-side (Search, Trending, More Like This, ...).
  group('restrictByUkRating', () {
    const pg = DiscoverMediaItem(tmdbId: 1, title: 'PG movie', mediaType: DiscoverMediaKind.movie);
    const fifteen = DiscoverMediaItem(tmdbId: 2, title: '15 movie', mediaType: DiscoverMediaKind.movie);
    const unrated = DiscoverMediaItem(tmdbId: 3, title: 'No UK rating', mediaType: DiscoverMediaKind.movie);
    const horror = DiscoverMediaItem(tmdbId: 4, title: 'Horror show', mediaType: DiscoverMediaKind.tv, genreIds: [27]);
    const show12 = DiscoverMediaItem(tmdbId: 5, title: '12 show', mediaType: DiscoverMediaKind.tv);
    const show18 = DiscoverMediaItem(tmdbId: 6, title: '18 show', mediaType: DiscoverMediaKind.tv);
    const certs = {1: 'PG', 2: '15', 4: '12', 5: '12', 6: '18'};
    final lookups = <int>[];
    Future<String?> ukCertificationOf(DiscoverMediaItem item) async {
      lookups.add(item.tmdbId);
      return certs[item.tmdbId];
    }

    setUp(lookups.clear);

    test('no restrictions: results unchanged, no lookups', () async {
      final out = await restrictByUkRating(
        [pg, fifteen, horror],
        DiscoveryRestrictions.none,
        ukCertificationOf: ukCertificationOf,
      );
      expect(out, [pg, fifteen, horror]);
      expect(lookups, isEmpty);
    });

    test('caps movies and TV alike; no UK rating is hidden; excluded genres skip the lookup', () async {
      final out = await restrictByUkRating(
        [pg, fifteen, unrated, horror, show12, show18],
        const DiscoveryRestrictions(excludedGenreIds: {27}, maxMovieCertification: '12A'),
        ukCertificationOf: ukCertificationOf,
      );
      expect(out, [pg, show12]);
      expect(lookups, unorderedEquals([1, 2, 3, 5, 6]));
    });

    test('genre-only restrictions need no rating lookups', () async {
      final out = await restrictByUkRating(
        [pg, horror, show18],
        const DiscoveryRestrictions(excludedGenreIds: {27}),
        ukCertificationOf: ukCertificationOf,
      );
      expect(out, [pg, show18]);
      expect(lookups, isEmpty);
    });

    test('looks ratings up a few at a time, in order (SP-23)', () async {
      final titles = [
        for (var i = 1; i <= 20; i++)
          DiscoverMediaItem(tmdbId: 100 + i, title: 'T$i', mediaType: DiscoverMediaKind.movie),
      ];
      var inFlight = 0;
      var maxInFlight = 0;
      final out = await restrictByUkRating(
        titles,
        const DiscoveryRestrictions(maxMovieCertification: '12A'),
        ukCertificationOf: (item) async {
          inFlight++;
          if (inFlight > maxInFlight) maxInFlight = inFlight;
          await Future<void>.delayed(const Duration(milliseconds: 2));
          inFlight--;
          return item.tmdbId.isEven ? 'PG' : '18';
        },
      );
      expect(maxInFlight, ratingLookupConcurrency);
      expect(out.map((i) => i.tmdbId), [for (var id = 102; id <= 120; id += 2) id]);
    });

    test('a failed lookup hides the title (strict)', () async {
      final out = await restrictByUkRating(
        [pg],
        const DiscoveryRestrictions(maxMovieCertification: '15'),
        ukCertificationOf: (_) async => throw Exception('offline'),
      );
      expect(out, isEmpty);
    });
  });

  group('latestRequestPerTitle', () {
    SeerrRequest req(int id, int tmdbId, DateTime at, {DiscoverMediaKind kind = DiscoverMediaKind.movie}) =>
        SeerrRequest(
          id: id,
          media: DiscoverMediaItem(tmdbId: tmdbId, title: 't$tmdbId', mediaType: kind),
          status: RequestStatus.processing,
          approvalStatus: RequestApprovalStatus.approved,
          requestedAt: at,
        );

    test('keeps one request per title, the newest, in list order', () {
      final result = latestRequestPerTitle([
        req(1, 10, DateTime(2026, 10, 1)),
        req(2, 20, DateTime(2026, 10, 2)),
        req(3, 10, DateTime(2026, 10, 5)),
        req(4, 10, DateTime(2026, 10, 3)),
        // Same tmdb id but a show: a different title.
        req(5, 10, DateTime(2026, 10, 4), kind: DiscoverMediaKind.tv),
      ]);
      expect(result.map((r) => r.id), [2, 3, 5]);
    });
  });
}
