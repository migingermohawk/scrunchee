import 'dart:io' show Platform;
import 'package:flutter/material.dart';

import '../widgets/tv_clock.dart';
import 'platform_detector.dart';

/// InheritedWidget to indicate that a side navigation is present in the widget tree.
class SideNavigationScope extends InheritedWidget {
  const SideNavigationScope({super.key, required super.child});

  static bool isPresent(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<SideNavigationScope>() != null;
  }

  @override
  bool updateShouldNotify(SideNavigationScope oldWidget) => false;
}

/// Padding values for window/app-bar edges.
class DesktopWindowPadding {
  /// Left padding for the video player's top bar.
  static const double playerTopBarLeft = 0.0;

  /// Right padding for mobile devices to prevent actions from being too close to edge
  static const double mobileRight = 6.0;
}

/// Helper class for adjusting app bar widgets per platform.
///
/// The macOS traffic-light handling this used to carry was removed with the
/// rest of the macOS code (BACKLOG-AA43); the methods keep their shape so
/// callers don't change.
class DesktopAppBarHelper {
  /// Builds actions list with a little right padding on mobile.
  static List<Widget>? buildAdjustedActions(List<Widget>? actions) {
    if (!Platform.isAndroid) return actions;
    // On TV the clock ends the bar (as on Home).
    final spacer = PlatformDetector.isTV()
        ? const TvClock()
        : const SizedBox(width: DesktopWindowPadding.mobileRight);
    return actions != null ? [...actions, spacer] : [spacer];
  }

  static Widget? buildAdjustedLeading(Widget? leading, {bool includeGestureDetector = false, BuildContext? context}) =>
      leading;

  static Widget? buildAdjustedFlexibleSpace(Widget? flexibleSpace) => flexibleSpace;

  static double? calculateLeadingWidth(Widget? leading, {BuildContext? context}) => null;

  static Widget wrapWithGestureDetector(Widget child, {bool opaque = false}) => child;
}
