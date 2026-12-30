import 'dart:io';

import 'package:auto_updater/auto_updater.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:logger/logger.dart';
import 'package:scrunchee/utils/media_server_http_client.dart';
import '../main.dart' show appBuildNumber;
import 'base_shared_preferences_service.dart';
import 'apk_update_installer_service.dart';
import 'credential_vault.dart';
import 'linux_update_installer_service.dart';
import 'plugin_services_route.dart';
import 'settings_service.dart';
import 'update_channel.dart';

/// Service to check for new versions on GitHub (Stable), or Forgejo
/// (Beta — the release list without prereleases; or Prerelease — the full
/// release list, includes them). Every channel only offers a release that
/// has an installer for this device (AA83). Only enabled when ENABLE_UPDATE_CHECK
/// build flag is set.
///
/// On Windows (installed builds): delegates to WinSparkle via auto_updater
/// for native update dialogs and in-app installs (BACKLOG-H2). On all other
/// platforms: falls back to a GitHub/Forgejo release-API check (source
/// picked by SettingsService.updateChannel) + browser link dialog.
class UpdateService {
  static final Logger _logger = Logger();
  static const String _defaultGithubRepo = 'migingermohawk/scrunchee';
  static const String forgejoRepo = 'scrunchee/scrunchee-dev';

  /// WinSparkle's feed: `build.yml` attaches `appcast.xml` to every GitHub
  /// release, and `latest` skips releases marked as pre-release there.
  static const String _feedUrl = 'https://github.com/$_defaultGithubRepo/releases/latest/download/appcast.xml';

  static const String _keySkippedVersion = 'update_skipped_version';
  static const String _keyLastCheckTime = 'update_last_check_time';

  // Check cooldown: 6 hours
  static const Duration _checkCooldown = Duration(hours: 6);

  static bool _nativeUpdaterInitialized = false;

  @visibleForTesting
  static String get feedUrlForTesting => _feedUrl;

  /// Check if update checking is enabled via build flag
  static bool get isUpdateCheckEnabled {
    return const bool.fromEnvironment('ENABLE_UPDATE_CHECK', defaultValue: false);
  }

  /// Whether the native auto_updater (WinSparkle) should be used.
  ///
  /// BACKLOG-H2, 2026-09-04: this used to be a bare `false` with no
  /// platform check at all — flipping it on unconditionally would have
  /// enabled the native-updater UI on Android/Linux too, where
  /// `auto_updater` has no platform plugin registered, silently breaking
  /// "Check for Updates" there (the call throws, caught, but nothing works
  /// and there's no fallback to the GitHub/Forgejo check that already does).
  /// Windows-only is correct: macOS/iOS/tvOS are dropped from this repo
  /// entirely, so Windows is the only platform with a real `auto_updater`
  /// native implementation among what this project still builds.
  ///
  /// Stable-only, added 2026-09-04: WinSparkle's native flyout is tied to
  /// GitHub's appcast.xml/enclosure-URL mechanism (`_feedUrl`) specifically.
  /// Beta/Prerelease now target the maintainer's Forgejo instance instead
  /// (see `forgejoUpdateBaseUrl`, supplied by the plugin or entered in Settings) — those channels use
  /// the same plain in-app dialog + download-link flow Android/Linux
  /// already get, not the native flyout, so switching to Beta/Prerelease on
  /// Windows shouldn't silently keep using a GitHub-only appcast.
  static bool get useNativeUpdater {
    return Platform.isWindows && _channel == UpdateChannel.stable;
  }

  /// Initialize the native auto_updater (Sparkle/WinSparkle).
  /// Call once at startup if [useNativeUpdater] is true.
  static Future<void> initNativeUpdater() async {
    if (_nativeUpdaterInitialized) return;

    try {
      await autoUpdater.setFeedURL(_feedUrl);
      _nativeUpdaterInitialized = true;
    } catch (e) {
      _logger.e('Failed to initialize native auto updater: $e');
    }
  }

  /// Trigger a background update check via Sparkle/WinSparkle.
  /// Only shows UI if an update is found.
  static Future<void> checkForUpdatesNative({bool inBackground = true}) async {
    if (!_nativeUpdaterInitialized) {
      await initNativeUpdater();
      if (!_nativeUpdaterInitialized) return;
    }
    try {
      await autoUpdater.checkForUpdates(inBackground: inBackground);
    } catch (e) {
      _logger.e('Native update check failed: $e');
    }
  }

