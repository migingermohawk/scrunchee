import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/exceptions/media_server_exceptions.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/seerr_media_detail.dart';
import 'package:scrunchee/media/seerr_request_options.dart';
import 'package:scrunchee/services/seerr_client.dart';
import 'package:scrunchee/utils/media_server_http_client.dart';

// Fixture JSON shapes below are copied verbatim from a real Seerr server's
// responses (captured via test_live/seerr/api_probe_live_test.dart), not
// guessed from documentation — see that file's printed output for the
// exact source. The /request shape is the one exception: no existing
// requests were available to inspect on the live test account, so that
// fixture follows Overseerr's documented conventions instead and is
// flagged as such in seerr_client.dart.
const _movieResultJson = '''
{
  "id": 1339713,
  "mediaType": "movie",
  "originalTitle": "Obsession",
  "overview": "After breaking the mysterious \\"One Wish Willow\\"...",
  "releaseDate": "2026-05-13",
  "title": "Obsession",
  "backdropPath": "/rZfmzpixLKLR3Hg2u0WgC7XLFl8.jpg",
  "posterPath": "/bRwnj8WEKBCvmfeUNOukJPwB43K.jpg",
  "mediaInfo": {
    "id": 2738,
    "mediaType": "movie",
    "tmdbId": 1339713,
    "status": 5,
    "status4k": 1
  }
}
''';

const _tvResultJson = '''
{
  "id": 243206,
  "firstAirDate": "2026-07-03",
  "mediaType": "tv",
  "name": "Pritam and Pedro",
  "overview": "The dynamic between the two contrasting personalities...",
  "backdropPath": "/eAXSlqAJwpdsZ59G10lao9OJ4SG.jpg",
  "posterPath": "/lC0MtWrnC0SZICFHazagIfVKy0x.jpg",
  "voteAverage": 7.8
}
''';

MediaServerHttpClient _httpFor(http.Client mockClient) =>
    MediaServerHttpClient(baseUrl: 'https://seerr.example.com', client: mockClient);

