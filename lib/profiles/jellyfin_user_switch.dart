import '../connection/connection.dart';
import '../connection/connection_registry.dart';
import '../exceptions/media_server_exceptions.dart';
import '../services/jellyfin_auth_service.dart';
import '../utils/app_logger.dart';
import 'profile_connection.dart';
import 'profile_connection_registry.dart';

/// Outcome of a Jellyfin virtual-user first-activation mint attempt.
enum JellyfinUserSwitchStatus { success, cancelled, failed }

class JellyfinUserSwitchResult {
  final JellyfinUserSwitchStatus status;
  final JellyfinConnection? connection;

  const JellyfinUserSwitchResult._(this.status, this.connection);

  bool get succeeded => status == JellyfinUserSwitchStatus.success;
}

/// Callback that prompts for this user's password during a single mint
/// attempt, offering Quick Connect as an alternative. Returns:
/// - `null` if the user cancelled
/// - a record with [password] set to try `AuthenticateByName`
/// - a record with [quickConnectConnection] already set when the dialog
///   completed a full Quick Connect round-trip itself (no further auth call
///   needed — the returned connection is already valid)
typedef JellyfinPasswordEntryPrompt =
    Future<({String? password, JellyfinConnection? quickConnectConnection})?> Function({String? errorMessage});

/// Mint a fresh [JellyfinConnection] for one specific user of a Jellyfin
/// server the app already knows about (`baseUrl`/`baseUrls` from any other
/// already-registered connection to that same server).
///
/// Jellyfin has no Plex-style "switch without credentials" endpoint — every
/// user, including one the app has never authenticated before, needs a real
/// `AuthenticateByName` (or Quick Connect) round-trip. For users with no
/// password ([hasPassword] false) this is a single silent call, no prompt.
/// For password-protected users, [promptForPassword] is only invoked when
/// [allowPrompt] is true — a passive/background rebind must not pop a
/// dialog, mirroring `switchPlexHomeUserWithPin`'s `requiresPin`/prompt
/// gating.
///
/// Used by both `ActiveProfileBinder` (lazy-minting a missing connection on
/// activation) and `profile_activation.dart`'s pre-verify pass (so a wrong
/// password never flips the active profile) — see `mintPlexHomeUserToken`
/// for the equivalent Plex shape this mirrors.
Future<JellyfinUserSwitchResult> mintJellyfinUserConnection({
  required String baseUrl,
  List<String>? baseUrls,
  required String username,
  required bool hasPassword,
  required String deviceId,
  required bool allowPrompt,
  required JellyfinPasswordEntryPrompt promptForPassword,
  required JellyfinConnectionAuthService authService,
  ConnectionRegistry? persistToConnections,
  ProfileConnectionRegistry? persistTo,
  String? persistProfileId,
  String? logLabel,
}) async {
  assert((persistTo == null) == (persistProfileId == null), 'persistTo and persistProfileId go together');

  Future<JellyfinUserSwitchResult> finish(JellyfinConnection conn) async {
    if (persistToConnections != null) await persistToConnections.upsert(conn);
    if (persistTo != null && persistProfileId != null) {
      await persistTo.upsert(
        ProfileConnection(
          profileId: persistProfileId,
          connectionId: conn.id,
          userToken: conn.accessToken,
          userIdentifier: conn.userId,
          tokenAcquiredAt: DateTime.now(),
        ),
      );
    }
    return JellyfinUserSwitchResult._(JellyfinUserSwitchStatus.success, conn);
  }

  if (!hasPassword) {
    try {
      final conn = await authService.authenticateByName(
        baseUrl: baseUrl,
        baseUrls: baseUrls,
        username: username,
        password: '',
        deviceId: deviceId,
      );
      return await finish(conn);
    } catch (e, st) {
      appLogger.e(
        'mintJellyfinUserConnection: passwordless auth failed${logLabel == null ? '' : ' for $logLabel'}',
        error: e,
        stackTrace: st,
      );
      return const JellyfinUserSwitchResult._(JellyfinUserSwitchStatus.failed, null);
    }
  }

  if (!allowPrompt) {
    appLogger.i(
      'mintJellyfinUserConnection: suppressing password prompt for passive rebind${logLabel == null ? '' : ' of $logLabel'}',
    );
    return const JellyfinUserSwitchResult._(JellyfinUserSwitchStatus.failed, null);
  }

  String? error;
  while (true) {
    final entry = await promptForPassword(errorMessage: error);
    if (entry == null) return const JellyfinUserSwitchResult._(JellyfinUserSwitchStatus.cancelled, null);

    final quickConnectConn = entry.quickConnectConnection;
    if (quickConnectConn != null) return await finish(quickConnectConn);

    final password = entry.password;
    if (password == null || password.isEmpty) {
      error = 'Password is required';
      continue;
    }
    try {
      final conn = await authService.authenticateByName(
        baseUrl: baseUrl,
        baseUrls: baseUrls,
        username: username,
        password: password,
        deviceId: deviceId,
      );
      return await finish(conn);
    } on MediaServerAuthException catch (e) {
      appLogger.w('mintJellyfinUserConnection: password rejected${logLabel == null ? '' : ' for $logLabel'}', error: e);
      error = 'Incorrect password';
    } catch (e, st) {
      appLogger.e(
        'mintJellyfinUserConnection: auth failed${logLabel == null ? '' : ' for $logLabel'}',
        error: e,
        stackTrace: st,
      );
      return const JellyfinUserSwitchResult._(JellyfinUserSwitchStatus.failed, null);
    }
  }
}