  static Future<void> skipVersion(String version) async {
    final prefs = await BaseSharedPreferencesService.sharedCache();
    await prefs.setString(_keySkippedVersion, version);
  }

  static Future<String?> getSkippedVersion() async {
    final prefs = await BaseSharedPreferencesService.sharedCache();
    return prefs.getString(_keySkippedVersion);
  }

  static Future<void> clearSkippedVersion() async {
    final prefs = await BaseSharedPreferencesService.sharedCache();
    await prefs.remove(_keySkippedVersion);
  }

  /// Check if cooldown period has passed since last check
  static Future<bool> shouldCheckForUpdates() async {
    final prefs = await BaseSharedPreferencesService.sharedCache();
    final lastCheckString = prefs.getString(_keyLastCheckTime);

    if (lastCheckString == null) return true;

    final lastCheck = DateTime.parse(lastCheckString);
    final now = DateTime.now();
    final timeSinceLastCheck = now.difference(lastCheck);

    return timeSinceLastCheck >= _checkCooldown;
  }

  static Future<void> _updateLastCheckTime() async {
    final prefs = await BaseSharedPreferencesService.sharedCache();
    await prefs.setString(_keyLastCheckTime, DateTime.now().toIso8601String());
  }

  /// Which channel [_performUpdateCheck] currently reads from.
  static UpdateChannel get _channel =>
      SettingsService.instanceOrNull?.read(SettingsService.updateChannel) ?? UpdateChannel.stable;

  /// Whether Forgejo can be reached: through Scrunchee Sync (which keeps the
  /// token on the server), or with a base URL + token typed in by hand.
  /// Until one of those is set there's nothing to check against.
  static bool get isBetaChannelConfigured {
    if (PluginServicesRoute.instance.forgejo) return true;
    final instance = SettingsService.instanceOrNull;
    if (instance == null) return false;
    return instance.read(SettingsService.forgejoUpdateBaseUrl).trim().isNotEmpty &&
        instance.read(SettingsService.forgejoUpdateToken).isNotEmpty;
  }

  /// Where Forgejo API calls go (append `/api/v1/...`) and the headers they
  /// need: Scrunchee Sync's proxy signed with the Jellyfin session, or the
  /// Forgejo server and token from Settings. Waits briefly for this run's
  /// first sync when neither is known yet, so a check at start-up doesn't
  /// miss the plugin. Null when Forgejo isn't set up.
  static Future<({String base, Map<String, String> headers})?> forgejoAccess() async {
    if (!isBetaChannelConfigured) await PluginServicesRoute.instance.whenSynced();
    final route = PluginServicesRoute.instance;
    if (route.forgejo) {
      return (base: route.forgejoBase, headers: {...route.headers, 'Accept': 'application/json'});
    }
    final instance = SettingsService.instanceOrNull;
    if (instance == null) return null;
    final baseUrl = instance.read(SettingsService.forgejoUpdateBaseUrl).trim();
    final rawToken = instance.read(SettingsService.forgejoUpdateToken);
    if (baseUrl.isEmpty || rawToken.isEmpty) return null;
    final token = await CredentialVault.reveal(rawToken);
    final normalizedBase = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    return (base: normalizedBase, headers: {'Authorization': 'token $token', 'Accept': 'application/json'});
  }

  /// Whether [channel] reads from the Forgejo server: Pre-release always does;
  /// Beta only when "Use Forgejo for Beta" is on (otherwise it reads the public
  /// GitHub repo, like Stable). Stable never does.
  static bool channelUsesForgejo(UpdateChannel channel) {
    return switch (channel) {
      UpdateChannel.prerelease => true,
      UpdateChannel.beta => SettingsService.instanceOrNull?.read(SettingsService.betaFromForgejo) ?? false,
      UpdateChannel.stable => false,
    };
  }

  @visibleForTesting
  static bool channelUsesForgejoForTesting(UpdateChannel channel) => channelUsesForgejo(channel);

