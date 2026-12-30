import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/exceptions/media_server_exceptions.dart';
import 'package:scrunchee/services/credential_vault.dart';
import 'package:scrunchee/services/forgejo_issue_service.dart';
import 'package:scrunchee/services/plugin_services_route.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/update_channel.dart';
import 'package:scrunchee/utils/media_server_http_client.dart';

import '../test_helpers/prefs.dart';

MediaServerHttpClient _httpFor(http.Client mockClient) => MediaServerHttpClient(client: mockClient);

const _labelsJson = [
  {'id': 1, 'name': 'beta'},
  {'id': 2, 'name': 'prerelease'},
];

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    PluginServicesRoute.instance
      ..resetForTesting()
      ..markSynced();
  });

  Future<void> configureForgejo({UpdateChannel channel = UpdateChannel.beta}) async {
    final settings = await SettingsService.getInstance();
    await settings.write(SettingsService.forgejoUpdateBaseUrl, 'https://forgejo.example.com');
    await settings.write(SettingsService.forgejoUpdateToken, await CredentialVault.protect('real-pat-token'));
    await settings.write(SettingsService.updateChannel, channel);
  }

  group('ForgejoIssueService.uploadLogAsIssue', () {
    test('throws ForgejoNotConfiguredException when no base URL/token is set', () async {
      final settings = await SettingsService.getInstance();
      // Both prefs default to a real, non-empty value (2026-09-04) - clear
      // both explicitly to isolate the genuinely-unconfigured case.
      await settings.write(SettingsService.forgejoUpdateBaseUrl, '');
      await settings.write(SettingsService.forgejoUpdateToken, '');

      await expectLater(
        ForgejoIssueService.uploadLogAsIssue(title: 't', body: 'b'),
        throwsA(isA<ForgejoNotConfiguredException>()),
      );
    });

    test('resolves the beta label id, applies it, and returns the created issue URL', () async {
      await configureForgejo(channel: UpdateChannel.beta);

      Map<String, dynamic>? capturedBody;
      final mock = MockClient((request) async {
        expect(request.headers['Authorization'], 'token real-pat-token');
        if (request.url.path.endsWith('/labels')) {
          return http.Response(jsonEncode(_labelsJson), 200, headers: {'content-type': 'application/json'});
        }
        expect(request.url.path, '/api/v1/repos/scrunchee/scrunchee-dev/issues');
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'id': 99,
            'number': 7,
            'html_url': 'https://forgejo.example.com/scrunchee/scrunchee-dev/issues/7',
          }),
          201,
          headers: {'content-type': 'application/json'},
        );
      });

      final url = await ForgejoIssueService.uploadLogAsIssue(
        title: 'Log from Scrunchee v1.0.0+1',
        body: 'log contents here',
        httpClient: _httpFor(mock),
      );

      expect(url, Uri.parse('https://forgejo.example.com/scrunchee/scrunchee-dev/issues/7'));
      expect(capturedBody?['title'], 'Log from Scrunchee v1.0.0+1');
      expect(capturedBody?['body'], 'log contents here');
      expect(capturedBody?['labels'], [1]);
    });

    test('uploads without a labels field when the channel is stable (no label lookup call made)', () async {
      await configureForgejo(channel: UpdateChannel.stable);

      var getCallCount = 0;
      Map<String, dynamic>? capturedBody;
      final mock = MockClient((request) async {
        if (request.method == 'GET') {
          getCallCount++;
          return http.Response('[]', 200, headers: {'content-type': 'application/json'});
        }
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({'html_url': 'https://forgejo.example.com/scrunchee/scrunchee-dev/issues/1'}),
          201,
          headers: {'content-type': 'application/json'},
        );
      });

      await ForgejoIssueService.uploadLogAsIssue(title: 't', body: 'b', httpClient: _httpFor(mock));

      expect(getCallCount, 0, reason: 'stable channel has no label to look up');
      expect(capturedBody?.containsKey('labels'), isFalse);
    });

    test('uploads without a label when the label lookup fails, rather than failing the whole upload', () async {
      await configureForgejo(channel: UpdateChannel.prerelease);

      Map<String, dynamic>? capturedBody;
      final mock = MockClient((request) async {
        if (request.url.path.endsWith('/labels')) {
          return http.Response('server error', 500);
        }
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({'html_url': 'https://forgejo.example.com/scrunchee/scrunchee-dev/issues/2'}),
          201,
          headers: {'content-type': 'application/json'},
        );
      });

      final url = await ForgejoIssueService.uploadLogAsIssue(title: 't', body: 'b', httpClient: _httpFor(mock));

      expect(url.toString(), 'https://forgejo.example.com/scrunchee/scrunchee-dev/issues/2');
      expect(capturedBody?.containsKey('labels'), isFalse);
    });

    test('truncates a very large body, keeping the tail (most recent activity)', () async {
      await configureForgejo(channel: UpdateChannel.stable);

      final hugeBody = 'HEAD_MARKER${'x' * 70000}TAIL_MARKER';
      Map<String, dynamic>? capturedBody;
      final mock = MockClient((request) async {
        if (request.method == 'GET') return http.Response('[]', 200, headers: {'content-type': 'application/json'});
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({'html_url': 'https://forgejo.example.com/scrunchee/scrunchee-dev/issues/3'}),
          201,
          headers: {'content-type': 'application/json'},
        );
      });

      await ForgejoIssueService.uploadLogAsIssue(title: 't', body: hugeBody, httpClient: _httpFor(mock));

      final sentBody = capturedBody?['body'] as String;
      expect(sentBody, isNot(contains('HEAD_MARKER')));
      expect(sentBody, contains('TAIL_MARKER'));
      expect(sentBody.length, lessThan(hugeBody.length));
    });

    test('truncates a large LogsScreen-shaped body while preserving the device-info header (2026-09-19)', () async {
      await configureForgejo(channel: UpdateChannel.stable);

      // Same shape LogsScreen._formatAllLogs() produces: a one-time
      // header (with the un-reproducible "Effects: ..." line) up to a
      // "---" separator, then rolling log entries long enough alone to
      // blow the 60KB budget.
      final header =
          'Scrunchee v1.0.0 (1) abc1234\n'
          'Android 16 (API 36)\n'
          'vivo V2454DA\n'
          'Renderer: Impeller\n'
          'Effects: full (auto: 64-bit, lowRam:false, 14.8GiB)';
      final body = '$header\n---\n${'x' * 70000}TAIL_MARKER';

      Map<String, dynamic>? capturedBody;
      final mock = MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response('[]', 200, headers: {'content-type': 'application/json'});
        }
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({'html_url': 'https://forgejo.example.com/scrunchee/scrunchee-dev/issues/4'}),
          201,
          headers: {'content-type': 'application/json'},
        );
      });

      await ForgejoIssueService.uploadLogAsIssue(title: 't', body: body, httpClient: _httpFor(mock));

      final sentBody = capturedBody?['body'] as String;
      expect(sentBody, contains('Effects: full (auto: 64-bit, lowRam:false, 14.8GiB)'), reason: 'header preserved');
      expect(sentBody, contains('TAIL_MARKER'), reason: 'most recent activity still kept');
      expect(sentBody.length, lessThan(body.length));
    });

    test('throws on a non-2xx issue-creation response', () async {
      await configureForgejo(channel: UpdateChannel.stable);

      final mock = MockClient((request) async {
        if (request.method == 'GET') return http.Response('[]', 200, headers: {'content-type': 'application/json'});
        return http.Response(
          jsonEncode({'message': 'unauthorized'}),
          401,
          headers: {'content-type': 'application/json'},
        );
      });

      await expectLater(
        ForgejoIssueService.uploadLogAsIssue(title: 't', body: 'b', httpClient: _httpFor(mock)),
        throwsA(isA<MediaServerHttpException>()),
      );
    });

    test('through Scrunchee Sync: signed with the Jellyfin session, no Forgejo token on the device', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.forgejoUpdateBaseUrl, 'https://forgejo.example.com');
      await settings.write(SettingsService.forgejoUpdateToken, '');
      await settings.write(SettingsService.updateChannel, UpdateChannel.stable);
      PluginServicesRoute.instance.update(
        jellyfinBaseUrl: 'http://jellyfin.example.com/',
        headers: const {'X-Emby-Token': 'jf-session'},
        tmdb: false,
        tmdbImages: false,
        forgejo: true,
      );

      Uri? posted;
      final mock = MockClient((request) async {
        expect(request.headers['X-Emby-Token'], 'jf-session');
        expect(request.headers.containsKey('Authorization'), isFalse);
        posted = request.url;
        return http.Response(
          jsonEncode({'html_url': 'https://forgejo.example.com/scrunchee/scrunchee-dev/issues/3'}),
          201,
          headers: {'content-type': 'application/json'},
        );
      });

      final url = await ForgejoIssueService.uploadLogAsIssue(title: 't', body: 'b', httpClient: _httpFor(mock));

      expect(
        posted.toString(),
        'http://jellyfin.example.com/ScrunchSync/v1/forgejo/api/v1/repos/scrunchee/scrunchee-dev/issues',
      );
      expect(url, Uri.parse('https://forgejo.example.com/scrunchee/scrunchee-dev/issues/3'));
    });
  });
}
