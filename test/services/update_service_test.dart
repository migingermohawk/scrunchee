import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/credential_vault.dart';
import 'package:scrunchee/services/plugin_services_route.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/update_channel.dart';
import 'package:scrunchee/services/update_service.dart';

import '../test_helpers/prefs.dart';

// GitHub release fixture — field names are the ones update_service.dart
// actually reads (tag_name/html_url/name/body/published_at/assets).
const _githubReleaseJson = {
  'tag_name': 'v0.12.0',
  'html_url': 'https://github.com/migingermohawk/scrunchee/releases/tag/v0.12.0',
  'name': 'v0.12.0',
  'body': 'Release notes here',
  'published_at': '2026-08-01T00:00:00Z',
  'assets': [
    {'name': 'scrunchee-android-arm64.apk', 'browser_download_url': 'https://example.com/app.apk', 'size': 161500000},
    {
      'name': 'scrunchee-linux-x64.tar.gz',
      'browser_download_url': 'https://example.com/linux.tar.gz',
      'size': 94000000,
    },
  ],
};

// Forgejo/Gitea's release JSON uses the same field names as GitHub's — see
// update_service.dart's _extractReleaseInfo doc comment. Beta releases on
// scrunchee-dev use real version tags (same scheme as Stable), not a fixed
// rolling label, so this parses identically to the GitHub fixture above.
const _forgejoReleaseJson = {
  'tag_name': 'v0.13.0+24',
  'html_url': 'https://forgejo.example.com/scrunchee/scrunchee-dev/releases/tag/v0.13.0+24',
  'name': 'v0.13.0+24',
  'body': 'Beta release notes',
  'published_at': '2026-08-20T00:00:00Z',
};

