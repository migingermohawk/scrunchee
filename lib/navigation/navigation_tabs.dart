import 'package:flutter/material.dart';
import 'package:scrunchee/widgets/app_icon.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../i18n/strings.g.dart';
import '../services/downloads_availability.dart';
import '../services/settings_service.dart';

/// Navigation tab identifiers
enum NavigationTabId { discover, discovery, social, libraries, liveTv, search, downloads, settings }

/// Nav tabs the user can freely reorder (BACKLOG-C14) — Home and Settings
/// stay fixed anchors (always first/last respectively), per the user's own
/// decision, so they're excluded from both this list and the reorder UI.
const reorderableNavigationTabIds = [
  NavigationTabId.libraries,
  NavigationTabId.liveTv,
  NavigationTabId.discovery,
  NavigationTabId.social,
  NavigationTabId.search,
  NavigationTabId.downloads,
];

/// Turns a stored list of `NavigationTabId.name` strings into a full order
/// over [reorderableNavigationTabIds]: unknown/stale names (including
/// `discover`/`settings`, which never belong here) are dropped, and any
/// reorderable id missing from [storedNames] (e.g. added to the app after
/// the order was saved) is appended at the end in declaration order — same
/// forward-compatibility shape as `resolveTabOrderList` (`library_tab_type.
/// dart`, BACKLOG-V1) one level up.
List<NavigationTabId> resolveMainNavTabOrder(List<String> storedNames) {
  final ordered = <NavigationTabId>[];
  for (final name in storedNames) {
    final id = reorderableNavigationTabIds.where((t) => t.name == name).firstOrNull;
    if (id != null && !ordered.contains(id)) ordered.add(id);
  }
  for (final id in reorderableNavigationTabIds) {
    if (!ordered.contains(id)) ordered.add(id);
  }
  return ordered;
}

/// Represents a navigation tab with its configuration
class NavigationTab {
  final NavigationTabId id;
  final bool onlineOnly;
  final IconData icon;
  final String Function() getLabel;

  const NavigationTab({required this.id, required this.onlineOnly, required this.icon, required this.getLabel});

  NavigationDestination toDestination() {
    return NavigationDestination(icon: AppIcon(icon, fill: 1), selectedIcon: AppIcon(icon, fill: 1), label: getLabel());
  }

  /// Get the index for a tab ID in the visible tabs list
  static int indexFor(
    NavigationTabId id, {
    required bool isOffline,
    bool hasLiveTv = false,
    bool hasSeerr = false,
    bool hasSocial = false,
    String? profileId,
  }) {
    final tabs = getVisibleTabs(
      isOffline: isOffline,
      hasLiveTv: hasLiveTv,
      hasSeerr: hasSeerr,
      hasSocial: hasSocial,
      profileId: profileId,
    );
    return tabs.indexWhere((tab) => tab.id == id);
  }

  /// Get tabs filtered by offline mode and feature availability, then
  /// reordered per the user's saved preference (BACKLOG-C14) — Home first,
  /// Settings last (fixed anchors), [reorderableNavigationTabIds] in between
  /// per `SettingsService.mainNavTabOrder`. The order pref is applied on top
  /// of this filtering, not instead of it, so a tab hidden this session
  /// (e.g. no Live TV this server) doesn't lose its saved position once it
  /// reappears — filtering runs first, then whatever's left is reordered.
  static List<NavigationTab> getVisibleTabs({
    required bool isOffline,
    bool hasLiveTv = false,
    bool hasSeerr = false,
    bool hasSocial = false,
    String? profileId,
  }) {
    final visible = allNavigationTabs.where((tab) {
      if (isOffline && tab.onlineOnly) return false;
      if (tab.id == NavigationTabId.liveTv && !hasLiveTv) return false;
      if (tab.id == NavigationTabId.discovery && !hasSeerr) return false;
      // Feature 55: Social is a scrob feature, shown only when scrob is set up.
      if (tab.id == NavigationTabId.social && !hasSocial) return false;
      // Feature 65: Downloads off for this device hides the tab (offline it
      // stays, so files already downloaded can be played).
      if (tab.id == NavigationTabId.downloads &&
          !DownloadsAvailability.showInNavigation(isOffline: isOffline, profileId: profileId)) {
        return false;
      }
      return true;
    }).toList();

    final orderPref = profileId == null
        ? SettingsService.mainNavTabOrder
        : SettingsService.mainNavTabOrderForProfile(profileId);
    final storedOrder = SettingsService.instanceOrNull?.read(orderPref) ?? const <String>[];
    final resolvedOrder = resolveMainNavTabOrder(storedOrder);

    final byId = {for (final tab in visible) tab.id: tab};
    final reordered = <NavigationTab>[];
    final home = byId.remove(NavigationTabId.discover);
    if (home != null) reordered.add(home);
    for (final id in resolvedOrder) {
      final tab = byId.remove(id);
      if (tab != null) reordered.add(tab);
    }
    final settingsTab = byId.remove(NavigationTabId.settings);
    // Defensive: every NavigationTabId is either discover, settings, or
    // reorderable, so byId should be empty here — appended before Settings
    // rather than silently dropped in case that ever stops being true.
    reordered.addAll(byId.values);
    if (settingsTab != null) reordered.add(settingsTab);

    return reordered;
  }

