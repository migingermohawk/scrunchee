import 'package:collection/collection.dart';
import 'package:uuid/uuid.dart';

import '../connection/request_service_connection.dart';
import '../connection/request_service_registry.dart';
import '../profiles/profile_request_service_connection.dart';
import '../profiles/profile_request_service_registry.dart';
import '../utils/app_logger.dart';

/// Outcome of [SeerrAutoConnectService.connect].
class SeerrAutoConnectResult {
  final bool success;
  final int? seerrUserId;
  final String? error;

  const SeerrAutoConnectResult._({required this.success, this.seerrUserId, this.error});

  const SeerrAutoConnectResult.connected(int seerrUserId) : this._(success: true, seerrUserId: seerrUserId);

  const SeerrAutoConnectResult.failed(String error) : this._(success: false, error: error);
}

/// Persists a profile's connection to Seerr, given an already-known Seerr
/// user id — `BACKLOG-D1`'s replacement for the original per-profile
/// email+password login.
///
/// Deliberately does NOT resolve or create the Seerr account itself (an
/// earlier design called Seerr's own `GET /api/v1/user/jellyfin/:id` and
/// `POST /api/v1/user/import-from-jellyfin`, but the admin explicitly wants
/// Seerr accounts kept fully independent/local, not auto-linked or
/// auto-created via Jellyfin identity — see 2026-09-08's revision). The
/// [seerrUserId] passed in here comes from an admin-entered mapping instead
/// — either the Jellyfin plugin's own config page (`BACKLOG-G1`, synced via
/// `ScrunchSyncKeys.seerrUserId`) or typed in manually in Seerr settings.
class SeerrAutoConnectService {
  const SeerrAutoConnectService();

  Future<SeerrAutoConnectResult> connect({
    required RequestServiceRegistry registry,
    required ProfileRequestServiceRegistry profileRegistry,
    required String profileId,
    required int seerrUserId,
    required String seerrBaseUrl,
    required String seerrApiKey,
  }) async {
    if (seerrBaseUrl.isEmpty || seerrApiKey.isEmpty) {
      return const SeerrAutoConnectResult.failed('Seerr base URL/API key not set');
    }

    final existing = (await registry.list()).firstWhereOrNull((c) => c.kind == RequestServiceKind.seerr);
    final connection = RequestServiceConnection(
      id: existing?.id ?? const Uuid().v4(),
      kind: RequestServiceKind.seerr,
      displayName: 'Seerr',
      baseUrl: seerrBaseUrl,
      apiKey: seerrApiKey,
      createdAt: existing?.createdAt ?? DateTime.now(),
    );
    await registry.upsert(connection);

    await profileRegistry.upsert(
      ProfileRequestServiceConnection(
        profileId: profileId,
        requestServiceConnectionId: connection.id,
        seerrUserId: seerrUserId,
      ),
    );

    appLogger.i('SeerrAutoConnectService: connected profile $profileId to Seerr user $seerrUserId');
    return SeerrAutoConnectResult.connected(seerrUserId);
  }

  /// Connects [profileId] to Seerr through Scrunchee Sync's proxy on the
  /// Jellyfin server [jellyfinConnectionId]: no Seerr key is stored, the
  /// connection is linked to that Jellyfin connection instead, and
  /// [SeerrProvider] signs each call with its Jellyfin session. Replaces a
  /// Seerr admin key an older plugin had handed out, since the same row is
  /// overwritten.
  Future<SeerrAutoConnectResult> connectViaPlugin({
    required RequestServiceRegistry registry,
    required ProfileRequestServiceRegistry profileRegistry,
    required String profileId,
    required int seerrUserId,
    required String jellyfinConnectionId,
    required String jellyfinBaseUrl,
  }) async {
    if (jellyfinBaseUrl.isEmpty) {
      return const SeerrAutoConnectResult.failed('Jellyfin server address not known');
    }

    final existing = (await registry.list()).firstWhereOrNull((c) => c.kind == RequestServiceKind.seerr);
    final connection = RequestServiceConnection(
      id: existing?.id ?? const Uuid().v4(),
      kind: RequestServiceKind.seerr,
      displayName: 'Seerr',
      baseUrl: seerrProxyBaseUrl(jellyfinBaseUrl),
      linkedConnectionId: jellyfinConnectionId,
      createdAt: existing?.createdAt ?? DateTime.now(),
    );
    await registry.upsert(connection);

    await profileRegistry.upsert(
      ProfileRequestServiceConnection(
        profileId: profileId,
        requestServiceConnectionId: connection.id,
        seerrUserId: seerrUserId,
      ),
    );

    appLogger.i('SeerrAutoConnectService: connected profile $profileId to Seerr user $seerrUserId through the plugin');
    return SeerrAutoConnectResult.connected(seerrUserId);
  }
}

/// Scrunchee Sync's Seerr proxy on the Jellyfin server at [jellyfinBaseUrl].
/// [SeerrClient]'s `/api/v1/...` paths are appended to it unchanged.
String seerrProxyBaseUrl(String jellyfinBaseUrl) {
  final trimmed = jellyfinBaseUrl.endsWith('/')
      ? jellyfinBaseUrl.substring(0, jellyfinBaseUrl.length - 1)
      : jellyfinBaseUrl;
  return '$trimmed/ScrunchSync/v1/seerr';
}
