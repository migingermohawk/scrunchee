import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:scrunchee/connection/connection.dart';
import 'package:scrunchee/services/jellyfin_auth_header.dart';
import 'package:scrunchee/services/jellyfin_client.dart';
import 'package:scrunchee/services/scrunch_sync_client.dart';
import 'package:scrunchee/utils/device_identity.dart';

void main() {
  group('ScrunchSyncClient.fetchKeys', () {
    test('parses a real-shaped 200 response', () async {
      http.Request? sent;
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(
            jsonEncode({
              'ScrobApiKey': 'scrob-key-123', // gitleaks:allow (test value)
              'TmdbViaProxy': true,
              'TmdbImagesViaProxy': true,
              'ForgejoViaProxy': true,
            }),
            200,
          );
        }),
      );

      final keys = await client.fetchKeys();

      expect(sent!.url.toString(), 'http://jellyfin.example.com/ScrunchSync/v1/keys');
      expect(sent!.headers['Authorization'], contains('Token="test-token"'));
      expect(sent!.headers['X-Emby-Token'], 'test-token');
      expect(keys, isNotNull);
      expect(keys!.scrobApiKey, 'scrob-key-123'); // gitleaks:allow (test value)
      expect(keys.tmdbViaProxy, isTrue);
      expect(keys.tmdbImagesViaProxy, isTrue);
      expect(keys.forgejoViaProxy, isTrue);

      client.dispose();
    });

    test('returns null when the plugin is not installed (404)', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient((request) async => http.Response('not found', 404)),
      );

      final keys = await client.fetchKeys();

      expect(keys, isNull);
      client.dispose();
    });

    test('returns null on a network error rather than throwing', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient((request) async => throw Exception('connection refused')),
      );

      final keys = await client.fetchKeys();

      expect(keys, isNull);
      client.dispose();
    });

    test('returns null on a malformed response body', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient((request) async => http.Response('not json', 200)),
      );

      final keys = await client.fetchKeys();

      expect(keys, isNull);
      client.dispose();
    });

    test('treats missing fields as empty strings, not a failure', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient((request) async => http.Response(jsonEncode({}), 200)),
      );

      final keys = await client.fetchKeys();

      expect(keys, isNotNull);
      expect(keys!.scrobApiKey, '');
      expect(keys.tmdbViaProxy, isFalse);
      expect(keys.tmdbImagesViaProxy, isFalse);
      expect(keys.forgejoViaProxy, isFalse);
      expect(keys.collectionRowsSource, 'collections');
      expect(keys.collectionRowsTagName, '');
      expect(keys.collectionRowsTagLimit, 10);
      expect(keys.splashScreenEnabled, isTrue);
      expect(keys.splashScreenDurationSeconds, 2);
      client.dispose();
    });

    test('parses splash screen settings (plugin v1.12.0.0+)', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient(
          (request) async =>
              http.Response(jsonEncode({'SplashScreenEnabled': false, 'SplashScreenDurationSeconds': 4}), 200),
        ),
      );

      final keys = await client.fetchKeys();

      expect(keys!.splashScreenEnabled, isFalse);
      expect(keys.splashScreenDurationSeconds, 4);
      client.dispose();
    });

    test('parses main nav tab order (plugin v1.13.0.0+)', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient(
          (request) async =>
              http.Response(jsonEncode({'MainNavTabOrder': 'search,libraries,liveTv,discovery,downloads'}), 200),
        ),
      );

      final keys = await client.fetchKeys();

      expect(keys!.mainNavTabOrder, 'search,libraries,liveTv,discovery,downloads');
      client.dispose();
    });

    test('parses home row order/hidden rows (plugin v1.14.0.0+)', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode({'HomeRowOrder': 'continue_watching,library-1,library-2', 'HomeHiddenRows': 'library-3'}),
            200,
          ),
        ),
      );

      final keys = await client.fetchKeys();

      expect(keys!.homeRowOrder, 'continue_watching,library-1,library-2');
      expect(keys.homeHiddenRows, 'library-3');
      client.dispose();
    });

    test('reads the Seerr proxy flag and never a Seerr key (V1 security)', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient((request) async => http.Response(jsonEncode({'SeerrViaProxy': true}), 200)),
      );

      final keys = await client.fetchKeys();

      expect(keys!.seerrViaProxy, isTrue);
      client.dispose();
    });

    test('parses seerrShowTrending, defaulting true when absent (plugin v1.16.0.0+)', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient((request) async => http.Response(jsonEncode({'SeerrShowTrending': false}), 200)),
      );

      final keys = await client.fetchKeys();

      expect(keys!.seerrShowTrending, isFalse);
      client.dispose();
    });

    test('parses showTraktIntegration/showSimklIntegration, defaulting true when absent (plugin v1.25.0.0+)', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient(
          (request) async =>
              http.Response(jsonEncode({'ShowTraktIntegration': false, 'ShowSimklIntegration': false}), 200),
        ),
      );

      final keys = await client.fetchKeys();

      expect(keys!.showTraktIntegration, isFalse);
      expect(keys.showSimklIntegration, isFalse);
      client.dispose();
    });

    test('showTraktIntegration/showSimklIntegration default true when the field is absent entirely', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient((request) async => http.Response(jsonEncode({}), 200)),
      );

      final keys = await client.fetchKeys();

      expect(keys!.showTraktIntegration, isTrue);
      expect(keys.showSimklIntegration, isTrue);
      client.dispose();
    });

    test('parses the six auto-skip fields (plugin v1.26.0.0+)', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode({
              'AutoSkipIntro': true,
              'AutoSkipCredits': true,
              'ForceSkipMarkerFallback': true,
              'AutoSkipDelay': 10,
              'IntroPattern': 'custom-intro',
              'CreditsPattern': 'custom-credits',
            }),
            200,
          ),
        ),
      );

      final keys = await client.fetchKeys();

      expect(keys!.autoSkipIntro, isTrue);
      expect(keys.autoSkipCredits, isTrue);
      expect(keys.forceSkipMarkerFallback, isTrue);
      expect(keys.autoSkipDelay, 10);
      expect(keys.introPattern, 'custom-intro');
      expect(keys.creditsPattern, 'custom-credits');
      client.dispose();
    });

    test('auto-skip fields default off/5s/empty-pattern when absent entirely', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient((request) async => http.Response(jsonEncode({}), 200)),
      );

      final keys = await client.fetchKeys();

      expect(keys!.autoSkipIntro, isFalse);
      expect(keys.autoSkipCredits, isFalse);
      expect(keys.forceSkipMarkerFallback, isFalse);
      expect(keys.autoSkipDelay, 5);
      expect(keys.introPattern, isEmpty);
      expect(keys.creditsPattern, isEmpty);
      client.dispose();
    });

    test('parses content defaults and comments/recommendations visibility (plugin v1.28.0.0+)', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode({
              'LiveTvDefaultFavorites': true,
              'HideSpoilers': true,
              'EpisodeAction': 'details',
              'ShowTraktComments': true,
              'ShowTmdbComments': true,
              'ShowScrobComments': true,
              'ShowScrobRecommendations': true,
              'ShowScrobFriendsRatings': true,
              'DiscoveryWatchRegion': 'US',
              'DiscoveryStreamingPlatforms': '8,337',
            }),
            200,
          ),
        ),
      );

      final keys = await client.fetchKeys();

      expect(keys!.liveTvDefaultFavorites, isTrue);
      expect(keys.hideSpoilers, isTrue);
      expect(keys.episodeAction, 'details');
      expect(keys.showTraktComments, isTrue);
      expect(keys.showTmdbComments, isTrue);
      expect(keys.showScrobComments, isTrue);
      expect(keys.showScrobRecommendations, isTrue);
      expect(keys.showScrobFriendsRatings, isTrue);
      expect(keys.discoveryWatchRegion, 'US');
      expect(keys.discoveryStreamingPlatforms, '8,337');
      client.dispose();
    });

    test('content defaults and comments/recommendations default off/"play" when absent entirely', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient((request) async => http.Response(jsonEncode({}), 200)),
      );

      final keys = await client.fetchKeys();

      expect(keys!.liveTvDefaultFavorites, isFalse);
      expect(keys.hideSpoilers, isFalse);
      expect(keys.episodeAction, 'play');
      expect(keys.showTraktComments, isFalse);
      expect(keys.showTmdbComments, isFalse);
      expect(keys.showScrobComments, isFalse);
      expect(keys.showScrobRecommendations, isFalse);
      expect(keys.showScrobFriendsRatings, isFalse);
      client.dispose();
    });

    test('parses collection rows source/tag/limit (plugin v1.8.0.0+)', () async {
      final client = ScrunchSyncClient(
        baseUrl: 'http://jellyfin.example.com',
        accessToken: 'test-token',
        deviceId: 'test-device',
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode({
              'ScrobApiKey': 'k',
              'TmdbApiKey': 't',
              'ShowCollectionRows': true,
              'CollectionRowsSource': 'tags',
              'CollectionRowsTagName': 'family-friendly',
              'CollectionRowsTagLimit': 25,
            }),
            200,
          ),
        ),
      );

      final keys = await client.fetchKeys();

      expect(keys!.showCollectionRows, isTrue);
      expect(keys.collectionRowsSource, 'tags');
      expect(keys.collectionRowsTagName, 'family-friendly');
      expect(keys.collectionRowsTagLimit, 25);
      client.dispose();
    });
  });

  group('Seerr removal calls (X5/D23)', () {
    ScrunchSyncClient make(http.Response Function(http.Request) h, void Function(http.Request) spy) =>
        ScrunchSyncClient(
          baseUrl: 'http://jf',
          accessToken: 't',
          deviceId: 'd',
          httpClient: MockClient((r) async {
            spy(r);
            return h(r);
          }),
        );

    test('replaceStream posts tmdbId + mediaType and parses the result', () async {
      late http.Request sent;
      final c = make((_) => http.Response(jsonEncode({'Removed': true, 'Requested': true}), 200), (r) => sent = r);
      final res = await c.replaceStream(tmdbId: 603, isMovie: true);
      expect(sent.method, 'POST');
      expect(sent.url.path, '/ScrunchSync/v1/seerr/replace-stream');
      expect(jsonDecode(sent.body), {'tmdbId': 603, 'mediaType': 'movie'});
      expect(res.ok && res.requested, isTrue);
    });

    test('half-finished sequence surfaces the plugin error', () async {
      final c = make(
        (_) => http.Response(jsonEncode({'Removed': true, 'Requested': false, 'Error': 'request failed'}), 200),
        (_) {},
      );
      final res = await c.replaceStream(tmdbId: 1, isMovie: false);
      expect(res.removed, isTrue);
      expect(res.requested, isFalse);
      expect(res.error, 'request failed');
    });

    test('403 plain-text body becomes the error', () async {
      final c = make((_) => http.Response('Replacing stream titles isn\'t enabled for this profile.', 403), (_) {});
      final res = await c.replaceStream(tmdbId: 1, isMovie: true);
      expect(res.ok, isFalse);
      expect(res.error, contains("isn't enabled"));
    });

    test('cancelRequest sends DELETE with deleteMedia flag', () async {
      late http.Request sent;
      final c = make((_) => http.Response(jsonEncode({'Removed': true}), 200), (r) => sent = r);
      final res = await c.cancelRequest(42, deleteMedia: true);
      expect(sent.method, 'DELETE');
      expect(sent.url.path, '/ScrunchSync/v1/seerr/request/42');
      expect(sent.url.queryParameters['deleteMedia'], 'true');
      expect(res.ok, isTrue);
    });

    test('fetchKeys parses AllowStreamReplace', () async {
      final c = make((_) => http.Response(jsonEncode({'AllowStreamReplace': true}), 200), (_) {});
      expect((await c.fetchKeys())!.allowStreamReplace, isTrue);
    });

    test('fetchKeys parses DiscoveryRestrictionsEnabled, defaulting to off for an older plugin', () async {
      final on = make((_) => http.Response(jsonEncode({'DiscoveryRestrictionsEnabled': true}), 200), (_) {});
      expect((await on.fetchKeys())!.discoveryRestrictionsEnabled, isTrue);
      final old = make((_) => http.Response(jsonEncode({'AllowStreamReplace': true}), 200), (_) {});
      expect((await old.fetchKeys())!.discoveryRestrictionsEnabled, isFalse);
    });
  });

  group('hidden titles (Feature 46, plugin v1.40+)', () {
    ScrunchSyncClient make(http.Response Function(http.Request) h, void Function(http.Request) spy) =>
        ScrunchSyncClient(
          baseUrl: 'http://jf',
          accessToken: 't',
          deviceId: 'd',
          httpClient: MockClient((r) async {
            spy(r);
            return h(r);
          }),
        );

    final listsBody = jsonEncode({
      'NotInterested': [
        {'Key': 'm:1', 'Title': 'One'},
      ],
      'MarkedWatched': [
        {'Key': 's:2', 'Title': ''},
      ],
    });

    test('fetchKeys parses the scope and option; an older plugin sends neither', () async {
      final c = make(
        (_) => http.Response(jsonEncode({'HideWatchedScope': 'Library', 'HideNotInterestedEverywhere': true}), 200),
        (_) {},
      );
      final keys = (await c.fetchKeys())!;
      expect(keys.hideWatchedScope, 'library');
      expect(keys.hideNotInterestedEverywhere, isTrue);
      final old = make((_) => http.Response(jsonEncode({'HideWatchedContent': true}), 200), (_) {});
      final oldKeys = (await old.fetchKeys())!;
      expect(oldKeys.hideWatchedScope, isNull);
      expect(oldKeys.hideNotInterestedEverywhere, isFalse);
    });

    test('fetchHiddenTitles reads both lists', () async {
      http.Request? sent;
      final c = make((_) => http.Response(listsBody, 200), (r) => sent = r);
      final result = await c.fetchHiddenTitles();
      expect(sent!.method, 'GET');
      expect(sent!.url.path, '/ScrunchSync/v1/hidden');
      expect(result.ok, isTrue);
      expect(result.notInterested, ['m:1']);
      expect(result.markedWatched, ['s:2']);
    });

    test('updateHiddenTitles posts the changes in order', () async {
      http.Request? sent;
      final c = make((_) => http.Response(listsBody, 200), (r) => sent = r);
      await c.updateHiddenTitles(const [
        ScrunchHiddenTitleChange(list: ScrunchHiddenList.notInterested, key: 'm:1', title: 'One'),
        ScrunchHiddenTitleChange(list: ScrunchHiddenList.markedWatched, key: 's:2', remove: true),
      ]);
      expect(sent!.method, 'POST');
      expect(jsonDecode(sent!.body), {
        'Changes': [
          {'List': 'notInterested', 'Key': 'm:1', 'Remove': false, 'Title': 'One'},
          {'List': 'markedWatched', 'Key': 's:2', 'Remove': true},
        ],
      });
    });

    test('404 is unsupported; anything else is a retryable failure', () async {
      final missing = await make((_) => http.Response('', 404), (_) {}).fetchHiddenTitles();
      expect(missing.unsupported, isTrue);
      expect(missing.ok, isFalse);
      final down = await make((_) => http.Response('', 503), (_) {}).fetchHiddenTitles();
      expect(down.unsupported, isFalse);
      expect(down.ok, isFalse);
    });

    test('queued changes round-trip, titles with | included', () {
      const change = ScrunchHiddenTitleChange(list: ScrunchHiddenList.notInterested, key: 'm:9', title: 'A | B');
      final decoded = ScrunchHiddenTitleChange.decode(change.encode())!;
      expect(
        (decoded.list, decoded.key, decoded.remove, decoded.title),
        (ScrunchHiddenList.notInterested, 'm:9', false, 'A | B'),
      );
      expect(ScrunchHiddenTitleChange.decode('bogus|+|m:1'), isNull);
    });
  });

  group('library refresh (Feature 42 / BACKLOG-AA18)', () {
    ScrunchSyncClient client(int status, Object body, {void Function(http.Request)? onRequest}) => ScrunchSyncClient(
      baseUrl: 'http://jellyfin.example.com',
      accessToken: 'test-token',
      deviceId: 'test-device',
      httpClient: MockClient((request) async {
        onRequest?.call(request);
        return http.Response(body is String ? body : jsonEncode(body), status);
      }),
    );

    test('start: POSTs and reads a started scan', () async {
      http.Request? sent;
      final status = await client(200, {
        'State': 'running',
        'Progress': 0,
        'CooldownSeconds': 900,
        'Started': true,
      }, onRequest: (r) => sent = r).startLibraryRefresh();
      expect(sent!.method, 'POST');
      expect(sent!.url.path, '/ScrunchSync/v1/library/refresh');
      expect(status.started, isTrue);
      expect(status.running, isTrue);
      expect(status.progress, 0);
      expect(status.error, isNull);
    });

    test('status: GET with progress', () async {
      http.Request? sent;
      final status = await client(200, {
        'State': 'running',
        'Progress': 42.5,
        'CooldownSeconds': 0,
        'Started': false,
      }, onRequest: (r) => sent = r).libraryRefreshStatus();
      expect(sent!.method, 'GET');
      expect(status.progress, 42.5);
      expect(status.started, isFalse);
    });

    test('one library: POST to that library with the mode, status GET without one (AA84)', () async {
      http.Request? sent;
      final started = await client(200, {
        'State': 'running',
        'Progress': 0,
        'Started': true,
      }, onRequest: (r) => sent = r).startLibraryRefresh(libraryId: 'abc123', mode: LibraryRefreshMode.metadata);
      expect(sent!.method, 'POST');
      expect(sent!.url.path, '/ScrunchSync/v1/library/abc123/refresh');
      expect(sent!.url.queryParameters['mode'], 'metadata');
      expect(started.started, isTrue);
      await client(200, {'State': 'idle'}, onRequest: (r) => sent = r).libraryRefreshStatus(libraryId: 'abc123');
      expect(sent!.method, 'GET');
      expect(sent!.url.path, '/ScrunchSync/v1/library/abc123/refresh');
      expect(sent!.url.queryParameters, isEmpty);
    });

    test('a cooldown (429) carries the time left', () async {
      final status = await client(429, {
        'State': 'idle',
        'CooldownSeconds': 240,
        'Started': false,
      }).startLibraryRefresh();
      expect(status.coolingDown, isTrue);
      expect(status.cooldownSeconds, 240);
      expect(status.error, isNull);
    });

    test('not allowed (403) is an error with the plugin\'s reason', () async {
      final status = await client(403, "Library refresh isn't enabled for this profile.").startLibraryRefresh();
      expect(status.error, "Library refresh isn't enabled for this profile.");
    });

    test('remove-all-accounts permission: on unless the plugin says no (AA88)', () async {
      final denied = await client(200, {'AllowRemoveAllAccounts': false}).fetchKeys();
      expect(denied!.allowRemoveAllAccounts, isFalse);
      final allowed = await client(200, {'AllowRemoveAllAccounts': true}).fetchKeys();
      expect(allowed!.allowRemoveAllAccounts, isTrue);
      final older = await client(200, {'ScrobApiKey': 'k'}).fetchKeys();
      expect(older!.allowRemoveAllAccounts, isTrue);
    });

    test('profile management: none/own/all from the plugin, all from an older one (AA88)', () async {
      final own = await client(200, {'ProfileManagement': 'own'}).fetchKeys();
      expect(own!.profileManagement, 'own');
      final older = await client(200, {'ScrobApiKey': 'k'}).fetchKeys();
      expect(older!.profileManagement, 'all');
    });

    test('request button names: from the plugin, blank from an older one (AA90)', () async {
      final named = await client(200, {'RequestLabel': 'Download', 'Request4kLabel': 'Stream'}).fetchKeys();
      expect(named!.requestLabel, 'Download');
      expect(named.request4kLabel, 'Stream');
      final older = await client(200, {'ScrobApiKey': 'k'}).fetchKeys();
      expect(older!.requestLabel, '');
      expect(older.request4kLabel, '');
    });

    test('downloads per kind of device: on, off or blank (AA93)', () async {
      final keys = await client(200, {'DownloadsMobile': 'on', 'DownloadsTv': 'off'}).fetchKeys();
      expect(keys!.downloadsMobile, 'on');
      expect(keys.downloadsTv, 'off');
      expect(keys.downloadsDesktop, '');
      final older = await client(200, {'ScrobApiKey': 'k'}).fetchKeys();
      expect(older!.downloadsMobile, '');
    });

    test('keys carry the permission; an older plugin means no', () async {
      final allowed = await client(200, {'AllowLibraryRefresh': true}).fetchKeys();
      expect(allowed!.allowLibraryRefresh, isTrue);
      final older = await client(200, {'ScrobApiKey': 'k'}).fetchKeys();
      expect(older!.allowLibraryRefresh, isFalse);
    });
  });

  group('ScrunchSyncClient.fetchScrobPictureLinks', () {
    ScrunchSyncClient client(MockClient http) =>
        ScrunchSyncClient(baseUrl: 'http://jf.example.com', accessToken: 'tok', deviceId: 'dev', httpClient: http);

    test('reads the links, skipping malformed rows', () async {
      Uri? asked;
      final links = await client(
        MockClient((request) async {
          asked = request.url;
          return http.Response(
            jsonEncode([
              {'ScrobUserId': 7, 'JellyfinUserId': 'abc', 'ImageTag': '123'},
              {'ScrobUserId': 'x', 'JellyfinUserId': 'def'},
              {'ScrobUserId': 9, 'JellyfinUserId': 'ghi'},
            ]),
            200,
          );
        }),
      ).fetchScrobPictureLinks();
      expect(asked!.path, '/ScrunchSync/v1/scrob-pictures');
      expect(links!.map((l) => (l.scrobUserId, l.jellyfinUserId, l.imageTag)), [(7, 'abc', '123'), (9, 'ghi', '')]);
    });

    test('null from an older plugin (404) or a failed call', () async {
      expect(await client(MockClient((_) async => http.Response('', 404))).fetchScrobPictureLinks(), isNull);
      expect(await client(MockClient((_) async => throw Exception('offline'))).fetchScrobPictureLinks(), isNull);
    });
  });

  group('fetchKeysOrReason (CON-02)', () {
    ScrunchSyncClient client(Future<http.Response> Function() answer) => ScrunchSyncClient(
      baseUrl: 'http://jellyfin.example.com',
      accessToken: 'test-token',
      deviceId: 'test-device',
      httpClient: MockClient((_) => answer()),
    );

    test('no plugin (404) is told apart from a failed call', () async {
      final missing = await client(() async => http.Response('', 404)).fetchKeysOrReason();
      expect(missing.keys, isNull);
      expect(missing.failure, isNull);

      Future<ScrunchSyncFailure?> failureFor(Future<http.Response> Function() answer) async =>
          (await client(answer).fetchKeysOrReason()).failure;
      expect(await failureFor(() async => http.Response('', 401)), ScrunchSyncFailure.signIn);
      expect(await failureFor(() async => http.Response('', 403)), ScrunchSyncFailure.signIn);
      expect(await failureFor(() async => http.Response('', 502)), ScrunchSyncFailure.server);
      expect(await failureFor(() async => throw TimeoutException('slow')), ScrunchSyncFailure.timeout);
      expect(await failureFor(() async => throw http.ClientException('refused')), ScrunchSyncFailure.network);
      expect(await failureFor(() async => http.Response('<html></html>', 200)), ScrunchSyncFailure.badAnswer);

      final server = await client(() async => http.Response('', 503)).fetchKeysOrReason();
      expect(server.status, 503);
    });
  });

  group('plugin sign-in headers', () {
    tearDown(() {
      JellyfinClientIdentity.debugReset();
      DeviceIdentityService.debugOverride(null);
    });

    test("carry the same Device and Version as the app's own Jellyfin calls", () async {
      PackageInfo.setMockInitialValues(
        appName: 'Scrunchee',
        packageName: 'app.test',
        version: '0.86.1',
        buildNumber: '436',
        buildSignature: '',
      );
      DeviceIdentityService.debugOverride(const DeviceIdentity(platform: 'Test', deviceName: 'Living room TV'));
      final connection = JellyfinConnection(
        id: 'srv-1/user-1',
        baseUrl: 'https://jf.example.com',
        serverName: 'Server',
        serverMachineId: 'srv-1',
        userId: 'user-1',
        userName: 'Profile 1',
        accessToken: 'tok-abc',
        deviceId: 'dev-xyz',
        createdAt: DateTime.fromMillisecondsSinceEpoch(0),
      );
      final jellyfin = await JellyfinClient.create(connection);
      addTearDown(jellyfin.close);

      final plugin = scrunchSyncAuthHeaders(accessToken: 'tok-abc', deviceId: 'dev-xyz');
      expect(plugin['Authorization'], jellyfin.defaultHeadersForTesting['Authorization']);
      expect(plugin['Authorization'], contains('Device="Living room TV"'));
      expect(plugin['Authorization'], contains('Version="0.86.1"'));

      http.Request? sent;
      await ScrunchSyncClient(
        baseUrl: 'https://jf.example.com',
        accessToken: 'tok-abc',
        deviceId: 'dev-xyz',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response('{}', 200);
        }),
      ).fetchKeys();
      expect(sent!.headers['Authorization'], plugin['Authorization']);
    });
  });

  group('plugin error text', () {
    test("decodes a JSON string, so an apostrophe isn't shown escaped", () {
      const body = r'"Replacing stream titles with local copies isn\u0027t enabled for this profile."';
      const want = "Replacing stream titles with local copies isn't enabled for this profile.";
      expect(pluginErrorText(403, body), want);
      expect(SeerrRemovalResult.fromResponse(403, body).error, want);
      expect(FixVersionResult.fromResponse(403, body).error, want);
      expect(LibraryRefreshStatus.fromResponse(403, body).error, want);
    });

    test('keeps plain text as it is, and says HTTP <status> when empty', () {
      expect(pluginErrorText(502, "Seerr couldn't be reached."), "Seerr couldn't be reached.");
      expect(pluginErrorText(502, r'"say \"hi\""'), 'say "hi"');
      expect(pluginErrorText(500, '  '), 'HTTP 500');
      expect(pluginErrorText(500, '""'), 'HTTP 500');
    });
  });
}