  /// Fetch the raw release JSON body from the active channel's source, or
  /// null if the response wasn't usable (including "Beta/Prerelease
  /// selected but not configured yet", which isn't an error to surface).
  static Future<Map<String, dynamic>?> _fetchLatestReleaseData() {
    return switch (_channel) {
      UpdateChannel.beta =>
        channelUsesForgejo(UpdateChannel.beta) ? _fetchForgejoReleaseData() : _fetchGithubBetaReleaseData(),
      UpdateChannel.prerelease => _fetchForgejoPrereleaseData(),
      UpdateChannel.stable => _fetchGithubReleaseData(),
    };
  }

  /// Repo is a configurable setting (default `migingermohawk/scrunchee`) so
  /// a fork/clone of this app can point Stable checks elsewhere without a
  /// code change. Token is optional — blank means an unauthenticated call
  /// (correct for a public repo); entering one authenticates it (needed for
  /// a private repo, and harmless — just a higher rate limit — for a public
  /// one). No separate public/private toggle: the token's presence is the
  /// signal, same reasoning as [isBetaChannelConfigured] but simpler since
  /// Stable has no equivalent "not configured yet" state to gate on.
  static Future<Map<String, dynamic>?> _fetchGithubReleaseData() async {
    final repo = (SettingsService.instanceOrNull?.read(SettingsService.githubUpdateRepo) ?? _defaultGithubRepo).trim();
    final rawToken = SettingsService.instanceOrNull?.read(SettingsService.githubUpdateToken) ?? '';

    final headers = {'Accept': 'application/vnd.github+json'};
    if (rawToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer ${await CredentialVault.reveal(rawToken)}';
    }

    final response = await httpClient.get('https://api.github.com/repos/$repo/releases/latest', headers: headers);
    if (response.statusCode != 200) return null;
    final latest = response.data as Map<String, dynamic>;
    if (_releaseHasInstaller(latest)) return latest;

    // The newest Stable has no installer for this device (AA83): offer the
    // newest earlier Stable that has one, if it is newer than what is running.
    final list = await httpClient.get('https://api.github.com/repos/$repo/releases?per_page=30', headers: headers);
    if (list.statusCode != 200 || list.data is! List) return latest;
    final releases = (list.data as List)
        .whereType<Map<String, dynamic>>()
        .where((r) => r['draft'] != true && r['prerelease'] != true)
        .toList();
    return _selectNewestRelease(releases, requireInstaller: true) ?? latest;
  }

  /// Beta from GitHub (the default source for Beta): the newest release of the
  /// configured repo by version, including releases flagged as pre-release
  /// there (Stable's `releases/latest` skips those). Same repo and optional
  /// token as Stable.
  static Future<Map<String, dynamic>?> _fetchGithubBetaReleaseData() async {
    final repo = (SettingsService.instanceOrNull?.read(SettingsService.githubUpdateRepo) ?? _defaultGithubRepo).trim();
    final rawToken = SettingsService.instanceOrNull?.read(SettingsService.githubUpdateToken) ?? '';

    final headers = {'Accept': 'application/vnd.github+json'};
    if (rawToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer ${await CredentialVault.reveal(rawToken)}';
    }

    final response = await httpClient.get('https://api.github.com/repos/$repo/releases?per_page=30', headers: headers);
    if (response.statusCode != 200) return null;
    final rawList = response.data;
    if (rawList is! List) return null;
    final releases = rawList.whereType<Map<String, dynamic>>().where((r) => r['draft'] != true).toList();
    return _selectNewestRelease(releases, requireInstaller: true);
  }

  /// Auth headers for downloading an asset's `downloadUrl` directly — a
  /// separate HTTP request from the `releases/latest` API call above, and
  /// one that needs the same auth: a private Forgejo repo's (or private
  /// GitHub repo's) asset URLs 404 without it too, not just the API.
  static Future<Map<String, String>> assetDownloadHeaders() async {
    final instance = SettingsService.instanceOrNull;
    if (instance == null) return const {};

    if (channelUsesForgejo(_channel)) {
      // Through the plugin, the APK's `proxyDownloadUrl` is signed with the Jellyfin session.
      final route = PluginServicesRoute.instance;
      if (route.forgejo) return route.headers;
      if (!isBetaChannelConfigured) return const {};
      final token = await CredentialVault.reveal(instance.read(SettingsService.forgejoUpdateToken));
      return {'Authorization': 'token $token'};
    }

    final rawToken = instance.read(SettingsService.githubUpdateToken);
    if (rawToken.isEmpty) return const {};
    return {'Authorization': 'Bearer ${await CredentialVault.reveal(rawToken)}'};
  }

