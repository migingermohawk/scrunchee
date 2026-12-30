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

/// SP-14 (library checks four at a time, "not in the library" remembered),
/// SP-17 (a request or cancel reloads only the request lists).
void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  /// A request Seerr lists with media status [mediaStatus] (1 = not requested yet).
  Map<String, Object?> request(int id, int tmdbId, {int mediaStatus = 1}) => {
    'id': id,
    'status': 2,
    'createdAt': '2026-12-01T10:00:00.000Z',
    'media': {'tmdbId': tmdbId, 'mediaType': 'movie', 'status': mediaStatus},
  };

  late List<Map<String, Object?>> served;
  var discover = <Map<String, Object?>>[];
  late List<String> paths;

  SeerrProvider provider() {
    paths = [];
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final seerr = SeerrProvider(
      registry: RequestServiceRegistry(db),
      profileRegistry: ProfileRequestServiceRegistry(db),
    );
    seerr.debugUseClient(
      SeerrClient(
        baseUrl: 'https://seerr.example.com',
        httpClient: MediaServerHttpClient(
          baseUrl: 'https://seerr.example.com',
          client: MockClient((req) async {
            paths.add(req.url.path);
            if (req.url.path == '/api/v1/request') {
              return http.Response(jsonEncode({'results': served}), 200, headers: {'content-type': 'application/json'});
            }
            if (req.url.path.startsWith('/api/v1/discover/movies') && req.url.queryParameters['page'] == '1') {
              return http.Response(
                jsonEncode({'results': discover}),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (req.url.path.startsWith('/api/v1/discover')) {
              return http.Response(jsonEncode({'results': []}), 200, headers: {'content-type': 'application/json'});
            }
            return http.Response('{}', 404, headers: {'content-type': 'application/json'});
          }),
        ),
      ),
    );
    addTearDown(seerr.dispose);
    return seerr;
  }

  group('library check (SP-14)', () {
    test('runs four at a time, and a "no" is not asked again', () async {
      served = [for (var i = 1; i <= 10; i++) request(i, 100 + i)];
      final seerr = provider();
      final asked = <int>[];
      var inFlight = 0;
      var maxInFlight = 0;
      seerr.libraryLookup = (item) async {
        asked.add(item.tmdbId);
        inFlight++;
        if (inFlight > maxInFlight) maxInFlight = inFlight;
        await Future<void>.delayed(const Duration(milliseconds: 5));
        inFlight--;
        return item.tmdbId == 103;
      };

      await seerr.pollRequests();
      expect(maxInFlight, 4);
      expect(asked, hasLength(10));
      expect(seerr.myRequests.where((r) => r.status == RequestStatus.available).map((r) => r.media.tmdbId), [103]);

      asked.clear();
      await seerr.pollRequests();
      expect(asked, isEmpty, reason: 'yes and no answers are both kept for the session');
    });

    test('with the library index in, no server is asked at all', () async {
      served = [request(1, 101), request(2, 102)];
      final seerr = provider();
      var asked = 0;
      seerr.libraryLookup = (_) async {
        asked++;
        return false;
      };
      seerr.libraryIndex = ({required isShow}) async => isShow ? <int>{} : {102};
      await seerr.loadLibraryIndex();

      await seerr.pollRequests();
      expect(asked, 0);
      expect(seerr.myRequests.firstWhere((r) => r.media.tmdbId == 102).status, RequestStatus.available);
    });

    test('a failed check is asked again next time', () async {
      served = [request(1, 101)];
      final seerr = provider();
      var calls = 0;
      seerr.libraryLookup = (_) async {
        calls++;
        if (calls == 1) throw StateError('server busy');
        return false;
      };
      await seerr.pollRequests();
      await seerr.pollRequests();
      expect(calls, 2);
    });
  });

  group('after a request or cancel (SP-17)', () {
    test('only the request lists are fetched', () async {
      served = [request(1, 101, mediaStatus: 2)];
      final seerr = provider();
      var notified = 0;
      seerr.addListener(() => notified++);

      await seerr.refreshRequests();

      expect(paths, contains('/api/v1/request'));
      expect(paths.where((p) => p.startsWith('/api/v1/discover')), isEmpty, reason: 'Discover and Trending stay');
      expect(seerr.myRequests.single.media.tmdbId, 101);
      expect(notified, 1);

      await seerr.refreshRequests();
      expect(notified, 1, reason: 'nothing changed, nothing announced');
    });

    test('a cancelled title can be suggested again once no request for it is left', () async {
      discover = [
        {
          'id': 101,
          'title': 'Requested film',
          'mediaInfo': {'status': 2},
        },
        {'id': 102, 'title': 'Other film'},
      ];
      served = [request(1, 101, mediaStatus: 2)];
      final seerr = provider();
      await seerr.refresh();
      expect(seerr.prepareForDiscovery(seerr.discoverMovies).map((i) => i.tmdbId), [102]);

      served = [];
      await seerr.refreshRequests(cancelled: seerr.discoverMovies.first);
      expect(seerr.prepareForDiscovery(seerr.discoverMovies).map((i) => i.tmdbId), [101, 102]);
    });

    test('still requested by someone else: it stays hidden', () async {
      discover = [
        {
          'id': 101,
          'title': 'Requested film',
          'mediaInfo': {'status': 2},
        },
      ];
      served = [request(1, 101, mediaStatus: 2)];
      final seerr = provider();
      await seerr.refresh();

      served = [request(2, 101, mediaStatus: 2)];
      await seerr.refreshRequests(cancelled: seerr.discoverMovies.first);
      expect(seerr.prepareForDiscovery(seerr.discoverMovies), isEmpty);
    });
  });
}
