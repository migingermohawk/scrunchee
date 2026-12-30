import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/services/seerr_client.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/utils/media_server_http_client.dart';

import '../test_helpers/prefs.dart';

/// UI-04 (revised, user 2026-12-23): Discovery hides titles the library already has even when
/// Seerr hasn't caught up (status "unknown" or "not requested"), using the app's own library index.
/// Places that show titles on purpose (Search, My Requests) keep them, with the green tick.
void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  // In the library, but Seerr says "unknown" (the Klaus case) or "not requested".
  const klaus = DiscoverMediaItem(
    tmdbId: 508965,
    title: 'Klaus',
    mediaType: DiscoverMediaKind.movie,
    requestStatus: RequestStatus.unknown,
  );
  const ownedShow = DiscoverMediaItem(
    tmdbId: 70,
    title: 'Owned show',
    mediaType: DiscoverMediaKind.tv,
    requestStatus: RequestStatus.notRequested,
  );
  // Seerr already knows it's there: hidden as before (BACKLOG-AA1).
  const seerrAvailable = DiscoverMediaItem(
    tmdbId: 80,
    title: 'Available',
    mediaType: DiscoverMediaKind.movie,
    requestStatus: RequestStatus.available,
  );
  const toRequest = DiscoverMediaItem(
    tmdbId: 90,
    title: 'Not in the library',
    mediaType: DiscoverMediaKind.movie,
    requestStatus: RequestStatus.notRequested,
  );
  // Same TMDB id as the owned show, but a movie: not owned.
  const sameIdMovie = DiscoverMediaItem(
    tmdbId: 70,
    title: 'Movie 70',
    mediaType: DiscoverMediaKind.movie,
    requestStatus: RequestStatus.notRequested,
  );
  const row = [klaus, ownedShow, seerrAvailable, toRequest, sameIdMovie];

  SeerrProvider provider({Set<int> movies = const {508965}, Set<int> shows = const {70}}) {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final seerr = SeerrProvider(
      registry: RequestServiceRegistry(db),
      profileRegistry: ProfileRequestServiceRegistry(db),
    );
    seerr.libraryIndex = ({required isShow}) async => isShow ? shows : movies;
    addTearDown(seerr.dispose);
    return seerr;
  }

  test('an owned title Seerr calls unknown or not requested is hidden from a Discovery row', () async {
    final seerr = provider();
    await seerr.loadLibraryIndex();
    expect(seerr.prepareForDiscovery(row), [toRequest, sameIdMovie]);
  });

  test('without the index, only what Seerr knows is hidden (as before)', () {
    final seerr = provider();
    expect(seerr.prepareForDiscovery(row), [klaus, ownedShow, toRequest, sameIdMovie]);
  });

  test('Search and My Requests keep owned titles (they show the green tick instead)', () async {
    final seerr = provider();
    await seerr.loadLibraryIndex();
    // Search and the My Requests row go through overlayRequestStatus, not prepareForDiscovery.
    expect(overlayRequestStatus(row, seerr.myRequests), row);
  });

  test('a late index hides owned titles at once, except cards already on screen (until a refresh)', () async {
    final seerr = provider();
    seerr.debugUseClient(
      SeerrClient(
        baseUrl: 'https://seerr.example.com',
        httpClient: MediaServerHttpClient(
          baseUrl: 'https://seerr.example.com',
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'results': <Object>[],
                'pageInfo': {'pages': 1, 'page': 1, 'results': 0},
              }),
              200,
              headers: {'content-type': 'application/json'},
            ),
          ),
        ),
      ),
    );
    // A row with Klaus was built before the index came in; the owned show hasn't been shown yet.
    expect(seerr.prepareForDiscovery(const [klaus, toRequest]), [klaus, toRequest]);
    var notified = 0;
    seerr.addListener(() => notified++);
    await seerr.loadLibraryIndex();
    expect(notified, 1, reason: 'rows not built yet pick the index up');
    expect(seerr.prepareForDiscovery(const [klaus, toRequest]), [klaus, toRequest], reason: 'no card disappears');
    expect(seerr.prepareForDiscovery(const [ownedShow, sameIdMovie]), [sameIdMovie], reason: 'never shown: hidden');

    // A list refresh lays the rows out again: the whole index applies.
    await seerr.refresh();
    expect(seerr.prepareForDiscovery(row), [toRequest, sameIdMovie]);
  });

  test('an index that fails is tried again at the next load', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final seerr = SeerrProvider(
      registry: RequestServiceRegistry(db),
      profileRegistry: ProfileRequestServiceRegistry(db),
    );
    addTearDown(seerr.dispose);
    var calls = 0;
    seerr.libraryIndex = ({required isShow}) async {
      calls++;
      if (calls <= 2) throw StateError('no server online yet');
      return isShow ? const <int>{} : const {508965};
    };
    await seerr.loadLibraryIndex(); // no server online yet: nothing applied, nothing cached
    await seerr.loadLibraryIndex(); // now it answers
    expect(seerr.prepareForDiscovery([klaus]), isEmpty);
  });
}
