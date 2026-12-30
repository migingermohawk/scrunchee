/// When a Scrob person is drawn with their Jellyfin picture instead of their Scrob one
/// (`ScrobPicturesProvider`; display only, Scrob is never changed). The names are also the
/// plugin's values.
enum ScrobPictureMode {
  /// Scrob pictures only.
  off,

  /// The Jellyfin picture only where the Scrob account has none.
  missing,

  /// The Jellyfin picture wherever there is one (the default).
  always,
}