  /// Forgejo/Gitea's release JSON shares GitHub's field names (`tag_name`,
  /// `html_url`, `name`, `body`, `published_at`), so [_extractReleaseInfo]
  /// parses both without a separate mapper. Auth uses Gitea's
  /// `Authorization: token <PAT>` scheme, not GitHub's `Bearer`.
  static Future<Map<String, dynamic>?> _fetchForgejoReleaseData() async {
    final access = await forgejoAccess();
    if (access == null) return null;

    // The release list, not `releases/latest`: the newest Beta may have no
    // installer for this device (AA83), so the newest one that does wins.
    final response = await httpClient.get('${access.base}/api/v1/repos/$forgejoRepo/releases', headers: access.headers);
    if (response.statusCode != 200) return null;
    final rawList = response.data;
    if (rawList is! List) return null;
    final releases = rawList
        .whereType<Map<String, dynamic>>()
        .where((r) => r['draft'] != true && r['prerelease'] != true)
        .toList();
    return _selectNewestRelease(releases, requireInstaller: true);
  }

  /// Same repo/auth as [_fetchForgejoReleaseData], but queries the full
  /// release list instead of `releases/latest` — Forgejo/Gitea's `latest`
  /// deliberately excludes prereleases, which is exactly what this channel
  /// needs to see (quick iteration builds tagged as prereleases so they
  /// don't disturb Beta's own "latest"). [_selectNewestRelease] picks the
  /// highest *version*, not just the most recently created entry — a
  /// republished/edited release could otherwise sort out of version order.
  static Future<Map<String, dynamic>?> _fetchForgejoPrereleaseData() async {
    final access = await forgejoAccess();
    if (access == null) return null;

    final response = await httpClient.get('${access.base}/api/v1/repos/$forgejoRepo/releases', headers: access.headers);
    if (response.statusCode != 200) return null;

    final rawList = response.data;
    if (rawList is! List) return null;
    final releases = rawList.whereType<Map<String, dynamic>>().where((r) => r['draft'] != true).toList();
    return _selectNewestRelease(releases, requireInstaller: true);
  }

  /// BACKLOG-AA83: whether [assets] (release assets, raw or [_extractAssets]
  /// shaped, both carry `name`) hold an installer for THIS device: a matching
  /// APK on Android, a Windows installer, or this architecture's Linux
  /// packages. A release without one is never offered as an update — it would
  /// show "update available" with nothing to install. Platforms that have no
  /// installer matching here (macOS, iOS) are not filtered.
  static bool hasInstallerForThisDevice(List<dynamic> assets) {
    final override = installerCheckOverrideForTesting;
    if (override != null) return override(assets);
    if (Platform.isAndroid) return ApkUpdateInstallerService.findApkAsset(assets) != null;
    if (Platform.isWindows) return ApkUpdateInstallerService.findWindowsInstallerAsset(assets) != null;
    if (Platform.isLinux) return LinuxUpdateInstallerService.findUpdateAsset(assets) != null;
    return true;
  }

  /// Tests replace the per-platform installer check (which depends on the host
  /// running them).
  @visibleForTesting
  static bool Function(List<dynamic> assets)? installerCheckOverrideForTesting;

  static bool _releaseHasInstaller(Map<String, dynamic> release) {
    final assets = release['assets'];
    return hasInstallerForThisDevice(assets is List ? assets : const []);
  }

  /// Pure selection logic, split out from [_fetchForgejoPrereleaseData] so
  /// it's testable without a network layer: picks the release whose
  /// `tag_name` parses to the highest version (via the same
  /// [_parseVersionParts] used for update comparisons), or null for an
  /// empty list.
  ///
  /// With [requireInstaller] (AA83) a release that has no installer for this
  /// device is skipped, so the newest one the device can actually install wins.
  static Map<String, dynamic>? _selectNewestRelease(
    List<Map<String, dynamic>> releases, {
    bool requireInstaller = false,
  }) {
    if (releases.isEmpty) return null;
    Map<String, dynamic>? newest;
    List<int>? newestParts;
    for (final release in releases) {
      if (requireInstaller && !_releaseHasInstaller(release)) continue;
      final tag = release['tag_name'] as String? ?? '';
      final clean = tag.startsWith('v') ? tag.substring(1) : tag;
      final parts = _parseVersionParts(clean);
      if (newestParts == null || _compareVersionParts(parts, newestParts) > 0) {
        newest = release;
        newestParts = parts;
      }
    }
    return newest;
  }

