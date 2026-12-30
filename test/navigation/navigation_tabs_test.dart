import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/navigation/navigation_tabs.dart';
import 'package:scrunchee/services/settings_service.dart';

import '../test_helpers/prefs.dart';

void main() {
  group('resolveMainNavTabOrder', () {
    test('empty input resolves to declaration order', () {
      expect(resolveMainNavTabOrder(const []), reorderableNavigationTabIds);
    });

    test('honours a full custom order', () {
      final custom = [
        NavigationTabId.search,
        NavigationTabId.libraries,
        NavigationTabId.downloads,
        NavigationTabId.discovery,
        NavigationTabId.social,
        NavigationTabId.liveTv,
      ];
      expect(resolveMainNavTabOrder(custom.map((t) => t.name).toList()), custom);
    });

    test('drops unknown/stale names, including Home and Settings', () {
      final result = resolveMainNavTabOrder(['search', 'not_a_real_tab', 'discover', 'settings', 'libraries']);
      expect(result.first, NavigationTabId.search);
      expect(result[1], NavigationTabId.libraries);
      expect(result, isNot(contains(NavigationTabId.discover)));
      expect(result, isNot(contains(NavigationTabId.settings)));
      expect(result.toSet(), reorderableNavigationTabIds.toSet());
    });

    test('appends a reorderable id missing from stored names at the end, in declaration order', () {
      final result = resolveMainNavTabOrder(['search']);
      expect(result.first, NavigationTabId.search);
      expect(result.sublist(1), reorderableNavigationTabIds.where((t) => t != NavigationTabId.search).toList());
    });

    test('ignores a duplicate name after its first occurrence', () {
      final result = resolveMainNavTabOrder(['search', 'search', 'libraries']);
      expect(result.where((t) => t == NavigationTabId.search).length, 1);
    });
  });

  group('NavigationTab.getVisibleTabs — custom order composes with visibility filtering', () {
    setUp(() async {
      resetSharedPreferencesForTest();
      await SettingsService.getInstance();
    });

    test('Home stays first and Settings stays last regardless of the stored order', () async {
      await SettingsService.instance.write(SettingsService.mainNavTabOrder, [
        NavigationTabId.search.name,
        NavigationTabId.downloads.name,
        NavigationTabId.libraries.name,
      ]);
      final tabs = NavigationTab.getVisibleTabs(isOffline: false, hasLiveTv: true, hasSeerr: true);
      expect(tabs.first.id, NavigationTabId.discover);
      expect(tabs.last.id, NavigationTabId.settings);
    });

    test('reorderable tabs follow the stored order between Home and Settings', () async {
      await SettingsService.instance.write(SettingsService.mainNavTabOrder, [
        NavigationTabId.search.name,
        NavigationTabId.libraries.name,
        NavigationTabId.downloads.name,
        NavigationTabId.discovery.name,
        NavigationTabId.liveTv.name,
      ]);
      final tabs = NavigationTab.getVisibleTabs(isOffline: false, hasLiveTv: true, hasSeerr: true);
      final middleIds = tabs.map((t) => t.id).toList().sublist(1, tabs.length - 1);
      expect(middleIds, [
        NavigationTabId.search,
        NavigationTabId.libraries,
        NavigationTabId.downloads,
        NavigationTabId.discovery,
        NavigationTabId.liveTv,
      ]);
    });

    test('a saved position survives a tab being hidden this session and reappearing', () async {
      await SettingsService.instance.write(SettingsService.mainNavTabOrder, [
        NavigationTabId.search.name,
        NavigationTabId.liveTv.name,
        NavigationTabId.libraries.name,
        NavigationTabId.discovery.name,
        NavigationTabId.downloads.name,
      ]);
      // Live TV hidden this call (hasLiveTv: false) - shouldn't disturb the
      // saved order once it's visible again below.
      final withoutLiveTv = NavigationTab.getVisibleTabs(isOffline: false, hasLiveTv: false, hasSeerr: true);
      expect(withoutLiveTv.any((t) => t.id == NavigationTabId.liveTv), isFalse);

      final withLiveTv = NavigationTab.getVisibleTabs(isOffline: false, hasLiveTv: true, hasSeerr: true);
      final middleIds = withLiveTv.map((t) => t.id).toList().sublist(1, withLiveTv.length - 1);
      expect(middleIds, [
        NavigationTabId.search,
        NavigationTabId.liveTv,
        NavigationTabId.libraries,
        NavigationTabId.discovery,
        NavigationTabId.downloads,
      ]);
    });

    test('profileId reads the per-profile order, independent of the global pref', () async {
      await SettingsService.instance.write(SettingsService.mainNavTabOrder, [
        NavigationTabId.search.name,
        NavigationTabId.libraries.name,
        NavigationTabId.downloads.name,
        NavigationTabId.discovery.name,
        NavigationTabId.liveTv.name,
      ]);
      await SettingsService.instance.write(SettingsService.mainNavTabOrderForProfile('profile-1'), [
        NavigationTabId.downloads.name,
        NavigationTabId.discovery.name,
        NavigationTabId.liveTv.name,
        NavigationTabId.search.name,
        NavigationTabId.libraries.name,
      ]);

      final globalTabs = NavigationTab.getVisibleTabs(isOffline: false, hasLiveTv: true, hasSeerr: true);
      final profileTabs = NavigationTab.getVisibleTabs(
        isOffline: false,
        hasLiveTv: true,
        hasSeerr: true,
        profileId: 'profile-1',
      );

      final globalMiddle = globalTabs.map((t) => t.id).toList().sublist(1, globalTabs.length - 1);
      final profileMiddle = profileTabs.map((t) => t.id).toList().sublist(1, profileTabs.length - 1);
      expect(globalMiddle, [
        NavigationTabId.search,
        NavigationTabId.libraries,
        NavigationTabId.downloads,
        NavigationTabId.discovery,
        NavigationTabId.liveTv,
      ]);
      expect(profileMiddle, [
        NavigationTabId.downloads,
        NavigationTabId.discovery,
        NavigationTabId.liveTv,
        NavigationTabId.search,
        NavigationTabId.libraries,
      ]);
    });
  });
  group('NavigationTab.resolveDefaultTab', () {
    test('offline prefers Downloads when available', () {
      expect(
        NavigationTab.resolveDefaultTab(isOffline: true, hasLiveTv: false, preferredStartup: null),
        NavigationTabId.downloads,
      );
    });

    test('offline ignores an online-only preferred section', () {
      expect(
        NavigationTab.resolveDefaultTab(isOffline: true, hasLiveTv: true, preferredStartup: NavigationTabId.liveTv),
        NavigationTabId.downloads,
      );
    });

    test('online honours the preferred section when it is visible', () {
      expect(
        NavigationTab.resolveDefaultTab(isOffline: false, hasLiveTv: true, preferredStartup: NavigationTabId.liveTv),
        NavigationTabId.liveTv,
      );
      expect(
        NavigationTab.resolveDefaultTab(isOffline: false, hasLiveTv: false, preferredStartup: NavigationTabId.search),
        NavigationTabId.search,
      );
    });

    test('online falls back to Home when preferred Live TV is unavailable', () {
      expect(
        NavigationTab.resolveDefaultTab(isOffline: false, hasLiveTv: false, preferredStartup: NavigationTabId.liveTv),
        NavigationTabId.discover,
      );
    });

    test('online defaults to Home when no preference is set', () {
      expect(
        NavigationTab.resolveDefaultTab(isOffline: false, hasLiveTv: true, preferredStartup: null),
        NavigationTabId.discover,
      );
    });

    test('online falls back to Home when preferred Discovery tab is unavailable (Seerr unconfigured)', () {
      expect(
        NavigationTab.resolveDefaultTab(
          isOffline: false,
          hasLiveTv: false,
          preferredStartup: NavigationTabId.discovery,
        ),
        NavigationTabId.discover,
      );
    });

    test('online honours the Discovery tab as preferred startup when hasSeerr is true', () {
      expect(
        NavigationTab.resolveDefaultTab(
          isOffline: false,
          hasLiveTv: false,
          hasSeerr: true,
          preferredStartup: NavigationTabId.discovery,
        ),
        NavigationTabId.discovery,
      );
    });
  });

  group('NavigationTab.getVisibleTabs — Discovery tab', () {
    test('discovery is hidden when hasSeerr is false', () {
      final tabs = NavigationTab.getVisibleTabs(isOffline: false);
      expect(tabs.any((t) => t.id == NavigationTabId.discovery), isFalse);
    });

    test('discovery appears when hasSeerr is true and online', () {
      final tabs = NavigationTab.getVisibleTabs(isOffline: false, hasSeerr: true);
      expect(tabs.any((t) => t.id == NavigationTabId.discovery), isTrue);
    });

    test('discovery stays hidden offline even when hasSeerr is true (it is online-only)', () {
      final tabs = NavigationTab.getVisibleTabs(isOffline: true, hasSeerr: true);
      expect(tabs.any((t) => t.id == NavigationTabId.discovery), isFalse);
    });
  });

  group('Social tab (Feature 55)', () {
    test('is hidden unless scrob is set up, and online only', () {
      expect(NavigationTab.getVisibleTabs(isOffline: false).any((t) => t.id == NavigationTabId.social), isFalse);
      expect(
        NavigationTab.getVisibleTabs(isOffline: false, hasSocial: true).any((t) => t.id == NavigationTabId.social),
        isTrue,
      );
      expect(
        NavigationTab.getVisibleTabs(isOffline: true, hasSocial: true).any((t) => t.id == NavigationTabId.social),
        isFalse,
      );
    });
  });
}
