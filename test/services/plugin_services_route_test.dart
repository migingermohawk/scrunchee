import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/services/image_cache_service.dart';
import 'package:scrunchee/services/plugin_services_route.dart';
import 'package:scrunchee/services/tmdb_client.dart';

void main() {
  final route = PluginServicesRoute.instance;

  setUp(route.resetForTesting);
  tearDown(route.resetForTesting);

  void plugin({bool tmdb = true, bool images = true, bool forgejo = true}) => route.update(
    jellyfinBaseUrl: 'http://jellyfin.example.com/',
    headers: const {'X-Emby-Token': 'jf-session'},
    tmdb: tmdb,
    tmdbImages: images,
    forgejo: forgejo,
  );

  group('TMDB pictures', () {
    test('go to the plugin cache when it offers them', () {
      plugin();
      expect(
        route.tmdbImageUri(Uri.parse('https://image.tmdb.org/t/p/w300/abc123.jpg')).toString(),
        'http://jellyfin.example.com/ScrunchSync/v1/tmdb/image/w300/abc123.jpg',
      );
    });

    test('stay on TMDB when the cache is off, or for anything that is not a TMDB picture', () {
      plugin(images: false);
      expect(route.tmdbImageUri(Uri.parse('https://image.tmdb.org/t/p/w300/abc123.jpg')), isNull);
      plugin();
      expect(route.tmdbImageUri(Uri.parse('https://example.com/t/p/w300/abc.jpg')), isNull);
      expect(route.tmdbImageUri(Uri.parse('https://image.tmdb.org/other/abc.jpg')), isNull);
    });

    test('the artwork client rewrites the request and signs it, keeping other headers', () {
      plugin();
      final original = http.Request('GET', Uri.parse('https://image.tmdb.org/t/p/w780/x.jpg'))
        ..headers['User-Agent'] = 'Scrunchee';
      final sent = tmdbImageViaPlugin(original);
      expect(sent.url.toString(), 'http://jellyfin.example.com/ScrunchSync/v1/tmdb/image/w780/x.jpg');
      expect(sent.headers['X-Emby-Token'], 'jf-session');
      expect(sent.headers['User-Agent'], 'Scrunchee');

      final jellyfinArt = http.Request('GET', Uri.parse('http://jellyfin.example.com/Items/1/Images/Primary'));
      expect(identical(tmdbImageViaPlugin(jellyfinArt), jellyfinArt), isTrue);
    });
  });

  group('TmdbClient', () {
    test('through the plugin: no api_key, signed with the Jellyfin session', () async {
      plugin();
      http.Request? sent;
      final client = TmdbClient.viaPlugin(
        proxyBase: route.tmdbApiBase,
        headers: route.headers,
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(jsonEncode({'cast': []}), 200);
        }),
      );
      await client.fetchCredits(tmdbId: 550, isMovie: true);
      expect(sent!.url.toString(), 'http://jellyfin.example.com/ScrunchSync/v1/tmdb/3/movie/550/credits');
      expect(sent!.url.queryParameters.containsKey('api_key'), isFalse);
      expect(sent!.headers['X-Emby-Token'], 'jf-session');
    });

    test('with a key typed in by hand: straight to TMDB', () async {
      http.Request? sent;
      final client = TmdbClient(
        apiKey: 'own-key',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(jsonEncode({'results': []}), 200);
        }),
      );
      await client.fetchReviews(tmdbId: 1399, isMovie: false, page: 2);
      expect(sent!.url.host, 'api.themoviedb.org');
      expect(sent!.url.queryParameters, {'api_key': 'own-key', 'page': '2'});
    });

    test('current() prefers the plugin', () {
      plugin();
      expect(TmdbClient.current(), isNotNull);
      plugin(tmdb: false);
      // No plugin TMDB and no SettingsService/key: nothing to call.
      expect(TmdbClient.current(), isNull);
    });
  });

  test('Forgejo download addresses keep tags with slashes and pass the file id', () {
    plugin();
    expect(
      route.forgejoDownloadUrl(
        'https://git.example.invalid/scrunchee/scrunchee-dev/releases/download/test/aa99/app.apk',
        repo: 'scrunchee/scrunchee-dev',
        version: 'u-1',
      ),
      'http://jellyfin.example.com/ScrunchSync/v1/forgejo/download/test/aa99/app.apk?v=u-1',
    );
    plugin(forgejo: false);
    expect(
      route.forgejoDownloadUrl(
        'https://git.example.invalid/scrunchee/scrunchee-dev/releases/download/v1/app.apk',
        repo: 'scrunchee/scrunchee-dev',
      ),
      isNull,
    );
  });

  test('whenSynced returns once the first sync has finished', () async {
    var done = false;
    final waiting = route.whenSynced().then((_) => done = true);
    await Future<void>.delayed(Duration.zero);
    expect(done, isFalse);
    route.markSynced();
    await waiting;
    expect(done, isTrue);
  });
}
