import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/navigation/navigation_tabs.dart';
import 'package:scrunchee/services/downloads_availability.dart';
import 'package:scrunchee/services/settings_service.dart';

import '../test_helpers/prefs.dart';

/// BACKLOG-AA93 (Feature 65): downloading to a device can be switched off.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  bool hasDownloadsTab({bool offline = false, String? profileId}) => NavigationTab.getVisibleTabs(
    isOffline: offline,
    profileId: profileId,
  ).any((t) => t.id == NavigationTabId.downloads);

  test('on by default, with and without a profile', () {
    expect(DownloadsAvailability.enabled, isTrue);
    expect(hasDownloadsTab(), isTrue);
    expect(hasDownloadsTab(profileId: 'p1'), isTrue);
  });

  test('off hides the Downloads tab, but only while online', () async {
    await SettingsService.instance.write(DownloadsAvailability.prefFor('p1'), false);
    expect(hasDownloadsTab(profileId: 'p1'), isFalse);
    // Offline the tab stays so files already on the device can be played.
    expect(hasDownloadsTab(profileId: 'p1', offline: true), isTrue);
    // Another profile is unaffected.
    expect(hasDownloadsTab(profileId: 'p2'), isTrue);
  });

  test('showInNavigation follows the same rule', () async {
    await SettingsService.instance.write(DownloadsAvailability.prefFor('p1'), false);
    expect(DownloadsAvailability.showInNavigation(isOffline: false, profileId: 'p1'), isFalse);
    expect(DownloadsAvailability.showInNavigation(isOffline: true, profileId: 'p1'), isTrue);
  });

  test('the device class on the test host is one of the three', () {
    expect(DeviceClass.values, contains(DeviceClass.current()));
  });
}
