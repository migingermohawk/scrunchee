import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/services/search/phrase_query.dart';
import 'package:scrunchee/services/seerr_client.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/utils/media_server_http_client.dart';

import '../test_helpers/prefs.dart';

/// Feature 47: [SeerrProvider.searchTheme] against a fake Seerr — genre ids
/// by kind, the TV keyword fallback for genres TV doesn't have, the thin
/// genre+keyword fallback, and the in-library split.
void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  final calls = <Uri>[];

  Map<String, Object?> movie(int id, {int? status}) => {
    'id': id,
    'mediaType': 'movie',
    'title': 'Movie $id',
    if (status != null) 'mediaInfo': {'status': status, 'tmdbId': id},
  };
  Map<String, Object?> show(int id) => {'id': id, 'mediaType': 'tv', 'name': 'Show $id'};

  SeerrProvider providerWith(Object? Function(Uri url) route) {
    calls.clear();
    final mock = MockClient((request) async {
      calls.add(request.url);
      return http.Response(jsonEncode(route(request.url)), 200, headers: {'content-type': 'application/json'});
    });
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final seerr = SeerrProvider(
      registry: RequestServiceRegistry(db),
      profileRegistry: ProfileRequestServiceRegistry(db),
    );
    seerr.debugUseClient(
      SeerrClient(
        baseUrl: 'https://seerr.example.com',
        httpClient: MediaServerHttpClient(baseUrl: 'https://seerr.example.com', client: mock),
      ),
    );
    addTearDown(seerr.dispose);
    return seerr;
  }

  Object? genreSlider(Uri url) => url.path.endsWith('/movie')
      ? [
          {'id': 28, 'name': 'Action', 'backdrops': []},
          {'id': 27, 'name': 'Horror', 'backdrops': []},
        ]
      : [
          {'id': 10759, 'name': 'Action & Adventure', 'backdrops': []},
        ];

  test('"Halloween movies": keyword discover, split by what Seerr says is in the library', () async {
    final seerr = providerWith((url) {
      if (url.path == '/api/v1/search/keyword') {
        return {
          'results': [
            {'id': 3335, 'name': 'halloween'},
          ],
        };
      }
      if (url.path.startsWith('/api/v1/discover/genreslider')) return genreSlider(url);
      if (url.path == '/api/v1/discover/movies') {
        expect(url.queryParameters['keywords'], '3335');
        return {
          'results': url.queryParameters['page'] == '1' ? [movie(1, status: 5), movie(2)] : [movie(3)],
        };
      }
      fail('unexpected ${url.path}');
    });

    final r = await seerr.searchTheme(PhraseQuery.parse('Halloween movies'));
    expect(r.inLibrary.map((i) => i.tmdbId), [1]);
    expect(r.toRequest.map((i) => i.tmdbId), [2, 3]);
    expect(calls.where((u) => u.path == '/api/v1/discover/tv'), isEmpty);
  });

  test('"scary shows": TV has no Horror genre, so it searches the horror keyword', () async {
    final seerr = providerWith((url) {
      if (url.path == '/api/v1/search/keyword') {
        expect(url.queryParameters['query'], 'horror');
        return {
          'results': [
            {'id': 315058, 'name': 'horror'},
          ],
        };
      }
      if (url.path.startsWith('/api/v1/discover/genreslider')) return genreSlider(url);
      if (url.path == '/api/v1/discover/tv') {
        expect(url.queryParameters['keywords'], '315058');
        expect(url.queryParameters.containsKey('genre'), isFalse);
        return {
          'results': [show(7)],
        };
      }
      fail('unexpected ${url.path}');
    });

    final r = await seerr.searchTheme(PhraseQuery.parse('scary shows'));
    expect(r.toRequest.map((i) => i.tmdbId), [7]);
  });

  test('"action summer movies": too few with genre + keyword → keyword alone', () async {
    final seerr = providerWith((url) {
      if (url.path == '/api/v1/search/keyword') {
        return {
          'results': [
            {'id': 13088, 'name': 'summer'},
          ],
        };
      }
      if (url.path.startsWith('/api/v1/discover/genreslider')) return genreSlider(url);
      if (url.path == '/api/v1/discover/movies') {
        final withGenre = url.queryParameters['genre'] == '28';
        return {
          'results': withGenre ? [movie(1)] : [movie(1), movie(2), movie(3), movie(4), movie(5)],
        };
      }
      fail('unexpected ${url.path}');
    });

    final r = await seerr.searchTheme(PhraseQuery.parse('action summer movies'));
    expect(r.toRequest.length, greaterThanOrEqualTo(5));
    expect(calls.any((u) => u.path == '/api/v1/discover/movies' && u.queryParameters['genre'] == '28'), isTrue);
  });

  test('"recommend an action movie": genre only, rated sort', () async {
    final seerr = providerWith((url) {
      if (url.path.startsWith('/api/v1/discover/genreslider')) return genreSlider(url);
      if (url.path == '/api/v1/discover/movies') {
        expect(url.queryParameters['genre'], '28');
        expect(url.queryParameters['sortBy'], 'vote_average.desc');
        return {
          'results': [movie(9)],
        };
      }
      fail('unexpected ${url.path}');
    });

    final r = await seerr.searchTheme(PhraseQuery.parse('recommend an action movie'));
    expect(r.toRequest.single.tmdbId, 9);
    expect(calls.where((u) => u.path == '/api/v1/search/keyword'), isEmpty);
  });

  test('a plain title search does no theme lookup', () async {
    final seerr = providerWith((url) => fail('unexpected ${url.path}'));
    expect((await seerr.searchTheme(PhraseQuery.parse('Hotel Transylvania'))).isEmpty, isTrue);
  });
}
