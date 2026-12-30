import '../../settings_service.dart';

/// Simkl API endpoints, and the client ID of the Simkl app the user registered.
///
/// The client ID is not built into the app (BACKLOG-AA79): the jf-scrunchee
/// plugin supplies it, or it is entered in Settings → Integrations. Register at
/// https://simkl.com/settings/developer — app type should be "Commandline /
/// Console / Device code" (the same flow Trakt uses).
class SimklConstants {
  SimklConstants._();

  /// Client ID of the registered Simkl app; empty until provided.
  static String get clientId => SettingsService.instanceOrNull?.read(SettingsService.simklClientId).trim() ?? '';

  /// Whether the Simkl client ID has been provided.
  static bool get isConfigured => clientId.isNotEmpty;

  /// Shown when a Simkl sign-in is attempted without a client ID.
  static const String notConfiguredMessage =
      'Simkl is not set up: add the Simkl client ID in Settings → Integrations, or have the Scrunchee plugin supply it.';

  static const String apiBase = 'https://api.simkl.com';

  // OAuth (device-code / PIN) endpoints
  static const String pinUrl = '$apiBase/oauth/pin';

  /// Poll URL for a given user code. Append `/<userCode>?client_id=...`.
  static String pinPollUrl(String userCode) => '$apiBase/oauth/pin/$userCode';

  /// Web page the user visits to enter the code.
  static const String verificationUrl = 'https://simkl.com/pin';

  /// Headers on every Simkl request. `simkl-api-key` is required on all
  /// endpoints, authed or not.
  static Map<String, String> headers({String? accessToken}) => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    'simkl-api-key': clientId,
    if (accessToken != null) 'Authorization': 'Bearer $accessToken',
  };
}
