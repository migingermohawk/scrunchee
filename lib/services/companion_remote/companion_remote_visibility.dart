import '../settings_service.dart';
import '../trackers/tracker_settings.dart';

/// BACKLOG-AA61: whether the Companion Remote is shown, per profile. Off by
/// default; set in Settings, or by the jf-scrunchee plugin.
class CompanionRemoteVisibility {
  CompanionRemoteVisibility._();

  static BoolPref prefFor(String? profileId) => profileId == null
      ? SettingsService.showCompanionRemote
      : SettingsService.showCompanionRemoteForProfile(profileId);

  /// The active profile's pref (the global one before a profile is active).
  static BoolPref get activePref => prefFor(TrackerSettings.activeProfileId);
}

/// Feature 57: whether this device runs the receiving server (Send to and
/// remote control), per profile. On by default on desktop and TV; set in
/// Settings, or by the jf-scrunchee plugin. Only ever on while
/// [CompanionRemoteVisibility] is.
class CompanionRemoteHost {
  CompanionRemoteHost._();

  static BoolPref prefFor(String? profileId) => profileId == null
      ? SettingsService.enableCompanionRemoteServer
      : SettingsService.enableCompanionRemoteServerForProfile(profileId);

  /// The active profile's pref (the global one before a profile is active).
  static BoolPref get activePref => prefFor(TrackerSettings.activeProfileId);
}
