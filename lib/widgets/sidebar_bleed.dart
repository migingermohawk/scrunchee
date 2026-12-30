import 'package:flutter/material.dart';

import '../navigation/main_screen_scope.dart';
import '../services/navigation_style.dart';
import '../services/settings_service.dart';
import '../utils/platform_detector.dart';
import 'settings_builder.dart';

/// BACKLOG-AA53: with Navigation Style "Faded" the desktop sidebar is clear,
/// but a page that starts to its right has nothing behind it, so Faded looked
/// the same as Solid. This lets a tab page with a hero image (Home, Discover
/// Movies/TV) extend under the sidebar the way TV's spotlight does: the page
/// is laid out [bleed] wider and shifted left by it, and its non-hero content
/// reads [SidebarBleedScope.of] to inset itself by the same amount so nothing
/// moves. A no-op everywhere else — TV, phone, Solid, or outside the tabs.
class SidebarBleed extends StatelessWidget {
  const SidebarBleed({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (PlatformDetector.isTV() || !PlatformDetector.shouldUseSideNavigation(context)) return child;
    return SettingValueBuilder<NavigationStyle>(
      pref: NavigationStyles.activePref,
      builder: (context, style, _) {
        if (style != NavigationStyle.faded) return child;
        // The content box's left edge is the sidebar's current width.
        final bleed = MainScreenFocusScope.foregroundLeftOf(context);
        if (bleed <= 0) return child;
        return LayoutBuilder(
          builder: (context, constraints) {
            if (!constraints.hasBoundedWidth) return child;
            final width = constraints.maxWidth + bleed;
            return OverflowBox(
              alignment: Alignment.centerRight,
              minWidth: width,
              maxWidth: width,
              child: SidebarBleedScope(bleed: bleed, child: child),
            );
          },
        );
      },
    );
  }
}

/// How far the page was extended under the sidebar by [SidebarBleed] (0 when
/// it wasn't) — the left inset for anything that must stay where it was.
class SidebarBleedScope extends InheritedWidget {
  const SidebarBleedScope({super.key, required this.bleed, required super.child});

  final double bleed;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SidebarBleedScope>()?.bleed ?? 0.0;

  @override
  bool updateShouldNotify(SidebarBleedScope oldWidget) => bleed != oldWidget.bleed;
}

/// Pads [child] on the left by however far the page was extended under the
/// sidebar — the inset for content that must stay where it was. (A widget,
/// not a function, so it reads the scope from inside the tree, below
/// [SidebarBleed], rather than from a State's own context above it.)
class SidebarBleedInset extends StatelessWidget {
  const SidebarBleedInset({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bleed = SidebarBleedScope.of(context);
    return bleed <= 0
        ? child
        : Padding(
            padding: EdgeInsets.only(left: bleed),
            child: child,
          );
  }
}

/// A soft left-edge darkening for the part of a hero image under the sidebar,
/// so the sidebar's icons stay readable over it. Place inside the hero's
/// `Stack`; draws nothing when the page isn't extended under the sidebar.
class SidebarBleedScrim extends StatelessWidget {
  const SidebarBleedScrim({super.key});

  @override
  Widget build(BuildContext context) {
    final bleed = SidebarBleedScope.of(context);
    if (bleed <= 0) return const SizedBox.shrink();
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return Positioned(
      left: 0,
      top: 0,
      bottom: 0,
      width: bleed + 120,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [bg.withValues(alpha: 0.85), bg.withValues(alpha: 0.0)],
            ),
          ),
        ),
      ),
    );
  }
}