void main() {
  setUp(() {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    // The real check depends on the host running the tests; every test below
    // that is not about installers treats a release as installable.
    UpdateService.installerCheckOverrideForTesting = (_) => true;
    PluginServicesRoute.instance
      ..resetForTesting()
      ..markSynced();
  });

  tearDown(() => UpdateService.installerCheckOverrideForTesting = null);

  group('Forgejo through Scrunchee Sync', () {
    void routeThroughPlugin() => PluginServicesRoute.instance.update(
      jellyfinBaseUrl: 'http://jellyfin.example.com',
      headers: const {'X-Emby-Token': 'jf-session'},
      tmdb: false,
      tmdbImages: false,
      forgejo: true,
    );

    test('counts as configured with no token on the device', () async {
      await SettingsService.getInstance();
      routeThroughPlugin();
      expect(UpdateService.isBetaChannelConfigured, isTrue);
      final access = await UpdateService.forgejoAccess();
      expect(access!.base, 'http://jellyfin.example.com/ScrunchSync/v1/forgejo');
      expect(access.headers['X-Emby-Token'], 'jf-session');
      expect(access.headers.containsKey('Authorization'), isFalse);
    });

    test('the in-app installer downloads the plugin copy, signed with the Jellyfin session', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.updateChannel, UpdateChannel.prerelease);
      routeThroughPlugin();

      final assets = UpdateService.extractAssetsForTesting({
        'assets': [
          {
            'name': 'scrunchee-android-arm64.apk',
            'browser_download_url':
                'https://git.example.invalid/scrunchee/scrunchee-dev/releases/download/v0.85.0+430/scrunchee-android-arm64.apk',
            'uuid': 'abc-123',
            'size': 10,
          },
        ],
      });
      expect(
        assets.single['proxyDownloadUrl'],
        'http://jellyfin.example.com/ScrunchSync/v1/forgejo/download/v0.85.0+430/scrunchee-android-arm64.apk?v=abc-123',
      );
      // The browser (Windows/Linux) keeps the Forgejo address.
      expect(assets.single['downloadUrl'], startsWith('https://git.example.invalid/'));
      expect(await UpdateService.assetDownloadHeaders(), {'X-Emby-Token': 'jf-session'});
    });

    test('GitHub release files get no plugin copy', () async {
      routeThroughPlugin();
      final assets = UpdateService.extractAssetsForTesting({
        'assets': [
          {
            'name': 'a.apk',
            'browser_download_url': 'https://github.com/migingermohawk/scrunchee/releases/download/v1/a.apk',
          },
        ],
      });
      expect(assets.single.containsKey('proxyDownloadUrl'), isFalse);
    });
  });

  group('UpdateService.extractReleaseInfoForTesting', () {
    test('parses a GitHub-shaped release and strips the v prefix', () {
      final info = UpdateService.extractReleaseInfoForTesting(_githubReleaseJson, '0.11.0');

      expect(info, isNotNull);
      expect(info!['latestVersion'], '0.12.0');
      expect(info['currentVersion'], '0.11.0');
      expect(info['releaseUrl'], _githubReleaseJson['html_url']);
      expect(info['releaseNotes'], 'Release notes here');
    });

    test('parses a Forgejo-shaped release with the same normalizer', () {
      final info = UpdateService.extractReleaseInfoForTesting(_forgejoReleaseJson, '0.12.0');

      expect(info, isNotNull);
      expect(info!['latestVersion'], '0.13.0+24');
      expect(info['releaseUrl'], _forgejoReleaseJson['html_url']);
    });

    test('returns null when the release is not newer than the current version', () {
      final info = UpdateService.extractReleaseInfoForTesting(_githubReleaseJson, '0.12.0');
      expect(info, isNull);
    });

    test('falls back to "Version X" when name is missing', () {
      final data = {..._githubReleaseJson}..remove('name');
      final info = UpdateService.extractReleaseInfoForTesting(data, '0.11.0');
      expect(info!['releaseName'], 'Version 0.12.0');
    });

    test('carries the assets list through with name/downloadUrl/size', () {
      final info = UpdateService.extractReleaseInfoForTesting(_githubReleaseJson, '0.11.0');
      final assets = info!['assets'] as List<Map<String, dynamic>>;
      expect(assets, hasLength(2));
      expect(assets[0], {
        'name': 'scrunchee-android-arm64.apk',
        'downloadUrl': 'https://example.com/app.apk',
        'size': 161500000,
      });
    });

    test('assets defaults to an empty list when the release has none', () {
      final data = {..._githubReleaseJson}..remove('assets');
      final info = UpdateService.extractReleaseInfoForTesting(data, '0.11.0');
      expect(info!['assets'], isEmpty);
    });
  });

  group('UpdateService.isNewerVersionForTesting', () {
    test('detects a newer minor version', () {
      expect(UpdateService.isNewerVersionForTesting('0.12.0', '0.11.0'), isTrue);
    });

    test('compares build numbers when MAJOR.MINOR.PATCH are equal', () {
      // This project's versioning scheme (AGENTS.md Core Directive 5) is
      // 0.MINOR.0+BUILD -- BUILD bumps on every merge, MINOR only for
      // "distinct" features. Previously the build number was dropped
      // entirely from comparison, meaning most releases in this project's
      // history (a build-only bump) compared equal to the one before them
      // and were invisible to the update check -- confirmed via a real
      // device report (2026-08-30) that saw no update between 0.19.0+56
      // and 0.19.0+57.
      expect(UpdateService.isNewerVersionForTesting('0.11.0+21', '0.11.0+20'), isTrue);
      expect(UpdateService.isNewerVersionForTesting('0.11.0+20', '0.11.0+21'), isFalse);
      expect(UpdateService.isNewerVersionForTesting('0.11.0+20', '0.11.0+20'), isFalse);
    });

    test('a missing build suffix compares as build 0', () {
      expect(UpdateService.isNewerVersionForTesting('0.11.0', '0.11.0+5'), isFalse);
      expect(UpdateService.isNewerVersionForTesting('0.11.0+5', '0.11.0'), isTrue);
    });

    test('ignores pre-release suffixes when comparing', () {
      expect(UpdateService.isNewerVersionForTesting('0.13.0-beta.1', '0.12.0'), isTrue);
    });

    test('same version is not newer', () {
      expect(UpdateService.isNewerVersionForTesting('0.11.0', '0.11.0'), isFalse);
    });
  });

  test("the Windows updater reads the newest GitHub release's own feed", () {
    expect(
      UpdateService.feedUrlForTesting,
      'https://github.com/migingermohawk/scrunchee/releases/latest/download/appcast.xml',
    );
  });

  group('a release with no installer for this device is never offered (BACKLOG-AA83)', () {
    bool hasWindowsExe(List<dynamic> assets) => assets.any((a) => (a as Map)['name'].toString().endsWith('.exe'));

    test('extractReleaseInfo returns null when there is nothing to install', () {
      UpdateService.installerCheckOverrideForTesting = hasWindowsExe;
      // The fixture has an APK and a Linux tarball but no Windows installer.
      expect(UpdateService.extractReleaseInfoForTesting(_githubReleaseJson, '0.11.0'), isNull);
    });

    test('extractReleaseInfo still offers a release that has one', () {
      UpdateService.installerCheckOverrideForTesting = hasWindowsExe;
      final withExe = {
        ..._githubReleaseJson,
        'assets': [
          {
            'name': 'scrunchee-windows-installer-0.12.0.exe',
            'browser_download_url': 'https://example.com/a.exe',
            'size': 1,
          },
        ],
      };
      expect(UpdateService.extractReleaseInfoForTesting(withExe, '0.11.0'), isNotNull);
    });

    test('selection skips newer releases without an installer and takes the newest that has one', () {
      UpdateService.installerCheckOverrideForTesting = hasWindowsExe;
      final releases = [
        {
          'tag_name': '0.73.4+372',
          'assets': [
            {'name': 'scrunchee-android-arm64-v8a-0.73.4+372.apk'},
          ],
        },
        {
          'tag_name': '0.71.0+366',
          'assets': [
            {'name': 'scrunchee-windows-installer-0.71.0.exe'},
          ],
        },
        {
          'tag_name': '0.72.0+367',
          'assets': [
            {'name': 'scrunchee-android-arm64-v8a-0.72.0+367.apk'},
          ],
        },
      ];
      final newest = UpdateService.selectNewestReleaseForTesting(releases, requireInstaller: true);
      expect(newest!['tag_name'], '0.71.0+366');
      expect(UpdateService.selectNewestReleaseForTesting(releases)!['tag_name'], '0.73.4+372');
    });

    test('nothing installable at all means no release', () {
      UpdateService.installerCheckOverrideForTesting = (_) => false;
      final releases = [
        {'tag_name': '0.73.4+372', 'assets': <dynamic>[]},
      ];
      expect(UpdateService.selectNewestReleaseForTesting(releases, requireInstaller: true), isNull);
    });

    test('the real check matches this host\'s installer type', () {
      UpdateService.installerCheckOverrideForTesting = null;
      expect(UpdateService.hasInstallerForThisDevice(const []), isFalse);
    });
  });

  group('UpdateService.selectNewestReleaseForTesting (Prerelease channel)', () {
    test('picks the highest-versioned release, including prereleases', () {
      final releases = [
        {'tag_name': '0.15.6', 'prerelease': false},
        {'tag_name': 'test/0.15.8+46-devconfig', 'prerelease': true},
        {'tag_name': '0.15.7', 'prerelease': false},
      ];
      final newest = UpdateService.selectNewestReleaseForTesting(releases);
      expect(newest?['tag_name'], 'test/0.15.8+46-devconfig');
    });

    test('returns null for an empty list', () {
      expect(UpdateService.selectNewestReleaseForTesting(const []), isNull);
    });

    test('does not depend on list order — highest version wins regardless of position', () {
      final releases = [
        {'tag_name': '0.9.0'},
        {'tag_name': '0.20.0'},
        {'tag_name': '0.15.0'},
      ];
      final newest = UpdateService.selectNewestReleaseForTesting(releases);
      expect(newest?['tag_name'], '0.20.0');
    });

    test('a tag with a non-numeric prefix still parses via the same rules as _isNewerVersion', () {
      // The "test/" prefix segment fails int.tryParse and degrades to 0,
      // same behavior _parseVersionParts already relies on elsewhere.
      final releases = [
        {'tag_name': 'test/0.15.8+46-devconfig'},
        {'tag_name': '0.15.7'},
      ];
      final newest = UpdateService.selectNewestReleaseForTesting(releases);
      expect(newest?['tag_name'], 'test/0.15.8+46-devconfig');
    });

    test('picks the highest build number among releases sharing the same MINOR.PATCH', () {
      // The exact real-world shape this app actually produces: BUILD bumps
      // on every merge, MINOR only for "distinct" features, so several
      // releases in a row commonly share MAJOR.MINOR.PATCH. Before BUILD
      // was a real comparison component, this picked whichever tied entry
      // the API happened to list first, not necessarily the highest build.
      final releases = [
        {'tag_name': '0.19.0+56'},
        {'tag_name': '0.19.0+57'},
        {'tag_name': '0.19.0+40'},
      ];
      final newest = UpdateService.selectNewestReleaseForTesting(releases);
      expect(newest?['tag_name'], '0.19.0+57');
    });
  });

  group('UpdateService.isBetaChannelConfigured', () {
    test('false before SettingsService is initialized', () {
      expect(UpdateService.isBetaChannelConfigured, isFalse);
    });

    test('false when only the base URL is set', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.forgejoUpdateBaseUrl, 'https://forgejo.example.com');
      // Both prefs now default to a real, non-empty value (2026-09-04) —
      // clear the token explicitly to isolate "base URL set, token isn't".
      await settings.write(SettingsService.forgejoUpdateToken, '');

      expect(UpdateService.isBetaChannelConfigured, isFalse);
    });

    test('true once both base URL and token are set', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.forgejoUpdateBaseUrl, 'https://forgejo.example.com');
      await settings.write(SettingsService.forgejoUpdateToken, 'enc:v1:{"n":"x","c":"y","m":"z"}');

      expect(UpdateService.isBetaChannelConfigured, isTrue);
    });
  });

  group('UpdateService.assetDownloadHeaders', () {
    // A release asset's downloadUrl is a separate HTTP request from the
    // releases/latest API call — a private repo's asset URLs 404 without
    // the same auth (the real-device bug this covers), so these headers
    // need to match whatever _fetchForgejoReleaseData/_fetchGithubReleaseData
    // send for the check itself.
    test('empty on beta channel (from Forgejo) when not configured', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.updateChannel, UpdateChannel.beta);
      await settings.write(SettingsService.betaFromForgejo, true);
      // Nothing is configured by default (BACKLOG-AA79).
      expect(await UpdateService.assetDownloadHeaders(), isEmpty);
    });

    test('Forgejo token scheme on beta channel once "Use Forgejo for Beta" is on and configured', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.updateChannel, UpdateChannel.beta);
      await settings.write(SettingsService.betaFromForgejo, true);
      await settings.write(SettingsService.forgejoUpdateBaseUrl, 'https://forgejo.example.com');
      await settings.write(SettingsService.forgejoUpdateToken, await CredentialVault.protect('forgejo-pat'));

      expect(await UpdateService.assetDownloadHeaders(), {'Authorization': 'token forgejo-pat'});
    });

    test('Forgejo token scheme on prerelease channel too — same settings as beta', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.updateChannel, UpdateChannel.prerelease);
      await settings.write(SettingsService.forgejoUpdateBaseUrl, 'https://forgejo.example.com');
      await settings.write(SettingsService.forgejoUpdateToken, await CredentialVault.protect('forgejo-pat'));

      expect(await UpdateService.assetDownloadHeaders(), {'Authorization': 'token forgejo-pat'});
    });

    test('beta reads GitHub by default: a configured Forgejo token is not sent', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.updateChannel, UpdateChannel.beta);
      await settings.write(SettingsService.forgejoUpdateBaseUrl, 'https://forgejo.example.com');
      await settings.write(SettingsService.forgejoUpdateToken, await CredentialVault.protect('forgejo-pat'));

      expect(await UpdateService.assetDownloadHeaders(), isEmpty);
    });

    test('beta from GitHub sends the GitHub token when one is set', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.updateChannel, UpdateChannel.beta);
      await settings.write(SettingsService.githubUpdateToken, await CredentialVault.protect('github-pat'));

      expect(await UpdateService.assetDownloadHeaders(), {'Authorization': 'Bearer github-pat'});
    });

    test('empty on stable channel when no token is set', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.updateChannel, UpdateChannel.stable);

      expect(await UpdateService.assetDownloadHeaders(), isEmpty);
    });

    test('GitHub Bearer scheme on stable channel once a token is set', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.updateChannel, UpdateChannel.stable);
      await settings.write(SettingsService.githubUpdateToken, await CredentialVault.protect('github-pat'));

      expect(await UpdateService.assetDownloadHeaders(), {'Authorization': 'Bearer github-pat'});
    });
  });

  group('UpdateService.channelUsesForgejo (BACKLOG-AA79)', () {
    test('Stable never uses Forgejo', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.betaFromForgejo, true);
      expect(UpdateService.channelUsesForgejoForTesting(UpdateChannel.stable), isFalse);
    });

    test('Pre-release always uses Forgejo, whatever the Beta switch says', () async {
      final settings = await SettingsService.getInstance();
      expect(UpdateService.channelUsesForgejoForTesting(UpdateChannel.prerelease), isTrue);
      await settings.write(SettingsService.betaFromForgejo, true);
      expect(UpdateService.channelUsesForgejoForTesting(UpdateChannel.prerelease), isTrue);
    });

    test('Beta uses GitHub by default and Forgejo once the switch is on', () async {
      final settings = await SettingsService.getInstance();
      expect(UpdateService.channelUsesForgejoForTesting(UpdateChannel.beta), isFalse);
      await settings.write(SettingsService.betaFromForgejo, true);
      expect(UpdateService.channelUsesForgejoForTesting(UpdateChannel.beta), isTrue);
    });

    test('before SettingsService is initialised: Beta GitHub, Pre-release Forgejo', () {
      expect(UpdateService.channelUsesForgejoForTesting(UpdateChannel.beta), isFalse);
      expect(UpdateService.channelUsesForgejoForTesting(UpdateChannel.prerelease), isTrue);
    });
  });

  group('SettingsService.updateChannel', () {
    test('defaults to stable', () async {
      final settings = await SettingsService.getInstance();
      expect(settings.read(SettingsService.updateChannel), UpdateChannel.stable);
    });

    test('persists a switch to beta', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.updateChannel, UpdateChannel.beta);
      expect(settings.read(SettingsService.updateChannel), UpdateChannel.beta);
    });
  });

  group('SettingsService github update settings', () {
    test('githubUpdateRepo defaults to the upstream repo', () async {
      final settings = await SettingsService.getInstance();
      expect(settings.read(SettingsService.githubUpdateRepo), 'migingermohawk/scrunchee');
    });

    test('githubUpdateRepo persists a fork/clone override', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.githubUpdateRepo, 'someoneelse/their-fork');
      expect(settings.read(SettingsService.githubUpdateRepo), 'someoneelse/their-fork');
    });

    test('githubUpdateToken defaults to empty (unauthenticated, public repo)', () async {
      final settings = await SettingsService.getInstance();
      expect(settings.read(SettingsService.githubUpdateToken), isEmpty);
    });

    test('githubUpdateToken persists when set', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.githubUpdateToken, 'enc:v1:{"n":"x","c":"y","m":"z"}');
      expect(settings.read(SettingsService.githubUpdateToken), isNotEmpty);
    });
  });
}
