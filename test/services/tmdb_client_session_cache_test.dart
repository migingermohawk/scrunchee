import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/services/plugin_services_route.dart';
import 'package:scrunchee/services/tmdb_client.dart';

/// SP-13: one shared connection, and logos, trailers and genre pictures
/// remembered for the session.
void main() {
  setUp(TmdbClient.debugClearSessionCache);
  tearDown(PluginServicesRoute.instance.resetForTesting);

  /// A client whose server answers from [answer] and counts requests per path.
  ({TmdbClient client, Map<String, int> calls}) fake(http.Response Function(Uri uri) answer) {
    final calls = <String, int>{};
    final client = TmdbClient(
      apiKey: 'k',
      httpClient: MockClient((request) async {
        calls.update(request.url.path, (n) => n + 1, ifAbsent: () => 1);
        return answer(request.url);
      }),
    );
    return (client: client, calls: calls);
  }

  http.Response json(Object body, [int status = 200]) => http.Response(jsonEncode(body), status);

  test('every client from current() shares one connection', () {
    PluginServicesRoute.instance.update(
      jellyfinBaseUrl: 'http://jellyfin.example.com/',
      headers: const {'X-Emby-Token': 't'},
      tmdb: true,
      tmdbImages: true,
      forgejo: false,
    );
    expect(identical(TmdbClient.current()!.debugHttpClient, TmdbClient.current()!.debugHttpClient), isTrue);
  });

  test('a trailer is asked for once, then remembered, also across clients', () async {
    final server = fake(
      (_) => json({
        'results': [
          {'site': 'YouTube', 'type': 'Trailer', 'official': true, 'key': 'abc'},
        ],
      }),
    );
    expect(await server.client.fetchTrailerYoutubeKey(tmdbId: 550, isMovie: true), 'abc');
    expect(await server.client.fetchTrailerYoutubeKey(tmdbId: 550, isMovie: true), 'abc');
    final other = fake((_) => json({'results': []}));
    expect(await other.client.fetchTrailerYoutubeKey(tmdbId: 550, isMovie: true), 'abc');
    expect(server.calls['/3/movie/550/videos'], 1);
    expect(other.calls, isEmpty);
  });

  test('"TMDB has no logo" is remembered; a failed lookup is asked again', () async {
    var status = 500;
    final server = fake((uri) => json({'results': []}, status));
    expect(await server.client.fetchCompanyLogoPath('Studio A'), isNull);
    status = 200;
    expect(await server.client.fetchCompanyLogoPath('Studio A'), isNull);
    expect(await server.client.fetchCompanyLogoPath('studio a '), isNull);
    expect(server.calls['/3/search/company'], 2);
  });

  test('two pages asking for the same genre picture at once share one request', () async {
    final server = fake(
      (uri) => uri.path.endsWith('/list')
          ? json({
              'genres': [
                {'id': 18, 'name': 'Drama'},
              ],
            })
          : json({
              'results': [
                {'backdrop_path': '/one.jpg'},
              ],
            }),
    );
    final both = await Future.wait([
      server.client.fetchGenreBackdropPath(genreName: 'Drama', isMovie: true),
      server.client.fetchGenreBackdropPath(genreName: 'Drama', isMovie: true),
    ]);
    expect(both, ['/one.jpg', '/one.jpg']);
    expect(await server.client.fetchGenreBackdropPath(genreName: 'Drama', isMovie: true), '/one.jpg');
    expect(server.calls['/3/discover/movie'], 1);
    expect(server.calls['/3/genre/movie/list'], 1);
  });

  test('a failed genre list is not remembered as "no such genre"', () async {
    var listStatus = 503;
    final server = fake(
      (uri) => uri.path.endsWith('/list')
          ? json({
              'genres': [
                {'id': 35, 'name': 'Comedy'},
              ],
            }, listStatus)
          : json({
              'results': [
                {'backdrop_path': '/funny.jpg'},
              ],
            }),
    );
    expect(await server.client.fetchGenreBackdropPath(genreName: 'Comedy', isMovie: false), isNull);
    listStatus = 200;
    expect(await server.client.fetchGenreBackdropPath(genreName: 'Comedy', isMovie: false), '/funny.jpg');
  });
}
