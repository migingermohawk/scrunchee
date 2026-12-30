import 'package:flutter/material.dart';

import 'tab_navigator.dart';

/// Tracks the currently mounted profile-scoped navigator and main
/// ScaffoldMessenger without making their GlobalKeys app-lifetime widgets.
///
/// The keys are created inside the profile session and registered here only so
/// app-global helpers (mouse back, background snackbars) can reach the active
/// profile surface. A profile switch unregisters the old keys before the new
/// session registers fresh ones.
class ProfileNavigationRegistry {
  GlobalKey<NavigatorState>? _navigatorKey;
  GlobalKey<ScaffoldMessengerState>? _mainScaffoldMessengerKey;

  /// Lets code outside MainScreen's own subtree (e.g. a detail screen's "up
  /// one level" action, after popping back to the profile shell) select a
  /// library without needing a BuildContext inside MainScreen — mirroring how
  /// CompanionRemoteReceiver's tab callbacks work, since MainScreenFocusScope
  /// itself is only reachable from within MainScreen's own subtree.
  void Function(String globalKey)? selectLibrary;

  /// Same need as [selectLibrary], for a detail screen's "Home" button: pop
  /// back to the profile shell alone leaves whichever tab was active before
  /// the push still active, rather than actually switching to the Home tab.
  void Function()? selectHomeTab;

  /// Feature 76: the current main tab's own page stack, set by MainScreen.
  TabNavigatorState? Function()? currentTabNavigator;

  NavigatorState? get navigator => _navigatorKey?.currentState;

  /// Closes every page: full-screen ones over the tabs and those open inside the current tab
  /// (Feature 76), back to the tab's own screen.
  void popToTabScreen() {
    navigator?.popUntil((route) => route.isFirst);
    currentTabNavigator?.call()?.popToFirst();
  }

  ScaffoldMessengerState? get mainScaffoldMessenger => _mainScaffoldMessengerKey?.currentState;

  void attachNavigator(GlobalKey<NavigatorState> key) {
    _navigatorKey = key;
  }

  void detachNavigator(GlobalKey<NavigatorState> key) {
    if (identical(_navigatorKey, key)) {
      _navigatorKey = null;
    }
  }

  void attachMainScaffoldMessenger(GlobalKey<ScaffoldMessengerState> key) {
    _mainScaffoldMessengerKey = key;
  }

  void detachMainScaffoldMessenger(GlobalKey<ScaffoldMessengerState> key) {
    if (identical(_mainScaffoldMessengerKey, key)) {
      _mainScaffoldMessengerKey = null;
    }
  }

  Future<bool> maybePopProfileRoute() async {
    final state = navigator;
    if (state == null) return false;
    // A full-screen page sits above the tabs, so it closes first; then a page inside the tab.
    final tabNavigator = currentTabNavigator?.call();
    if (!state.canPop() && tabNavigator != null && tabNavigator.hasPages) return tabNavigator.maybePop();
    return state.maybePop();
  }
}

final profileNavigationRegistry = ProfileNavigationRegistry();

class ProfileNavigationScope extends InheritedWidget {
  const ProfileNavigationScope({
    super.key,
    required this.navigatorKey,
    required this.routeObserver,
    required this.mainScaffoldMessengerKey,
    required super.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final RouteObserver<PageRoute<dynamic>> routeObserver;
  final GlobalKey<ScaffoldMessengerState> mainScaffoldMessengerKey;

  static ProfileNavigationScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ProfileNavigationScope>();
    if (scope == null) {
      throw StateError('ProfileNavigationScope is required for profile routes.');
    }
    return scope;
  }

  static ProfileNavigationScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<ProfileNavigationScope>();
  }

  @override
  bool updateShouldNotify(ProfileNavigationScope oldWidget) {
    return navigatorKey != oldWidget.navigatorKey ||
        routeObserver != oldWidget.routeObserver ||
        mainScaffoldMessengerKey != oldWidget.mainScaffoldMessengerKey;
  }
}
