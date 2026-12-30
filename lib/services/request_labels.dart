import '../i18n/strings.g.dart';
import 'base_shared_preferences_service.dart';
import 'settings_service.dart';
import 'trackers/tracker_settings.dart';

/// BACKLOG-AA90: the names on the request sheet's two buttons. By default a
/// plain "Request" and "Request in 4K"; a person can rename them in Settings,
/// and the jf-scrunchee plugin can set them for everyone or per person (for
/// example "Download" and "Stream"), which then overrides the local ones.
/// Nothing else about a request depends on the names.
class RequestLabels {
  RequestLabels._();

  static StringPref normalPrefFor(String? profileId) =>
      profileId == null ? SettingsService.requestLabel : SettingsService.requestLabelForProfile(profileId);

  static StringPref altPrefFor(String? profileId) =>
      profileId == null ? SettingsService.request4kLabel : SettingsService.request4kLabelForProfile(profileId);

  /// The active profile's name for the normal request button.
  static String normal() {
    final custom = _read(normalPrefFor(TrackerSettings.activeProfileId));
    return custom.isEmpty ? t.seerr.request : custom;
  }

  /// The active profile's name for the second (4K) request button.
  static String alternative() {
    final custom = _read(altPrefFor(TrackerSettings.activeProfileId));
    return custom.isEmpty ? t.seerr.request4kLabel : custom;
  }

  static String _read(StringPref pref) => SettingsService.instanceOrNull?.read(pref).trim() ?? '';
}