  /// Returns positive if [a] > [b], negative if [a] < [b], 0 if equal —
  /// same digit-by-digit comparison [_isNewerVersion] does, factored out so
  /// [_selectNewestRelease] can reuse it for a full sort/max rather than
  /// just a boolean "is newer than current" check.
  static int _compareVersionParts(List<int> a, List<int> b) {
    final maxLength = a.length > b.length ? a.length : b.length;
    for (int i = 0; i < maxLength; i++) {
      final ai = i < a.length ? a[i] : 0;
      final bi = i < b.length ? b[i] : 0;
      if (ai != bi) return ai.compareTo(bi);
    }
    return 0;
  }

  /// Normalize a GitHub or Forgejo release JSON body into the shape the
  /// update UI (`update_dialog.dart`, `updates_settings_screen.dart`)
  /// expects. Beta releases on scrunchee-dev use real version tags, same as
  /// Stable's GitHub releases (not a fixed rolling tag), so both channels
  /// compare `tag_name` against [currentVersion] the same way. Returns null
  /// if there's no newer version than [currentVersion].
  static Map<String, dynamic>? _extractReleaseInfo(Map<String, dynamic> data, String currentVersion) {
    final latestVersion = data['tag_name'] as String;
    // Remove 'v' prefix if present
    final cleanVersion = latestVersion.startsWith('v') ? latestVersion.substring(1) : latestVersion;

    if (!_isNewerVersion(cleanVersion, currentVersion)) return null;
    // Never offer an update with nothing to install on this device (AA83).
    if (!_releaseHasInstaller(data)) return null;

    return {
      'currentVersion': currentVersion,
      'latestVersion': cleanVersion,
      'releaseUrl': data['html_url'] as String,
      'releaseName': data['name'] as String? ?? 'Version $cleanVersion',
      'releaseNotes': data['body'] as String? ?? '',
      'publishedAt': data['published_at'] as String,
      'assets': _extractAssets(data),
    };
  }

  /// GitHub and Forgejo/Gitea both shape release assets the same way:
  /// `{name, browser_download_url, size}`. Used by the in-app Android
  /// installer to find the right APK to download. When Forgejo goes through
  /// Scrunchee Sync, a Forgejo file also gets `proxyDownloadUrl`, the
  /// plugin's copy (kept in its shared cache, keyed by the file's Forgejo
  /// `uuid`); the in-app installer uses that. `downloadUrl` stays the
  /// Forgejo address, for the browser on Windows and Linux.
  static List<Map<String, dynamic>> _extractAssets(Map<String, dynamic> data) {
    final rawAssets = data['assets'];
    if (rawAssets is! List) return const [];
    final route = PluginServicesRoute.instance;
    return rawAssets.whereType<Map<String, dynamic>>().map((asset) {
      final downloadUrl = asset['browser_download_url'] as String? ?? '';
      final proxyUrl = route.forgejoDownloadUrl(downloadUrl, repo: forgejoRepo, version: asset['uuid'] as String?);
      return {
        'name': asset['name'] as String? ?? '',
        'downloadUrl': downloadUrl,
        if (proxyUrl != null) 'proxyDownloadUrl': proxyUrl,
        'size': asset['size'] as int? ?? 0,
      };
    }).toList();
  }

  @visibleForTesting
  static List<Map<String, dynamic>> extractAssetsForTesting(Map<String, dynamic> data) => _extractAssets(data);