  /// Resolve which tab the app should open to on launch.
  ///
  /// Offline mode prefers Downloads when available. Online, honours the user's
  /// [preferredStartup] section when it is currently visible, otherwise falls
  /// back to the first visible tab (Home).
  static NavigationTabId resolveDefaultTab({
    required bool isOffline,
    required bool hasLiveTv,
    bool hasSeerr = false,
    bool hasSocial = false,
    required NavigationTabId? preferredStartup,
    String? profileId,
  }) {
    final tabs = getVisibleTabs(
      isOffline: isOffline,
      hasLiveTv: hasLiveTv,
      hasSeerr: hasSeerr,
      hasSocial: hasSocial,
      profileId: profileId,
    );
    if (isOffline && tabs.any((t) => t.id == NavigationTabId.downloads)) {
      return NavigationTabId.downloads;
    }
    if (preferredStartup != null && tabs.any((t) => t.id == preferredStartup)) {
      return preferredStartup;
    }
    return tabs.first.id;
  }
}

// Label getters (must be top-level for const constructor)
String _getHomeLabel() => t.common.home;
String _getDiscoveryLabel() => t.navigation.discovery;
String _getSocialLabel() => t.navigation.social;
String _getLibrariesLabel() => t.navigation.libraries;
String _getLiveTvLabel() => t.navigation.liveTv;
String _getSearchLabel() => t.common.search;
String _getDownloadsLabel() => t.navigation.downloads;
String _getSettingsLabel() => t.common.settings;

/// All navigation tabs in display order
const allNavigationTabs = [
  NavigationTab(id: NavigationTabId.discover, onlineOnly: true, icon: Symbols.home_rounded, getLabel: _getHomeLabel),
  NavigationTab(
    id: NavigationTabId.libraries,
    onlineOnly: true,
    icon: Symbols.video_library_rounded,
    getLabel: _getLibrariesLabel,
  ),
  NavigationTab(id: NavigationTabId.liveTv, onlineOnly: true, icon: Symbols.live_tv_rounded, getLabel: _getLiveTvLabel),
  NavigationTab(
    id: NavigationTabId.discovery,
    onlineOnly: true,
    icon: Symbols.explore_rounded,
    getLabel: _getDiscoveryLabel,
  ),
  NavigationTab(id: NavigationTabId.social, onlineOnly: true, icon: Symbols.group_rounded, getLabel: _getSocialLabel),
  NavigationTab(id: NavigationTabId.search, onlineOnly: true, icon: Symbols.search_rounded, getLabel: _getSearchLabel),
  NavigationTab(
    id: NavigationTabId.downloads,
    onlineOnly: false,
    icon: Symbols.download_rounded,
    getLabel: _getDownloadsLabel,
  ),
  NavigationTab(
    id: NavigationTabId.settings,
    onlineOnly: false,
    icon: Symbols.settings_rounded,
    getLabel: _getSettingsLabel,
  ),
];
