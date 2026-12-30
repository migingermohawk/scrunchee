import '../settings_service.dart';

/// Trakt API base URLs, and the credentials of the Trakt app the user registered.
///
/// The client_id/client_secret are not built into the app (BACKLOG-AA79): the
/// jf-scrunchee plugin supplies them, or they are entered in Settings →
/// Integrations. Register an app at https://trakt.tv/oauth/applications.
class TraktConstants {
  TraktConstants._();

  static String get clientId => SettingsService.instanceOrNull?.read(SettingsService.traktClientId).trim() ?? '';
  static String get clientSecret =>
      SettingsService.instanceOrNull?.read(SettingsService.traktClientSecret).trim() ?? '';

  /// Whether both Trakt credentials have been provided.
  static bool get isConfigured => clientId.isNotEmpty && clientSecret.isNotEmpty;

  /// Shown when a Trakt sign-in is attempted without credentials.
  static const String notConfiguredMessage =
      'Trakt is not set up: add the Trakt client ID and secret in Settings → Integrations, or have the Scrunchee plugin supply them.';

  static const String apiBase = 'https://api.trakt.tv';
  static const String apiVersion = '2';

  // OAuth endpoints
  static const String deviceCodeUrl = '$apiBase/oauth/device/code';
  static const String deviceTokenUrl = '$apiBase/oauth/device/token';
  static const String tokenUrl = '$apiBase/oauth/token';
  static const String revokeUrl = '$apiBase/oauth/revoke';

  // Scopes — Trakt's OAuth doesn't use granular scopes; "public" is the only value
  static const String scope = 'public';

  /// Headers required on every Trakt API call.
  static Map<String, String> headers({String? accessToken}) {
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'trakt-api-version': apiVersion,
      'trakt-api-key': clientId,
      if (accessToken != null) 'Authorization': 'Bearer $accessToken',
      // Trakt's own GET responses carry `Cache-Control: max-age=28800`
      // (8 hours, public) -- found live 2026-09-02: Android's platform HTTP
      // client (Cronet) honors that and silently served a cached response
      // for a comments list minutes after a real, confirmed DELETE against
      // one of the comments in it (the same URL kept "responding" in 2-4ms,
      // nowhere near a real round trip). This app's own state already
      // reflects writes correctly (BACKLOG-U4's local-mutation fix), but
      // any *other* fresh read of the same endpoint -- a new screen mount,
      // a different session -- would still see Trakt's stale 8-hour-old
      // cache without this. Forces every Trakt request to bypass any
      // client-side HTTP cache entirely, regardless of what the server's
      // own response headers say.
      'Cache-Control': 'no-store',
    };
  }
}

/// Build a `SharedPreferences` key scoped to the given Plex profile UUID.
/// Mirrors the `_userPrefix` pattern in [StorageService] so each profile gets
/// its own Trakt session and sync queue.
String traktUserKey(String userUuid, String baseKey) => userUuid.isEmpty ? baseKey : 'user_${userUuid}_$baseKey';

/// Scrobble lifecycle state sent to Trakt's `/scrobble/{name}` endpoints.
enum TraktScrobbleState { start, pause, stop }

/// Direction of a watched-status sync push.
enum TraktSyncOp {
  add,
  remove;

  static TraktSyncOp fromName(String name) =>
      values.firstWhere((v) => v.name == name, orElse: () => throw ArgumentError('Unknown TraktSyncOp: $name'));
}

/// Trakt-relevant media types. Accepts the neutral [MediaKind.id] string
/// (`'movie'`, `'episode'`) used across both Plex and Jellyfin watch events.
enum TraktMediaKind {
  movie,
  episode,
  season,
  show;

  static TraktMediaKind? tryFromMediaKindId(String type) => switch (type) {
    'movie' => movie,
    'episode' => episode,
    _ => null,
  };

  static TraktMediaKind fromName(String name) =>
      values.firstWhere((v) => v.name == name, orElse: () => throw ArgumentError('Unknown TraktMediaKind: $name'));
}
