import 'package:flutter/material.dart';

import 'content_pages.dart';
import 'main_screen_scope.dart';

/// Feature 76 (BACKLOG-AB3): the page stack of one main tab (Home, a library, Discovery, Social,
/// Search, Settings…). Every tab has one, so a page opened from a tab with `Navigator.push(context,
/// …)` lands here and the sidebar or bottom bar stays. While Keep navigation on content pages is
/// off, [push] hands the page to the navigator above the tabs instead, so it covers the navigation
/// as it always did; nothing at the call sites changes either way.
///
/// Pages that are always full screen (the player, sign-in, profile switching, the editors) use
/// [pushFullScreen].
class TabNavigator extends Navigator {
  const TabNavigator({super.key, super.observers, required super.onGenerateRoute})
    // A tab's page may draw under the collapsed sidebar (Home's backdrop does), so the stack must
    // not clip it.
    : super(clipBehavior: Clip.none);

  @override
  NavigatorState createState() => TabNavigatorState();
}

class TabNavigatorState extends NavigatorState {
  /// The navigator above the tabs (the profile's), where full-screen pages go.
  NavigatorState get outer => context.findAncestorStateOfType<NavigatorState>()!;

  @override
  Future<T?> push<T extends Object?>(Route<T> route) {
    if (!ContentPagesInTab.enabled) return outer.push(route);
    return super.push(route);
  }

  /// Whether a page is open in this tab above its first page.
  bool get hasPages => canPop();

  /// Back to this tab's first page.
  void popToFirst() => popUntil((route) => route.isFirst);

  /// The page on top of this tab's stack.
  Route<dynamic>? get topRoute {
    Route<dynamic>? top;
    // Reads the top route without popping anything: the predicate stops at the first one.
    popUntil((route) {
      top = route;
      return true;
    });
    return top;
  }

  /// Puts focus back on the page on top (where it last was on that page), e.g. coming back from the
  /// sidebar; the tab's own screen underneath must not take it.
  void focusTopPage() {
    final route = topRoute;
    final pageContext = route is ModalRoute ? route.subtreeContext : null;
    if (pageContext != null) FocusScope.of(pageContext).requestFocus();
  }
}

/// The navigator for a page that always covers the navigation: the one above the tabs when
/// [context] is inside a tab, otherwise the nearest one.
NavigatorState fullScreenNavigator(BuildContext context) {
  final navigator = Navigator.of(context);
  return navigator is TabNavigatorState ? navigator.outer : navigator;
}

/// Opens [route] over the navigation whatever Keep navigation on content pages says (Feature 76):
/// the player, sign-in, profile switching, the editors.
Future<T?> pushFullScreen<T extends Object?>(BuildContext context, Route<T> route) =>
    fullScreenNavigator(context).push(route);

/// Whether [context]'s page sits inside a tab's stack, so the navigation is on screen beside it.
bool isInsideTab(BuildContext context) => Navigator.maybeOf(context) is TabNavigatorState;

/// The sidebar, for a row or button bar on a page opened inside a tab (Feature 76) that has no Left
/// of its own at its first item: Left from there goes to the sidebar, as from the start of a row on
/// Home. Null on a tab's own screen (it wires its rows itself) and on full-screen pages.
VoidCallback? sidebarFromTabPage(BuildContext context) {
  if (!isContentPageInTab(context)) return null;
  return MainScreenFocusScope.of(context, listen: false)?.focusSidebar;
}

/// Whether [context] is on a page opened inside a tab (not the tab's own screen), so the navigation
/// is beside it.
bool isContentPageInTab(BuildContext context) {
  final route = ModalRoute.of(context);
  return route != null && !route.isFirst && isInsideTab(context);
}

/// Whether [context]'s page is on top all the way up: its route is the current one in its tab and
/// nothing covers the tabs either (a full-screen page such as the player). `ModalRoute.isCurrent`
/// alone only answers for the tab's own stack.
bool isRouteOnTop(BuildContext context) {
  BuildContext? at = context;
  while (at != null) {
    final route = ModalRoute.of(at);
    if (route == null) return true;
    if (!route.isCurrent) return false;
    final navigator = route.navigator;
    if (navigator is! TabNavigatorState) return true;
    at = navigator.context;
  }
  return true;
}

/// Passes a tab navigator's pushes and pops on to the profile's [RouteObserver], so pages that
/// listen to it (`RouteAware`) still hear about routes inside a tab.
class RouteObserverRelay extends NavigatorObserver {
  RouteObserverRelay(this.target);

  final RouteObserver<PageRoute<dynamic>> target;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => target.didPush(route, previousRoute);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => target.didPop(route, previousRoute);
}

/// Tells the main screen when a tab's stack opens its first page or goes back to its first page,
/// which is what the main screen's own route hears when a full-screen page covers or uncovers it.
class TabStackObserver extends NavigatorObserver {
  TabStackObserver({required this.onCovered, required this.onUncovered});

  final VoidCallback onCovered;
  final VoidCallback onUncovered;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null && previousRoute.isFirst) onCovered();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null && previousRoute.isFirst) onUncovered();
  }
}
