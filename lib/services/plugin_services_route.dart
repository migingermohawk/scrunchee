import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

/// Which outside services this device reaches through Scrunchee Sync on the
/// Jellyfin server, and how to sign those calls. Set by each sync
/// (`runScrunchSync`): when the plugin holds the TMDB key or the Forgejo
/// token, the app asks the plugin and stores no key of its own. Kept in
/// memory only (the Jellyfin session it signs with is already stored with
/// that connection); until the first sync of this run has finished, callers
/// that need it can wait with [whenSynced].
class PluginServicesRoute {
  PluginServicesRoute._();

  static final PluginServicesRoute instance = PluginServicesRoute._();

  String _jellyfinBaseUrl = '';
  Map<String, String> _headers = const {};
  bool _tmdb = false;
  bool _tmdbImages = false;
  bool _forgejo = false;
  Completer<void> _synced = Completer<void>();

  /// TMDB calls go through the plugin (`/ScrunchSync/v1/tmdb/3`).
  bool get tmdb => _tmdb && _jellyfinBaseUrl.isNotEmpty;

  /// TMDB pictures load through the plugin's shared cache (`/ScrunchSync/v1/tmdb/image`).
  bool get tmdbImages => _tmdbImages && _jellyfinBaseUrl.isNotEmpty;

  /// Forgejo calls go through the plugin (`/ScrunchSync/v1/forgejo`).
  bool get forgejo => _forgejo && _jellyfinBaseUrl.isNotEmpty;

  /// The Jellyfin session headers the plugin's endpoints are called with.
  Map<String, String> get headers => _headers;

  String get tmdbApiBase => '${_trimmedBase()}/ScrunchSync/v1/tmdb/3';

  String get forgejoBase => '${_trimmedBase()}/ScrunchSync/v1/forgejo';

  /// The plugin's copy of a TMDB picture at [url] (`https://image.tmdb.org/t/p/<size>/<file>`),
  /// or null when [url] isn't one or pictures don't go through the plugin.
  Uri? tmdbImageUri(Uri url) {
    if (!tmdbImages || url.host != 'image.tmdb.org') return null;
    final segments = url.pathSegments;
    // t / p / <size> / <file>
    if (segments.length != 4 || segments[0] != 't' || segments[1] != 'p') return null;
    return Uri.parse('${_trimmedBase()}/ScrunchSync/v1/tmdb/image/${segments[2]}/${segments[3]}');
  }

  /// The plugin's address for a Forgejo release file at [downloadUrl]
  /// (`<forgejo>/<repo>/releases/download/<tag>/<file>`), with [version]
  /// (the file's Forgejo id) so the plugin can keep it in its cache. Null
  /// when [downloadUrl] isn't one of [repo]'s release files or Forgejo
  /// doesn't go through the plugin.
  String? forgejoDownloadUrl(String downloadUrl, {required String repo, String? version}) {
    if (!forgejo) return null;
    final marker = '/$repo/releases/download/';
    final at = downloadUrl.indexOf(marker);
    if (at < 0) return null;
    final rest = downloadUrl.substring(at + marker.length);
    if (rest.isEmpty) return null;
    final v = version == null || version.isEmpty ? '' : '?v=${Uri.encodeQueryComponent(version)}';
    return '$forgejoBase/download/$rest$v';
  }

  /// Records what the plugin on the Jellyfin server at [jellyfinBaseUrl]
  /// offers, signed with [headers]. Passing false for all three turns the
  /// route off (no plugin, or nothing set up on it).
  void update({
    required String jellyfinBaseUrl,
    required Map<String, String> headers,
    required bool tmdb,
    required bool tmdbImages,
    required bool forgejo,
  }) {
    _jellyfinBaseUrl = jellyfinBaseUrl;
    _headers = Map.unmodifiable(headers);
    _tmdb = tmdb;
    _tmdbImages = tmdbImages;
    _forgejo = forgejo;
  }

  /// Marks this run's first sync as finished (with or without the plugin),
  /// releasing anyone in [whenSynced].
  void markSynced() {
    if (!_synced.isCompleted) _synced.complete();
  }

  /// Waits until this run's first sync has finished, or [timeout] passes,
  /// so a call made right at start-up (the update check) doesn't miss the route.
  Future<void> whenSynced({Duration timeout = const Duration(seconds: 15)}) =>
      _synced.future.timeout(timeout, onTimeout: () {});

  String _trimmedBase() =>
      _jellyfinBaseUrl.endsWith('/') ? _jellyfinBaseUrl.substring(0, _jellyfinBaseUrl.length - 1) : _jellyfinBaseUrl;

  @visibleForTesting
  void resetForTesting() {
    _jellyfinBaseUrl = '';
    _headers = const {};
    _tmdb = false;
    _tmdbImages = false;
    _forgejo = false;
    _synced = Completer<void>();
  }
}
