import 'base_shared_preferences_service.dart';
import 'settings_service.dart';
import 'trackers/tracker_settings.dart';

/// BACKLOG-AA53: the sidebar's look, per profile. Set in Settings →
/// Appearance → Navigation, or by the jf-scrunchee plugin.
class NavigationStyles {
  NavigationStyles._();

  static EnumPref<NavigationStyle> prefFor(String? profileId) =>
      profileId == null ? SettingsService.navigationStyle : SettingsService.navigationStyleForProfile(profileId);

  /// The active profile's pref (the global one before a profile is active).
  static EnumPref<NavigationStyle> get activePref => prefFor(TrackerSettings.activeProfileId);
}
