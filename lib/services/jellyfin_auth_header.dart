/// Build the `MediaBrowser` Authorization header value the way the Jellyfin
/// SDK formats it. Used at auth time and on every authenticated request so
/// the server sees a consistent client identity.
///
/// Values are quote-stripped: the header grammar has no escape for `"`, so a
/// device name like `My "cool" TV` would otherwise corrupt every field after
/// it.
String buildJellyfinAuthHeader({
  required String clientName,
  required String clientVersion,
  required String deviceName,
  required String deviceId,
  String? accessToken,
}) {
  String quoted(String value) => '"${value.replaceAll('"', '')}"';
  final parts = <String>[
    'Client=${quoted(clientName)}',
    'Device=${quoted(deviceName)}',
    'DeviceId=${quoted(deviceId)}',
    'Version=${quoted(clientVersion)}',
    if (accessToken != null && accessToken.isNotEmpty) 'Token=${quoted(accessToken)}',
  ];
  return 'MediaBrowser ${parts.join(', ')}';
}

/// The device name and app version this app signs its Jellyfin calls with.
/// [JellyfinClient.create] looks them up (both need an await) and keeps them
/// here, so headers built without awaiting, such as Scrunchee Sync's and the
/// Seerr and TMDB routes through it, sign the same way and the server sees
/// one device instead of a second "Scrunchee 1.0" one.
abstract final class JellyfinClientIdentity {
  static const _fallbackName = 'Scrunchee';
  static const _fallbackVersion = '1.0';

  static String _deviceName = _fallbackName;
  static String _version = _fallbackVersion;

  static String get deviceName => _deviceName;
  static String get version => _version;

  static void remember({required String deviceName, required String version}) {
    if (deviceName.isNotEmpty) _deviceName = deviceName;
    if (version.isNotEmpty) _version = version;
  }

  static void debugReset() {
    _deviceName = _fallbackName;
    _version = _fallbackVersion;
  }
}
