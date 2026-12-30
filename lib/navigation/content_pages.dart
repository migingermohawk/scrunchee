import '../services/base_shared_preferences_service.dart';
import '../services/settings_service.dart';
import '../services/trackers/tracker_settings.dart';

/// Feature 76 (BACKLOG-AB3): whether content pages open inside their tab, so the sidebar (TV and
/// desktop) or the bottom bar (phones) stays. Content pages are titles (Library and Discovery),
/// cast, genre, studio, network and platform pages, View All and category grids, collections,
/// playlists, profiles, Trakt comments, notifications, the Live TV schedule, Downloads sync rules
/// and Settings pages. The player, sign-in, profile switching and the editors always open full
/// screen ([pushFullScreen]).
abstract final class ContentPagesInTab {
  static BoolPref prefFor(String? profileId) => profileId == null
      ? SettingsService.keepNavOnContentPages
      : SettingsService.keepNavOnContentPagesForProfile(profileId);

  /// The active profile's setting (on while settings are not yet available).
  static bool get enabled {
    final settings = SettingsService.instanceOrNull;
    if (settings == null) return true;
    return settings.read(prefFor(TrackerSettings.activeProfileId));
  }
}
