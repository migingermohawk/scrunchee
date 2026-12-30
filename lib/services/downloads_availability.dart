import '../utils/platform_detector.dart';
import 'base_shared_preferences_service.dart';
import 'settings_service.dart';
import 'trackers/tracker_settings.dart';

/// The kinds of device the app runs on, for settings that differ between
/// them (BACKLOG-AA93).
enum DeviceClass {
  mobile,
  tv,
  desktop;

  /// What this install is: Android TV, a Windows or Linux desktop, or a phone
  /// or tablet.
  static DeviceClass current() {
    if (PlatformDetector.isTV()) return DeviceClass.tv;
    if (PlatformDetector.isDesktopOS()) return DeviceClass.desktop;
    return DeviceClass.mobile;
  }
}

/// BACKLOG-AA93 (Feature 65): whether downloading to this device is offered at
/// all. On unless switched off, per profile: the person can change it in
/// Settings, and the jf-scrunchee plugin can set it for each kind of device
/// (phone or tablet, TV, desktop), for everyone or per person.
///
/// Off hides the Downloads menu item (except while offline, so files already
/// on the device can still be played), every download button and menu entry,
/// and the Downloads settings, and stops background sync rules. Nothing already
/// downloaded is deleted.
abstract final class DownloadsAvailability {
  static BoolPref prefFor(String? profileId) =>
      profileId == null ? SettingsService.downloadsEnabled : SettingsService.downloadsEnabledForProfile(profileId);

  /// The active profile's setting (on while settings are not yet available).
  static bool get enabled {
    final settings = SettingsService.instanceOrNull;
    if (settings == null) return true;
    return settings.read(prefFor(TrackerSettings.activeProfileId));
  }

  /// Whether the Downloads tab shows in navigation: when downloads are on, or
  /// while offline (to reach what is already downloaded).
  static bool showInNavigation({required bool isOffline, String? profileId}) {
    final settings = SettingsService.instanceOrNull;
    final on = settings == null ? true : settings.read(prefFor(profileId ?? TrackerSettings.activeProfileId));
    return on || isOffline;
  }
}