void main() {
  group('SeerrClient landing pages (Feature 44)', () {
    http.Response json(Object body) =>
        http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});

    test('discoverFiltered sends the movie date window, studio and sort', () async {
      final mock = MockClient((request) async {
        final q = request.url.queryParameters;
        expect(request.url.path, '/api/v1/discover/movies');
        expect(q['studio'], '420');
        expect(q['genre'], '28');
        expect(q['sortBy'], 'popularity.desc');
        expect(q['primaryReleaseDateGte'], '2026-06-19');
        expect(q['primaryReleaseDateLte'], '2026-10-17');
        expect(q.containsKey('network'), isFalse);
        expect(q.containsKey('firstAirDateGte'), isFalse);
        return json({
          'results': [jsonDecode(_movieResultJson)],
        });
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));
      final items = await client.discoverFiltered(
        DiscoverMediaKind.movie,
        genre: 28,
        studio: 420,
        network: 213,
        releasedFrom: DateTime(2026, 6, 19),
        releasedTo: DateTime(2026, 10, 17),
      );
      expect(items.single.tmdbId, 1339713);
    });

    test('discoverFiltered on TV uses firstAirDate, network and the platform region', () async {
      final mock = MockClient((request) async {
        final q = request.url.queryParameters;
        expect(request.url.path, '/api/v1/discover/tv');
        expect(q['network'], '213');
        expect(q['watchProviders'], '8');
        expect(q['watchRegion'], 'GB');
        expect(q['firstAirDateGte'], '2026-10-18');
        expect(q['sortBy'], 'vote_average.desc');
        expect(q['voteCountGte'], '200');
        expect(q.containsKey('studio'), isFalse);
        return json({'results': []});
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));
      await client.discoverFiltered(
        DiscoverMediaKind.tv,
        studio: 420,
        network: 213,
        watchProvider: 8,
        sortBy: 'vote_average.desc',
        voteCountGte: 200,
        releasedFrom: DateTime(2026, 10, 18),
      );
    });

    test('searchCompanies parses TMDB company results', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/search/company');
        expect(request.url.queryParameters['query'], 'A24');
        return json({
          'results': [
            {'id': 41077, 'name': 'A24', 'logoPath': '/a24.png'},
          ],
        });
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));
      final companies = await client.searchCompanies('A24');
      expect(companies.single.id, 41077);
      expect(companies.single.logoPath, '/a24.png');
    });

    test('fetchPersonCombinedCredits keeps crew jobs and cast vote counts, deduped', () async {
      final movie = jsonDecode(_movieResultJson) as Map<String, dynamic>;
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/person/525/combined_credits');
        return json({
          'cast': [
            {...movie, 'voteCount': 900},
            {...movie, 'voteCount': 900},
          ],
          'crew': [
            {...movie, 'job': 'Director'},
            {...jsonDecode(_tvResultJson) as Map<String, dynamic>, 'job': 'Producer'},
          ],
        });
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));
      final credits = await client.fetchPersonCombinedCredits(525);
      expect(credits.cast, hasLength(1));
      expect(credits.cast.single.voteCount, 900);
      expect(credits.crew.map((c) => c.job), ['Director', 'Producer']);
    });
  });

  group('SeerrClient phrase-search theme (Feature 47)', () {
    // Shapes captured live 2026-10-15 (/api/v1/search/keyword?query=halloween).
    test('searchKeywords puts the exact name first', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/search/keyword');
        expect(request.url.queryParameters['query'], 'halloween');
        return http.Response(
          jsonEncode({
            'results': [
              {'id': 232795, 'name': 'halloween night'},
              {'id': 3335, 'name': 'halloween'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));
      final result = await client.searchKeywords('halloween');
      expect(result.map((k) => k.id), [3335, 232795]);
    });

    test('discoverByTheme ANDs keywords + genres and sends the rated sort with a vote floor', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/discover/movies');
        expect(request.url.queryParameters['keywords'], '3335,13088');
        expect(request.url.queryParameters['genre'], '28');
        expect(request.url.queryParameters['sortBy'], 'vote_average.desc');
        expect(request.url.queryParameters['voteCountGte'], '${SeerrClient.themeRatedMinVotes}');
        expect(request.url.queryParameters['certificationLte'], '12A');
        return http.Response(
          jsonEncode({
            'results': [jsonDecode(_movieResultJson)],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));
      final result = await client.discoverByTheme(
        DiscoverMediaKind.movie,
        keywords: const [3335, 13088],
        genres: const [28],
        rated: true,
        maxCertification: '12A',
      );
      expect(result.single.tmdbId, 1339713);
    });

    test('discoverByTheme defaults to TMDB popularity (no sortBy)', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/discover/tv');
        expect(request.url.queryParameters.containsKey('sortBy'), isFalse);
        expect(request.url.queryParameters['keywords'], '207317');
        return http.Response(jsonEncode({'results': []}), 200, headers: {'content-type': 'application/json'});
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));
      await client.discoverByTheme(DiscoverMediaKind.tv, keywords: const [207317]);
    });
  });

  group('SeerrClient watch providers (BACKLOG-AA2)', () {
    test('fetchWatchProviders sorts by displayPriority and maps logo', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/watchproviders/movies');
        expect(request.url.queryParameters['watchRegion'], 'GB');
        return http.Response(
          jsonEncode([
            {'id': 2, 'name': 'B', 'logoPath': '/b.jpg', 'displayPriority': 5},
            {'id': 1, 'name': 'A', 'logoPath': '/a.jpg', 'displayPriority': 1},
          ]),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));
      final result = await client.fetchWatchProviders(DiscoverMediaKind.movie, 'GB');
      expect(result.map((p) => p.tmdbCompanyId), [1, 2]);
      expect(result.first.logoPath, '/a.jpg');
    });

    test('discover calls pass provider, region and popularity sort', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/discover/tv');
        expect(request.url.queryParameters['watchProviders'], '8');
        expect(request.url.queryParameters['watchRegion'], 'GB');
        expect(request.url.queryParameters['sortBy'], 'popularity.desc');
        return http.Response(jsonEncode({'results': []}), 200, headers: {'content-type': 'application/json'});
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));
      await client.fetchDiscoverTv(watchProvider: 8);
    });

    // BACKLOG-X4 follow-up (2026-10-12): UK-strict cap, TV included.
    test('a rating cap is sent as a GB certificationLte for TV too', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/discover/tv');
        expect(request.url.queryParameters['certificationLte'], '12');
        expect(request.url.queryParameters['certificationCountry'], 'GB');
        return http.Response(jsonEncode({'results': []}), 200, headers: {'content-type': 'application/json'});
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));
      await client.fetchDiscoverTv(maxCertification: '12', watchProvider: 8);
    });

    test('a capped genre grid goes through the filterable discover route', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/discover/movies');
        expect(request.url.queryParameters['genre'], '35');
        expect(request.url.queryParameters['certificationLte'], '12A');
        expect(request.url.queryParameters['certificationCountry'], 'GB');
        return http.Response(jsonEncode({'results': []}), 200, headers: {'content-type': 'application/json'});
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));
      await client.fetchMoviesByGenre(35, maxCertification: '12A');
    });
  });

  group('SeerrClient.login', () {
    test('stores the session cookie for subsequent requests', () async {
      Map<String, String>? capturedHeaders;
      final mock = MockClient((request) async {
        if (request.url.path == '/api/v1/auth/local') {
          expect(jsonDecode(request.body), {'email': 'user@example.com', 'password': 'hunter2'});
          return http.Response(
            '{"email":"user@example.com"}',
            200,
            headers: {'set-cookie': 'connect.sid=abc123; Path=/; HttpOnly'},
          );
        }
        capturedHeaders = request.headers;
        return http.Response('{}', 200);
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      await client.login('user@example.com', 'hunter2');
      await client.checkHealth();

      expect(capturedHeaders?['Cookie'], 'connect.sid=abc123');
    });

    test('throws when login fails', () async {
      final mock = MockClient((request) async => http.Response('{"message":"Invalid credentials"}', 401));
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      await expectLater(client.login('user@example.com', 'wrong'), throwsA(anything));
    });

    test('fetches the current user id from /api/v1/auth/me so fetchMyRequests can be scoped to just them', () async {
      final mock = MockClient((request) async {
        if (request.url.path == '/api/v1/auth/local') {
          return http.Response(
            '{"email":"user@example.com"}',
            200,
            headers: {'set-cookie': 'connect.sid=abc123; Path=/; HttpOnly'},
          );
        }
        if (request.url.path == '/api/v1/auth/me') {
          return http.Response(
            '{"id": 7, "email": "user@example.com"}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        expect(request.url.path, '/api/v1/request');
        // Regression guard: without this param, /api/v1/request returns
        // every user's requests, not just the logged-in one's.
        expect(request.url.queryParameters['requestedBy'], '7');
        return http.Response(jsonEncode({'results': <dynamic>[]}), 200, headers: {'content-type': 'application/json'});
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      await client.login('user@example.com', 'hunter2');
      await client.fetchMyRequests();
    });

    test('fetchServerRequests does not scope /api/v1/request to the current user (BACKLOG-AA1)', () async {
      final mock = MockClient((request) async {
        if (request.url.path == '/api/v1/auth/local') {
          return http.Response(
            '{"email":"user@example.com"}',
            200,
            headers: {'set-cookie': 'connect.sid=abc123; Path=/; HttpOnly'},
          );
        }
        if (request.url.path == '/api/v1/auth/me') {
          return http.Response('{"id": 7}', 200, headers: {'content-type': 'application/json'});
        }
        expect(request.url.path, '/api/v1/request');
        expect(request.url.queryParameters.containsKey('requestedBy'), isFalse);
        return http.Response(jsonEncode({'results': <dynamic>[]}), 200, headers: {'content-type': 'application/json'});
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      await client.login('user@example.com', 'hunter2');
      await client.fetchServerRequests();
    });

    test('fetchServerRequests drops the X-Api-User impersonation so non-admin profiles still see everyone', () async {
      final seen = <String, String?>{};
      final mock = MockClient((request) async {
        if (request.url.path == '/api/v1/auth/me') {
          return http.Response('{"id": 7}', 200, headers: {'content-type': 'application/json'});
        }
        seen[request.url.queryParameters.containsKey('requestedBy') ? 'mine' : 'server'] =
            request.headers['X-Api-User'];
        return http.Response(jsonEncode({'results': <dynamic>[]}), 200, headers: {'content-type': 'application/json'});
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      await client.authenticateWithApiKey(apiKey: 'k', seerrUserId: 7);
      await client.fetchMyRequests();
      await client.fetchServerRequests();

      expect(seen['mine'], '7');
      expect(seen['server'], '1');
    });

    test(
      'fetchMyRequests omits requestedBy when the current user id was never resolved (e.g. /auth/me failed)',
      () async {
        final mock = MockClient((request) async {
          if (request.url.path == '/api/v1/auth/local') {
            return http.Response(
              '{"email":"user@example.com"}',
              200,
              headers: {'set-cookie': 'connect.sid=abc123; Path=/; HttpOnly'},
            );
          }
          if (request.url.path == '/api/v1/auth/me') {
            return http.Response('{"message":"unreachable"}', 500);
          }
          expect(request.url.path, '/api/v1/request');
          expect(request.url.queryParameters.containsKey('requestedBy'), isFalse);
          return http.Response(
            jsonEncode({'results': <dynamic>[]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        });
        final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

        await client.login('user@example.com', 'hunter2');
        await client.fetchMyRequests();
      },
    );
  });

  group('SeerrClient.authenticateWithApiKey', () {
    test('sends X-Api-Key/X-Api-User headers instead of a cookie, and fetches the current user id', () async {
      Map<String, String>? capturedHeaders;
      final mock = MockClient((request) async {
        if (request.url.path == '/api/v1/auth/me') {
          expect(request.headers['X-Api-Key'], 'admin-key-123');
          expect(request.headers['X-Api-User'], '42');
          return http.Response(
            '{"id": 42, "email": "user@example.com"}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        capturedHeaders = request.headers;
        return http.Response(jsonEncode({'results': <dynamic>[]}), 200, headers: {'content-type': 'application/json'});
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      await client.authenticateWithApiKey(apiKey: 'admin-key-123', seerrUserId: 42);
      await client.fetchMyRequests();

      expect(capturedHeaders?['X-Api-Key'], 'admin-key-123');
      expect(capturedHeaders?['X-Api-User'], '42');
      expect(capturedHeaders?.containsKey('Cookie'), isFalse);
    });
  });

  group('SeerrClient.authenticateViaPlugin (V1 security)', () {
    MediaServerHttpClient proxyHttp(http.Client mock) =>
        MediaServerHttpClient(baseUrl: 'https://jf.example.com/ScrunchSync/v1/seerr', client: mock);

    test('calls the plugin proxy with the Jellyfin session and never sends a Seerr key', () async {
      final seen = <http.BaseRequest>[];
      final mock = MockClient((request) async {
        seen.add(request);
        if (request.url.path.endsWith('/auth/me')) {
          return http.Response('{"id": 42, "permissions": 32}', 200, headers: {'content-type': 'application/json'});
        }
        return http.Response(jsonEncode({'results': <dynamic>[]}), 200, headers: {'content-type': 'application/json'});
      });
      final client = SeerrClient(baseUrl: 'unused', httpClient: proxyHttp(mock));

      await client.authenticateViaPlugin(jellyfinHeaders: const {'X-Emby-Token': 'jf-token'});
      await client.fetchMyRequests();

      expect(seen.first.url.path, '/ScrunchSync/v1/seerr/api/v1/auth/me');
      expect(seen.last.url.path, '/ScrunchSync/v1/seerr/api/v1/request');
      expect(seen.last.url.queryParameters['requestedBy'], '42');
      for (final r in seen) {
        expect(r.headers['X-Emby-Token'], 'jf-token');
        expect(r.headers.containsKey('X-Api-Key'), isFalse);
        expect(r.headers.containsKey('X-Api-User'), isFalse);
      }
    });

    test('asks the plugin for the server-wide list instead of impersonating the admin', () async {
      http.BaseRequest? listCall;
      final mock = MockClient((request) async {
        if (request.url.path.endsWith('/auth/me')) {
          return http.Response('{"id": 42}', 200, headers: {'content-type': 'application/json'});
        }
        listCall = request;
        return http.Response(jsonEncode({'results': <dynamic>[]}), 200, headers: {'content-type': 'application/json'});
      });
      final client = SeerrClient(baseUrl: 'unused', httpClient: proxyHttp(mock));

      await client.authenticateViaPlugin(jellyfinHeaders: const {'X-Emby-Token': 'jf-token'});
      await client.fetchServerRequests();

      expect(listCall?.headers['X-Scrunchee-Scope'], 'server');
      expect(listCall?.headers.containsKey('X-Api-User'), isFalse);
      expect(listCall?.url.queryParameters.containsKey('requestedBy'), isFalse);
    });

    test('throws when the plugin refuses (e.g. the profile is not paired)', () async {
      final mock = MockClient((_) async => http.Response('not paired', 403));
      final client = SeerrClient(baseUrl: 'unused', httpClient: proxyHttp(mock));

      expect(
        () => client.authenticateViaPlugin(jellyfinHeaders: const {'X-Emby-Token': 'jf-token'}),
        throwsA(isA<MediaServerHttpException>()),
      );
    });
  });

  group('SeerrClient.fetchDiscoverMovies', () {
    test('parses the real movie result shape', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/discover/movies');
        return http.Response('{"results": [$_movieResultJson]}', 200, headers: {'content-type': 'application/json'});
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final results = await client.fetchDiscoverMovies();

      expect(results, hasLength(1));
      final item = results.first;
      expect(item.tmdbId, 1339713);
      expect(item.title, 'Obsession');
      expect(item.mediaType, DiscoverMediaKind.movie);
      expect(item.year, 2026);
      expect(item.posterPath, '/bRwnj8WEKBCvmfeUNOukJPwB43K.jpg');
      // mediaInfo.status: 5 → available (verified against a real title with
      // an active serviceUrl on the live server).
      expect(item.requestStatus, RequestStatus.available);
    });
  });

  group('SeerrClient.fetchDiscoverTv', () {
    test('parses the real TV result shape (name/firstAirDate, no mediaInfo)', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/discover/tv');
        return http.Response('{"results": [$_tvResultJson]}', 200, headers: {'content-type': 'application/json'});
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final results = await client.fetchDiscoverTv();

      expect(results, hasLength(1));
      final item = results.first;
      expect(item.tmdbId, 243206);
      expect(item.title, 'Pritam and Pedro');
      expect(item.mediaType, DiscoverMediaKind.tv);
      expect(item.year, 2026);
      // No mediaInfo field at all → not requested (verified live: an
      // unrequested title has no mediaInfo key, not a null one).
      expect(item.requestStatus, RequestStatus.notRequested);
    });
  });

  group('SeerrClient.search', () {
    test('filters out person results, keeping only movie/tv', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/search');
        expect(request.url.queryParameters['query'], 'star');
        return http.Response(
          jsonEncode({
            'results': [
              jsonDecode(_tvResultJson),
              {'id': 500, 'mediaType': 'person', 'name': 'Some Actor'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final results = await client.search('star');

      expect(results, hasLength(1));
      expect(results.first.title, 'Pritam and Pedro');
      // BACKLOG-X1 follow-up (2026-09-12): voteAverage was parsed then
      // discarded before - now kept, for the search results page's star
      // rating display.
      expect(results.first.voteAverage, 7.8);
    });
  });

  group('SeerrClient.searchPeople', () {
    test('keeps only person results, parsing id/name/profilePath', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/search');
        expect(request.url.queryParameters['query'], 'star');
        return http.Response(
          jsonEncode({
            'results': [
              jsonDecode(_tvResultJson),
              {'id': 500, 'mediaType': 'person', 'name': 'Some Actor', 'profilePath': '/actor.jpg'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final results = await client.searchPeople('star');

      expect(results, hasLength(1));
      expect(results.first.id, 500);
      expect(results.first.name, 'Some Actor');
      expect(results.first.profilePath, '/actor.jpg');
      expect(results.first.character, isNull);
    });

    test('handles a missing profilePath', () async {
      final mock = MockClient(
        (request) async => http.Response(
          jsonEncode({
            'results': [
              {'id': 501, 'mediaType': 'person', 'name': 'No Photo'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        ),
      );
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final results = await client.searchPeople('query');

      expect(results.first.profilePath, isNull);
    });
  });

  group('SeerrClient.requestMedia', () {
    test('posts mediaType and mediaId (tmdbId)', () async {
      Map<String, dynamic>? capturedBody;
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/request');
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('{}', 200);
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      await client.requestMedia(
        const DiscoverMediaItem(tmdbId: 1339713, title: 'Obsession', mediaType: DiscoverMediaKind.movie),
      );

      expect(capturedBody, {'mediaType': 'movie', 'mediaId': 1339713});
    });

    test('includes seasons and is4k only when passed (BACKLOG-Y3 phase 3)', () async {
      Map<String, dynamic>? capturedBody;
      final mock = MockClient((request) async {
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('{}', 200);
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      await client.requestMedia(
        const DiscoverMediaItem(tmdbId: 253, title: 'Star Trek', mediaType: DiscoverMediaKind.tv),
        seasons: [1, 2],
        is4k: true,
      );

      expect(capturedBody, {
        'mediaType': 'tv',
        'mediaId': 253,
        'seasons': [1, 2],
        'is4k': true,
      });
    });

    test(
      'omits is4k when explicitly false, not just when null — a false request body would still be 4K opt-in on the wire',
      () async {
        Map<String, dynamic>? capturedBody;
        final mock = MockClient((request) async {
          capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response('{}', 200);
        });
        final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

        await client.requestMedia(
          const DiscoverMediaItem(tmdbId: 1339713, title: 'Obsession', mediaType: DiscoverMediaKind.movie),
          is4k: false,
        );

        expect(capturedBody!.containsKey('is4k'), isFalse);
      },
    );
  });

  group('SeerrClient.canRequest4k (BACKLOG-Y3 phase 3)', () {
    Future<SeerrClient> clientWithPermissions(int permissions) async {
      final mock = MockClient((request) async {
        return http.Response(
          jsonEncode({'id': 1, 'permissions': permissions}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));
      await client.authenticateWithApiKey(apiKey: 'k', seerrUserId: 1);
      return client;
    }

    test('fails closed before any auth call has completed', () {
      final client = SeerrClient(
        baseUrl: 'https://seerr.example.com',
        httpClient: _httpFor(MockClient((_) async => http.Response('', 200))),
      );
      expect(client.canRequest4k(DiscoverMediaKind.movie), isFalse);
    });

    test('false when the user has neither the general nor kind-specific 4K permission', () async {
      final client = await clientWithPermissions(32); // REQUEST only
      expect(client.canRequest4k(DiscoverMediaKind.movie), isFalse);
      expect(client.canRequest4k(DiscoverMediaKind.tv), isFalse);
    });

    test('true for both kinds via the general REQUEST_4K permission', () async {
      final client = await clientWithPermissions(1024); // REQUEST_4K
      expect(client.canRequest4k(DiscoverMediaKind.movie), isTrue);
      expect(client.canRequest4k(DiscoverMediaKind.tv), isTrue);
    });

    test('kind-specific permission only grants that kind', () async {
      final client = await clientWithPermissions(2048); // REQUEST_4K_MOVIE only
      expect(client.canRequest4k(DiscoverMediaKind.movie), isTrue);
      expect(client.canRequest4k(DiscoverMediaKind.tv), isFalse);
    });

    test('ADMIN bypasses every permission check', () async {
      final client = await clientWithPermissions(2); // ADMIN only
      expect(client.canRequest4k(DiscoverMediaKind.movie), isTrue);
      expect(client.canRequest4k(DiscoverMediaKind.tv), isTrue);
    });
  });

  group('SeerrClient request permissions and options (BACKLOG-AA90)', () {
    Future<SeerrClient> clientWithPermissions(int permissions) async {
      final mock = MockClient((request) async {
        return http.Response(
          jsonEncode({'id': 1, 'permissions': permissions}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));
      await client.authenticateWithApiKey(apiKey: 'k', seerrUserId: 1);
      return client;
    }

    const movie = DiscoverMediaKind.movie;
    const tv = DiscoverMediaKind.tv;

    test('may request: request, the movie/TV one, manage requests or admin; yes while unknown', () async {
      final unknown = SeerrClient(
        baseUrl: 'https://seerr.example.com',
        httpClient: _httpFor(MockClient((_) async => http.Response('', 200))),
      );
      expect(unknown.canRequest(movie), isTrue);
      expect((await clientWithPermissions(32)).canRequest(movie), isTrue); // REQUEST
      expect((await clientWithPermissions(262144)).canRequest(movie), isTrue); // REQUEST_MOVIE
      expect((await clientWithPermissions(262144)).canRequest(tv), isFalse);
      expect((await clientWithPermissions(524288)).canRequest(tv), isTrue); // REQUEST_TV
      expect((await clientWithPermissions(16)).canRequest(tv), isTrue); // MANAGE_REQUESTS
      expect((await clientWithPermissions(2)).canRequest(tv), isTrue); // ADMIN
      expect((await clientWithPermissions(16384)).canRequest(movie), isFalse); // REQUEST_VIEW only
    });

    test('auto-approve: its own bits for a normal request, the 4K bits for a 4K one', () async {
      final normal = await clientWithPermissions(32 | 128); // REQUEST + AUTO_APPROVE
      expect(normal.isAutoApproved(movie), isTrue);
      expect(normal.isAutoApproved(movie, is4k: true), isFalse);
      final fourK = await clientWithPermissions(32 | 1024 | 32768); // REQUEST_4K + AUTO_APPROVE_4K
      expect(fourK.isAutoApproved(movie), isFalse);
      expect(fourK.isAutoApproved(movie, is4k: true), isTrue);
      expect((await clientWithPermissions(32 | 256)).isAutoApproved(tv), isFalse); // movie-only auto-approve
      expect((await clientWithPermissions(32 | 512)).isAutoApproved(tv), isTrue);
      expect((await clientWithPermissions(32)).isAutoApproved(movie), isFalse);
      expect((await clientWithPermissions(16)).isAutoApproved(movie, is4k: true), isTrue); // MANAGE_REQUESTS
    });

    test('advanced options: Advanced Requests, manage requests or admin only; no while unknown', () async {
      final unknown = SeerrClient(
        baseUrl: 'https://seerr.example.com',
        httpClient: _httpFor(MockClient((_) async => http.Response('', 200))),
      );
      expect(unknown.canUseAdvancedRequestOptions, isFalse);
      expect((await clientWithPermissions(32 | 128)).canUseAdvancedRequestOptions, isFalse);
      expect((await clientWithPermissions(32 | 8192)).canUseAdvancedRequestOptions, isTrue);
      expect((await clientWithPermissions(16)).canUseAdvancedRequestOptions, isTrue);
      expect((await clientWithPermissions(2)).canUseAdvancedRequestOptions, isTrue);
    });

    test('requestMedia sends only the choices that were made', () async {
      Map<String, dynamic>? body;
      final mock = MockClient((request) async {
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('{}', 200);
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));
      const item = DiscoverMediaItem(tmdbId: 7, title: 'X', mediaType: DiscoverMediaKind.movie);

      await client.requestMedia(item, choices: const SeerrRequestChoices());
      expect(body, {'mediaType': 'movie', 'mediaId': 7});

      await client.requestMedia(
        item,
        is4k: true,
        choices: const SeerrRequestChoices(serverId: 3, profileId: 5, rootFolder: '/a/b', tags: [25, 28]),
      );
      expect(body, {
        'mediaType': 'movie',
        'mediaId': 7,
        'is4k': true,
        'serverId': 3,
        'profileId': 5,
        'rootFolder': '/a/b',
        'tags': [25, 28],
      });
    });

    test('lists the servers and what one server offers', () async {
      final mock = MockClient((request) async {
        if (request.url.path == '/api/v1/service/radarr') {
          return http.Response(
            jsonEncode([
              {
                'id': 0,
                'name': 'Movies Stream',
                'isDefault': true,
                'is4k': true,
                'activeDirectory': '/s',
                'activeProfileId': 5,
                'activeTags': [25],
              },
              {'id': 1, 'name': 'Movies Download', 'isDefault': true, 'is4k': false},
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        expect(request.url.path, '/api/v1/service/radarr/1');
        return http.Response(
          jsonEncode({
            'profiles': [
              {'id': 9, 'name': 'Download'},
            ],
            'rootFolders': [
              {'id': 1, 'path': '/media/Movies'},
            ],
            'tags': [
              {'id': 20, 'label': 'download'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final servers = await client.fetchRequestServers(DiscoverMediaKind.movie);
      expect(servers.map((s) => (s.id, s.name, s.isDefault, s.is4k)), [
        (0, 'Movies Stream', true, true),
        (1, 'Movies Download', true, false),
      ]);
      expect(servers.first.activeTags, [25]);

      final options = await client.fetchRequestServerOptions(DiscoverMediaKind.movie, 1);
      expect(options.profiles.single.name, 'Download');
      expect(options.rootFolders, ['/media/Movies']);
      expect(options.tags.single.label, 'download');
    });
  });

  group('SeerrClient.fetchMyRequests', () {
    test('splits request-level approval status from media-level availability status', () async {
      // Captured live: a real approved-and-downloading request had
      // request.status: 2 (approved) while its media.status: 3 (processing)
      // — two different enums, not one shared scale (see
      // RequestApprovalStatus's doc comment in discover_media_item.dart).
      final mock = MockClient((request) async {
        if (request.url.path == '/api/v1/request') {
          return http.Response(
            jsonEncode({
              'results': [
                {
                  'id': 544,
                  'status': 2,
                  'type': 'movie',
                  'createdAt': '2026-07-01T12:00:00.000Z',
                  // The real /api/v1/request response has no title/posterPath
                  // here at all (confirmed live) — fetchMyRequests enriches
                  // via a separate detail fetch (mocked below).
                  'media': {'tmdbId': 1339713, 'mediaType': 'movie', 'status': 3},
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        expect(request.url.path, '/api/v1/movie/1339713');
        return http.Response(
          jsonEncode({
            'id': 1339713,
            'title': 'Obsession',
            'mediaInfo': {'status': 3},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final results = await client.fetchMyRequests();

      expect(results, hasLength(1));
      final request = results.first;
      expect(request.id, 544);
      expect(request.approvalStatus, RequestApprovalStatus.approved);
      expect(request.status, RequestStatus.processing);
      expect(request.media.title, 'Obsession');
    });

    test('parses requestedBy and carries it through detail enrichment', () async {
      // Enrichment rebuilds SeerrRequest from the detail-fetch result (see
      // fetchMyRequests) -- this exercises that success path specifically,
      // since a naive rebuild could silently drop requestedByName.
      final mock = MockClient((request) async {
        if (request.url.path == '/api/v1/request') {
          return http.Response(
            jsonEncode({
              'results': [
                {
                  'id': 1,
                  'status': 1,
                  'type': 'movie',
                  'createdAt': '2026-07-01T12:00:00.000Z',
                  'media': {'tmdbId': 1339713, 'mediaType': 'movie', 'status': 1},
                  'requestedBy': {'displayName': 'User5', 'username': 'user5', 'email': 'user5@example.com'},
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'id': 1339713,
            'title': 'Obsession',
            'mediaInfo': {'status': 1},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final results = await client.fetchMyRequests();

      expect(results.single.media.title, 'Obsession');
      expect(results.single.requestedByName, 'User5');
    });

    test('falls back through requestedBy name fields, then to null when none are usable', () async {
      final mock = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'results': [
              {
                'id': 1,
                'status': 1,
                'type': 'movie',
                'createdAt': '2026-07-01T12:00:00.000Z',
                'media': {'tmdbId': 1, 'mediaType': 'movie', 'status': 1},
                'requestedBy': {'displayName': '', 'username': 'user5'},
              },
              {
                'id': 2,
                'status': 1,
                'type': 'movie',
                'createdAt': '2026-07-01T12:00:00.000Z',
                'media': {'tmdbId': 2, 'mediaType': 'movie', 'status': 1},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final results = await client.fetchMyRequests();

      expect(results[0].requestedByName, 'user5');
      expect(results[1].requestedByName, isNull);
    });

    test('falls back to the sparse (title-less) entry when detail enrichment fails', () async {
      final mock = MockClient((request) async {
        if (request.url.path == '/api/v1/request') {
          return http.Response(
            jsonEncode({
              'results': [
                {
                  'id': 1,
                  'status': 1,
                  'type': 'tv',
                  'createdAt': '2026-07-01T12:00:00.000Z',
                  'media': {'tmdbId': 253, 'mediaType': 'tv', 'status': 2},
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{"message":"Internal Server Error"}', 500);
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final results = await client.fetchMyRequests();

      expect(results, hasLength(1));
      expect(results.first.media.tmdbId, 253);
      expect(results.first.media.title, isEmpty);
      expect(results.first.status, RequestStatus.pending);
    });
  });

  group('SeerrClient.fetchTrending', () {
    test('parses mixed movie/tv results using their own mediaType per item', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/discover/trending');
        return http.Response(
          '{"results": [$_movieResultJson, $_tvResultJson]}',
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final results = await client.fetchTrending();

      expect(results, hasLength(2));
      expect(results[0].mediaType, DiscoverMediaKind.movie);
      expect(results[1].mediaType, DiscoverMediaKind.tv);
    });
  });

  group('SeerrClient.fetchGenres', () {
    test('parses the raw JSON array shape (not a {results} envelope)', () async {
      // Captured live from /api/v1/discover/genreslider/movie — a bare
      // array, unlike every other discover endpoint.
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/discover/genreslider/movie');
        return http.Response(
          jsonEncode([
            {
              'id': 28,
              'name': 'Action',
              'backdrops': ['/1AVF2fAevpfi2HP6AEpptG1kg8R.jpg'],
            },
          ]),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final genres = await client.fetchGenres(DiscoverMediaKind.movie);

      expect(genres, hasLength(1));
      expect(genres.first.id, 28);
      expect(genres.first.name, 'Action');
      expect(genres.first.backdropPaths, ['/1AVF2fAevpfi2HP6AEpptG1kg8R.jpg']);
    });
  });

  group('SeerrClient.fetchMoviesByStudio / fetchTvByNetwork', () {
    test('parses the studio metadata bundled alongside results', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/discover/movies/studio/420');
        return http.Response(
          jsonEncode({
            'page': 1,
            'studio': {
              'id': 420,
              'name': 'Marvel Studios',
              'originCountry': 'US',
              'logoPath': '/hUzeosd33nzE5MCNsZxCGEKTXaQ.png',
            },
            'results': [jsonDecode(_movieResultJson)],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final page = await client.fetchMoviesByStudio(420);

      expect(page.company.name, 'Marvel Studios');
      expect(page.company.logoPath, '/hUzeosd33nzE5MCNsZxCGEKTXaQ.png');
      expect(page.items, hasLength(1));
    });

    test('parses the network metadata bundled alongside results', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/discover/tv/network/213');
        return http.Response(
          jsonEncode({
            'page': 1,
            'network': {
              'id': 213,
              'name': 'Netflix',
              'originCountry': '',
              'logoPath': '/wwemzKWzjKYJFfCeiB57q3r4Bcm.png',
            },
            'results': [jsonDecode(_tvResultJson)],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final page = await client.fetchTvByNetwork(213);

      expect(page.company.name, 'Netflix');
      expect(page.items, hasLength(1));
    });
  });

  group('SeerrClient.getMovieDetail / getTvDetail', () {
    test('parses cast, studios, tagline and runtime from a movie detail response', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/movie/1339713');
        return http.Response(
          jsonEncode({
            'id': 1339713,
            'title': 'Obsession',
            'overview': 'A movie about obsession.',
            'tagline': 'Be careful who you wish for…',
            'releaseDate': '2026-05-13',
            'runtime': 108,
            'status': 'Released',
            'backdropPath': '/rZfmzpixLKLR3Hg2u0WgC7XLFl8.jpg',
            'posterPath': '/bRwnj8WEKBCvmfeUNOukJPwB43K.jpg',
            'genres': [
              {'id': 27, 'name': 'Horror'},
            ],
            'productionCompanies': [
              {
                'id': 3172,
                'name': 'Blumhouse Productions',
                'originCountry': 'US',
                'logoPath': '/rzKluDcRkIwHZK2pHsiT667A2Kw.png',
              },
            ],
            'credits': {
              'cast': [
                {
                  'id': 1561370,
                  'name': 'Michael Johnston',
                  'character': 'Bear',
                  'order': 0,
                  'profilePath': '/fbpcCkBzu43kMdlXxEAMuLhseL8.jpg',
                },
              ],
            },
            'mediaInfo': {'status': 5},
            // Real shape captured live (2026-07-12): per-country release
            // entries, several release types per country, not every entry
            // carrying a non-empty certification.
            'releases': {
              'results': [
                {
                  'iso_3166_1': 'US',
                  'release_dates': [
                    {'certification': '', 'type': 1, 'release_date': '2026-04-01T00:00:00.000Z'},
                  ],
                },
                {
                  'iso_3166_1': 'GB',
                  'release_dates': [
                    {'certification': '15', 'type': 3, 'release_date': '2026-05-13T00:00:00.000Z'},
                  ],
                },
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final detail = await client.getMovieDetail(1339713);

      expect(detail.item.title, 'Obsession');
      expect(detail.item.requestStatus, RequestStatus.available);
      expect(detail.tagline, 'Be careful who you wish for…');
      expect(detail.runtimeMinutes, 108);
      expect(detail.genres, hasLength(1));
      expect(detail.genres.single.id, 27);
      expect(detail.genres.single.name, 'Horror');
      expect(detail.studios.single.name, 'Blumhouse Productions');
      expect(detail.cast.single.name, 'Michael Johnston');
      expect(detail.cast.single.character, 'Bear');
      expect(detail.statusLabel, 'Released');
      // GB preferred over US even though US sorts first in the fixture.
      expect(detail.certification, '15');
      expect(detail.ukCertification, '15');
    });

    test('parses mediaInfo.serviceUrl when the title is tracked by Radarr/Sonarr', () async {
      final mock = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'id': 1339713,
            'title': 'Obsession',
            'mediaInfo': {'status': 3, 'serviceUrl': 'http://radarr.example.com/movie/42'},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final detail = await client.getMovieDetail(1339713);

      expect(detail.item.serviceUrl, 'http://radarr.example.com/movie/42');
    });

    test('serviceUrl is null when mediaInfo has no serviceUrl (e.g. via a real Jellyseerr request)', () async {
      final mock = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'id': 1339713,
            'title': 'Obsession',
            'mediaInfo': {'status': 2},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final detail = await client.getMovieDetail(1339713);

      expect(detail.item.serviceUrl, isNull);
    });

    test('parses networks and episodeRunTime from a TV detail response', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/tv/253');
        return http.Response(
          jsonEncode({
            'id': 253,
            'name': 'Star Trek',
            'overview': 'The original series.',
            'firstAirDate': '1966-09-08',
            'episodeRunTime': [50],
            'status': 'Ended',
            'networks': [
              {'id': 6, 'name': 'NBC', 'originCountry': 'US', 'logoPath': '/cm111bsDVlYaC1foL0itvEI4yLG.png'},
            ],
            'genres': <Map<String, dynamic>>[],
            'credits': {'cast': <Map<String, dynamic>>[]},
            // Flatter shape than movies' `releases` — verified live
            // (2026-07-12): no per-release-type breakdown, just one
            // `rating` per country.
            'contentRatings': {
              'results': [
                {'iso_3166_1': 'US', 'rating': 'TV-PG'},
                {'iso_3166_1': 'GB', 'rating': '12'},
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final detail = await client.getTvDetail(253);

      expect(detail.item.title, 'Star Trek');
      expect(detail.runtimeMinutes, 50);
      expect(detail.studios.single.name, 'NBC');
      expect(detail.statusLabel, 'Ended');
      expect(detail.certification, '12');
      expect(detail.ukCertification, '12');
    });

    test('ukCertification has no US fallback (BACKLOG-X4 UK strict)', () async {
      final mock = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'id': 9,
            'name': 'US Only',
            'contentRatings': {
              'results': [
                {'iso_3166_1': 'US', 'rating': 'TV-14'},
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final detail = await client.getTvDetail(9);

      expect(detail.certification, 'TV-14');
      expect(detail.ukCertification, isNull);
    });

    test('merges TMDB seasons with mediaInfo.seasons availability, excludes season 0 (BACKLOG-Y3 phase 3)', () async {
      final mock = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'id': 253,
            'name': 'Star Trek',
            'seasons': [
              {'seasonNumber': 0, 'name': 'Specials', 'episodeCount': 3},
              {'seasonNumber': 1, 'name': 'Season 1', 'episodeCount': 29},
              {'seasonNumber': 2, 'name': 'Season 2', 'episodeCount': 26},
            ],
            'mediaInfo': {
              'status': 4,
              'seasons': [
                {'seasonNumber': 1, 'status': 5, 'status4k': 1},
                {'seasonNumber': 2, 'status': 1, 'status4k': 1},
              ],
            },
            'genres': <Map<String, dynamic>>[],
            'credits': {'cast': <Map<String, dynamic>>[]},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final detail = await client.getTvDetail(253);

      expect(detail.seasons, hasLength(2));
      expect(detail.seasons.map((s) => s.seasonNumber), [1, 2]);
      expect(detail.seasons[0].name, 'Season 1');
      expect(detail.seasons[0].status, RequestStatus.available);
      expect(detail.seasons[1].status, RequestStatus.notRequested);
      expect(detail.seasons[1].status4k, RequestStatus.notRequested);
    });

    test('a season with no mediaInfo entry defaults to notRequested, not a throw', () async {
      final mock = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'id': 253,
            'name': 'Star Trek',
            'seasons': [
              {'seasonNumber': 1, 'name': 'Season 1', 'episodeCount': 29},
            ],
            'genres': <Map<String, dynamic>>[],
            'credits': {'cast': <Map<String, dynamic>>[]},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final detail = await client.getTvDetail(253);

      expect(detail.seasons.single.status, RequestStatus.notRequested);
    });

    test('a movie detail never populates seasons', () async {
      final mock = MockClient((request) async {
        return http.Response(
          jsonEncode({'id': 1339713, 'title': 'Obsession'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final detail = await client.getMovieDetail(1339713);

      expect(detail.seasons, isEmpty);
    });
  });

  group('SeerrClient.getPerson / fetchPersonCredits', () {
    test('parses a person bio', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/person/287');
        return http.Response(
          jsonEncode({
            'id': 287,
            'name': 'Brad Pitt',
            'biography': 'An American actor.',
            'profilePath': '/oTB9vGIBacH5aQNS2hxJndf006s.jpg',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final person = await client.getPerson(287);

      expect(person.name, 'Brad Pitt');
      expect(person.biography, 'An American actor.');
      expect(person.profilePath, '/oTB9vGIBacH5aQNS2hxJndf006s.jpg');
    });

    test('fetchPersonCredits keeps only movie/tv cast entries, dedupes, and drops crew', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/person/287/combined_credits');
        return http.Response(
          jsonEncode({
            'cast': [
              {
                'id': 63,
                'mediaType': 'movie',
                'title': 'Twelve Monkeys',
                'releaseDate': '1995-12-29',
                'posterPath': '/a.jpg',
              },
              {
                'id': 63,
                'mediaType': 'movie',
                'title': 'Twelve Monkeys',
                'releaseDate': '1995-12-29',
                'posterPath': '/a.jpg',
              },
              {'id': 1, 'mediaType': 'person', 'name': 'Someone'},
              {
                'id': 1399,
                'mediaType': 'tv',
                'name': 'Game of Thrones',
                'firstAirDate': '2011-04-17',
                'posterPath': '/b.jpg',
              },
            ],
            'crew': [
              {'id': 999, 'mediaType': 'movie', 'title': 'Directed Something', 'posterPath': '/c.jpg'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      final credits = await client.fetchPersonCredits(287);

      expect(credits, hasLength(2));
      expect(credits.map((c) => c.title), containsAll(['Twelve Monkeys', 'Game of Thrones']));
      expect(credits.any((c) => c.title == 'Directed Something'), isFalse);
    });
  });

  group('SeerrClient similar/recommendations', () {
    test('fetchMovieSimilar hits the dedicated /similar endpoint, not an embedded field', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/movie/1339713/similar');
        return http.Response('{"results": [$_movieResultJson]}', 200, headers: {'content-type': 'application/json'});
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      expect(await client.fetchMovieSimilar(1339713), hasLength(1));
    });

    test('fetchTvRecommendations hits the dedicated /recommendations endpoint', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/api/v1/tv/253/recommendations');
        return http.Response('{"results": [$_tvResultJson]}', 200, headers: {'content-type': 'application/json'});
      });
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      expect(await client.fetchTvRecommendations(253), hasLength(1));
    });
  });

  group('SeerrClient.checkHealth', () {
    test('returns true on 200', () async {
      final mock = MockClient((request) async => http.Response('{}', 200));
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      expect(await client.checkHealth(), isTrue);
    });

    test('returns false on error or unreachable', () async {
      final mock = MockClient((request) async => http.Response('', 500));
      final client = SeerrClient(baseUrl: 'https://seerr.example.com', httpClient: _httpFor(mock));

      expect(await client.checkHealth(), isFalse);
    });
  });
}
