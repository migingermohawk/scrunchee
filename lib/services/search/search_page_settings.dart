import 'dart:async';

import '../base_shared_preferences_service.dart';
import '../settings_service.dart';

/// AB30: what the Search page shows before anything is typed, per profile. Set
/// in Settings → Navigation, or by the Scrunchee Sync plugin.
class SearchPageSettings {
  SearchPageSettings._();

  static EnumPref<EmptySearchRows> rowsPref(String? profileId) =>
      profileId == null ? SettingsService.emptySearchRows : SettingsService.emptySearchRowsForProfile(profileId);

  static BoolPref recentPref(String? profileId) =>
      profileId == null ? SettingsService.keepRecentSearches : SettingsService.keepRecentSearchesForProfile(profileId);

  /// Recent searches were switched off: the saved ones go too.
  static Future<void> clearRecent(String? profileId) async {
    if (profileId == null) return;
    await SettingsService.instance.write(SettingsService.recentSearchesForProfile(profileId), const <String>[]);
  }
}