  /// Internal method that performs the actual update check
  /// [respectCooldown] - if true, checks cooldown and updates last check time
  static Future<Map<String, dynamic>?> _performUpdateCheck({required bool respectCooldown}) async {
    if (!isUpdateCheckEnabled) {
      return null;
    }

    // Check cooldown if requested
    if (respectCooldown && !await shouldCheckForUpdates()) {
      return null;
    }

    try {
      final packageInfo = await PackageInfo.fromPlatform();
      // Not packageInfo.buildNumber -- see appBuildNumber's doc comment
      // (main.dart) for why that field can't be trusted on Android.
      final currentVersion = appBuildNumber > 0 ? '${packageInfo.version}+$appBuildNumber' : packageInfo.version;

      final data = await _fetchLatestReleaseData();
      final releaseInfo = data == null ? null : _extractReleaseInfo(data, currentVersion);

      if (releaseInfo != null) {
        // Check if this version was skipped
        final skippedVersion = await getSkippedVersion();
        if (skippedVersion == releaseInfo['latestVersion']) {
          if (respectCooldown) {
            await _updateLastCheckTime();
          }
          return null;
        }

        if (respectCooldown) {
          await _updateLastCheckTime();
        }

        return {'hasUpdate': true, ...releaseInfo};
      }

      // Update last check time even when no update (if respecting cooldown)
      if (respectCooldown) {
        await _updateLastCheckTime();
      }
    } catch (e) {
      _logger.e('Failed to check for updates: $e');
    }

    return null;
  }

  /// Test-only entry point for [_extractReleaseInfo] — the parsing logic
  /// itself is private since production code only reaches it through
  /// [_performUpdateCheck], but it's worth exercising directly against real
  /// GitHub- and Forgejo-shaped fixtures without a network layer.
  @visibleForTesting
  static Map<String, dynamic>? extractReleaseInfoForTesting(Map<String, dynamic> data, String currentVersion) =>
      _extractReleaseInfo(data, currentVersion);

  /// Test-only entry point for [_isNewerVersion].
  @visibleForTesting
  static bool isNewerVersionForTesting(String newVersion, String currentVersion) =>
      _isNewerVersion(newVersion, currentVersion);

  /// Test-only entry point for [_selectNewestRelease] (the Prerelease
  /// channel's pure selection logic).
  @visibleForTesting
  static Map<String, dynamic>? selectNewestReleaseForTesting(
    List<Map<String, dynamic>> releases, {
    bool requireInstaller = false,
  }) => _selectNewestRelease(releases, requireInstaller: requireInstaller);

  /// Check for updates on GitHub (manual check, ignores cooldown)
  /// Returns a map with update info, or null if no update or error
  static Future<Map<String, dynamic>?> checkForUpdates() {
    return _performUpdateCheck(respectCooldown: false);
  }

  /// Check for updates on startup (respects cooldown and skipped versions)
  /// Returns update info if available, null otherwise
  static Future<Map<String, dynamic>?> checkForUpdatesOnStartup() {
    return _performUpdateCheck(respectCooldown: true);
  }

  /// Parse a version string into `[MAJOR, MINOR, PATCH, BUILD]`. The build
  /// number is a real, load-bearing comparison component here, not dropped
  /// -- this project's versioning scheme (AGENTS.md Core Directive 5) is
  /// `0.MINOR.0+BUILD`, where MINOR only bumps for "distinct" feature
  /// merges and PATCH never changes at all. A build-only release (the
  /// common case -- BUILD bumps on every merge) previously compared equal
  /// to the version it replaced, since MAJOR.MINOR.PATCH alone can't tell
  /// them apart, making most releases in this project's history invisible
  /// to this exact check. A missing build suffix (a version string with no
  /// `+`) parses its build component as `0`, which is still directly
  /// comparable against a real build number via `_compareVersionParts`.
  static List<int> _parseVersionParts(String version) {
    final plusIndex = version.indexOf('+');
    final semverPart = plusIndex == -1 ? version : version.substring(0, plusIndex);
    final buildPart = plusIndex == -1 ? null : version.substring(plusIndex + 1);
    final parts = semverPart.split('.').map((p) => int.tryParse(p.split('-').first) ?? 0).toList();
    parts.add(buildPart == null ? 0 : (int.tryParse(buildPart.split('-').first) ?? 0));
    return parts;
  }

  /// Compare two version strings
  /// Returns true if newVersion is newer than currentVersion
  static bool _isNewerVersion(String newVersion, String currentVersion) {
    try {
      return _compareVersionParts(_parseVersionParts(newVersion), _parseVersionParts(currentVersion)) > 0;
    } catch (e) {
      _logger.e('Error comparing versions: $e');
      return false;
    }
  }
}
