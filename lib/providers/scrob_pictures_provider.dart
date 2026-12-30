import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../media/ids.dart';
import '../models/comments/unified_comment.dart';
import '../services/jellyfin_client.dart';
import '../services/scrob/scrob_picture_mode.dart';
import '../services/scrunch_sync_client.dart';
import '../services/settings_service.dart';
import 'multi_server_provider.dart';

/// Shows each Scrob account's Jellyfin picture in place of its Scrob one, as the profile's
/// "Jellyfin profile pictures" setting says: always (the default), only where the Scrob account
/// has no picture, or off. Display only: nothing is written
/// to Scrob. Which account is whose comes from the plugin (Scrob keys under Accounts and
/// services); an account it doesn't link, or a person with no Jellyfin picture, keeps the Scrob
/// picture. Your own account needs no plugin: the app knows both sides ([ownScrobUserId] and the
/// signed-in Jellyfin user), so your picture swaps even on an older plugin or none. Every place a Scrob person is drawn (Social, Scrob profiles, the Friends rail,
/// watched-by and comments) goes through [scrobAvatarUrl].
class ScrobPicturesProvider extends ChangeNotifier {
  ScrobPicturesProvider(
    this._multiServer, {
    String? profileId,
    Future<int?> Function()? ownScrobUserId,
    @visibleForTesting ScrunchSyncClient? Function()? client,
    @visibleForTesting Future<ScrunchScrobPictureLink?> Function()? ownLink,
  }) : _profileId = profileId,
       _ownScrobUserId = ownScrobUserId,
       _clientOverride = client,
       _ownLinkOverride = ownLink {
    try {
      _mode = SettingsService.instance.listenable(_pref)..addListener(notifyListeners);
    } catch (_) {
      // Settings not available (a test).
    }
    _multiServer.addOnlineServersListener(_onOnlineServersChanged);
    unawaited(refresh());
  }

  final MultiServerProvider _multiServer;
  final String? _profileId;
  final ScrunchSyncClient? Function()? _clientOverride;
  final Future<int?> Function()? _ownScrobUserId;
  final Future<ScrunchScrobPictureLink?> Function()? _ownLinkOverride;
  ValueNotifier<ScrobPictureMode>? _mode;
  bool _disposed = false;
  bool _loaded = false;
  Future<void>? _loading;

  Map<int, ScrunchScrobPictureLink> _links = const {};
  String _jellyfinBaseUrl = '';
  String _jellyfinToken = '';

  EnumPref<ScrobPictureMode> get _pref => _profileId == null
      ? SettingsService.scrobPictureMode
      : SettingsService.scrobPictureModeForProfile(_profileId);

  ScrobPictureMode get mode => _mode?.value ?? ScrobPictureMode.always;

  /// The picture to draw for Scrob account [scrobUserId]: its Jellyfin picture when the account is
  /// linked and [mode] allows it (always, or missing with no [scrobAvatarUrl]), else [scrobAvatarUrl].
  String? avatarFor(int? scrobUserId, String? scrobAvatarUrl) {
    final mode = this.mode;
    if (scrobUserId == null || mode == ScrobPictureMode.off) return scrobAvatarUrl;
    if (mode == ScrobPictureMode.missing && scrobAvatarUrl != null) return scrobAvatarUrl;
    final link = _links[scrobUserId];
    if (link == null || _jellyfinBaseUrl.isEmpty) return scrobAvatarUrl;
    return Uri.parse('$_jellyfinBaseUrl/Users/${Uri.encodeComponent(link.jellyfinUserId)}/Images/Primary')
        .replace(
          queryParameters: {
            if (link.imageTag.isNotEmpty) 'tag': link.imageTag,
            if (_jellyfinToken.isNotEmpty) 'api_key': _jellyfinToken,
          },
        )
        .toString();
  }

  void _onOnlineServersChanged(Set<String> _) {
    if (!_loaded) unawaited(refresh());
  }

  /// Asks the plugin for the links again (once per session, and when a server comes online
  /// before the first answer).
  Future<void> refresh() => _loading ??= _load().whenComplete(() => _loading = null);

  Future<void> _load() async {
    final client = _buildClient();
    if (client == null) return;
    try {
      final links = await client.fetchScrobPictureLinks();
      final own = await _ownLink();
      if (_disposed) return;
      final byScrobId = {for (final l in links ?? const <ScrunchScrobPictureLink>[]) l.scrobUserId: l};
      if (own != null) byScrobId.putIfAbsent(own.scrobUserId, () => own);
      if (links == null && byScrobId.isEmpty) return;
      _links = byScrobId;
      _jellyfinBaseUrl = client.baseUrl;
      _jellyfinToken = client.accessToken;
      // Without the plugin's list, ask again when a server comes back (it may be updated by then).
      _loaded = links != null;
      notifyListeners();
    } finally {
      if (_clientOverride == null) client.dispose();
    }
  }

  /// Your own Scrob account and Jellyfin user, when you have a Jellyfin picture.
  Future<ScrunchScrobPictureLink?> _ownLink() async {
    if (_ownLinkOverride != null) return _ownLinkOverride();
    final jellyfin = _jellyfinClient();
    if (jellyfin == null || _ownScrobUserId == null) return null;
    try {
      final scrobId = await _ownScrobUserId();
      if (scrobId == null) return null;
      final tag = await jellyfin.ownPictureTag();
      if (tag == null) return null;
      return ScrunchScrobPictureLink(scrobUserId: scrobId, jellyfinUserId: jellyfin.connection.userId, imageTag: tag);
    } catch (_) {
      return null;
    }
  }

  JellyfinClient? _jellyfinClient() {
    for (final serverId in _multiServer.onlineServerIds) {
      final client = _multiServer.getClientForServer(ServerId(serverId));
      if (client is JellyfinClient) return client;
    }
    return null;
  }

  /// Null when no Jellyfin server is online (the plugin lives on one).
  ScrunchSyncClient? _buildClient() {
    if (_clientOverride != null) return _clientOverride();
    final connection = _jellyfinClient()?.connection;
    if (connection == null) return null;
    return ScrunchSyncClient(
      baseUrl: connection.baseUrl,
      accessToken: connection.accessToken,
      deviceId: connection.deviceId,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _mode?.removeListener(notifyListeners);
    _multiServer.removeOnlineServersListener(_onOnlineServersChanged);
    super.dispose();
  }
}

/// The picture to draw for a Scrob person: see [ScrobPicturesProvider.avatarFor]. Rebuilds the
/// caller when the setting or the links change (pass [listen] false outside a build); the Scrob
/// picture when there's no provider.
String? scrobAvatarUrl(BuildContext context, int? scrobUserId, String? scrobAvatarUrl, {bool listen = true}) =>
    Provider.of<ScrobPicturesProvider?>(context, listen: listen)?.avatarFor(scrobUserId, scrobAvatarUrl) ??
    scrobAvatarUrl;

/// [scrobAvatarUrl] for a comment's author: only Scrob comments are swapped (a Trakt author id is
/// a Trakt one, not Scrob's).
String? commentAvatarUrl(BuildContext context, UnifiedComment comment) => comment.source == CommentSource.scrob
    ? scrobAvatarUrl(context, comment.authorId, comment.avatarUrl)
    : comment.avatarUrl;
