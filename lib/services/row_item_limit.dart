import 'dart:math' as math;

import '../media/media_server_client.dart';
import 'base_shared_preferences_service.dart';
import 'settings_service.dart';
import 'trackers/tracker_settings.dart';

/// BACKLOG-AA39: one row length for every row in the app — Home, Library,
/// Discovery, landing pages and the detail pages' rows (a season's episode
/// list is the one exception and always shows the whole season). A row
/// shows this many titles, then its View All card. Set per profile in
/// Settings → Display, or by the jf-scrunchee plugin.
class RowItemLimit {
  RowItemLimit._();

  static const choices = [5, 10, 15, 20, 25, 30];
  static const defaultValue = 10;

  static IntPref prefFor(String? profileId) =>
      profileId == null ? SettingsService.rowItemLimit : SettingsService.rowItemLimitForProfile(profileId);

  /// The active profile's pref (the global one before a profile is active).
  static IntPref get activePref => prefFor(TrackerSettings.activeProfileId);

  /// Snaps a stored or synced value onto [choices].
  static int normalize(int value) => (((value.clamp(choices.first, choices.last) + 2) ~/ 5) * 5);

  /// The active profile's row length.
  static int read() {
    final svc = SettingsService.instanceOrNull;
    return svc == null ? defaultValue : normalize(svc.read(activePref));
  }

  /// How many titles to fetch for a row: today's preview size, or the row
  /// length when that's bigger, so a row can fill up and still know there's
  /// more for View All.
  static int fetchSize({int atLeast = defaultHubPreviewLimit}) => math.max(atLeast, read());
}
