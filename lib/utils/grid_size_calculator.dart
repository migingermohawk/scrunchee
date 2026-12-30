import 'package:flutter/material.dart';
import '../services/settings_service.dart' show LibraryDensity;
import 'layout_constants.dart';
import 'platform_detector.dart';

class GridSizeCalculator {
  static double _lerp(double min, double max, double t) => min + (max - min) * t;

  /// Matches `GenericHubRow`'s own `tvCardScale` — see [getMaxCrossAxisExtent]
  /// and [getMaxCrossAxisExtentWithPadding]'s own docs for why a TV grid
  /// needs this too now.
  static const double _tvGridScale = 0.625;

  /// Calculates the maximum cross-axis extent for grid items based on screen size and density.
  /// [density] is an int 1–5 (1 = most compact, 5 = most comfortable).
  static double getMaxCrossAxisExtent(BuildContext context, int density) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final f = LibraryDensity.factor(density);

    // BACKLOG-Y33 follow-up (2026-10-04, real-device report, Browse Movies
    // grid: "way way way too small, I want the smallest to be 8 cards in a
    // row compact to 4 in a row comfortable"): switched from the old
    // 120-220px-lerp-then-scale (which only loosely tracked an actual
    // column count) to the same direct target-column-count approach the
    // desktop/tablet/mobile branches below already use — 8 columns at
    // density 1 down to 4 at density 5.
    //
    // Follow-up, same day: "on density 1 and 2 the column count is 7 when
    // it should be 8 then 7" — this divided raw `screenWidth`, but the
    // grid's own real cross-axis extent (what `getColumnCount` actually
    // ceil()-divides by, at each real call site) is narrower than the full
    // screen by the TV sidebar's collapsed width (`SideNavigationRailState.
    // tvCollapsedWidth`, 48) — an offset this exact target-column formula
    // is sensitive to in a way the old loose lerp never was. Subtracting it
    // here keeps `extent` small enough that `getColumnCount`'s `.ceil()`
    // lands on the true target instead of one short at the tightest (8-7)
    // end.
    if (PlatformDetector.isTV()) {
      const tvSidebarCollapsedWidth = 48.0;
      final targetColumns = _lerp(8, 4, f);
      return (screenWidth - tvSidebarCollapsedWidth) / targetColumns;
    }
    if (ScreenBreakpoints.isDesktopOrLarger(screenWidth)) {
      // BACKLOG-E27, 2026-09-05: a single linear lerp across all 5 steps let
      // density 4 and density 5 (max/"Comfortable") land on the same integer
      // column count at common desktop widths - reported live at ~1200px
      // grid width, where both produced 5 columns ("position five shows
      // five in a row and its this that got me, should it not be four").
      // Verified via a full sweep of the column-count formula
      // (ceil(width/(extent+spacing))) across every real desktop width
      // (1200-4000px): a flat +30 bump applied ONLY at the max density
      // level removes every 4-vs-5 collision found, with zero new ones
      // introduced, while leaving density 1-4's own extents (and every
      // other density's relative spacing) completely unchanged.
      final extent = _lerp(140, 280, f);
      return density >= LibraryDensity.max ? extent + 30 : extent;
    }
    if (ScreenBreakpoints.isTablet(screenWidth)) return _lerp(120, 230, f);
    return _lerp(100, 200, f);
  }

  /// Calculates the max cross-axis extent accounting for outer padding.
  /// [density] is an int 1–5.
  static double getMaxCrossAxisExtentWithPadding(BuildContext context, int density, double horizontalPadding) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final availableWidth = screenWidth - horizontalPadding;
    final f = LibraryDensity.factor(density);

    // TV-specific sizing for 10ft viewing distance. See
    // [getMaxCrossAxisExtent]'s matching doc — same `_tvGridScale`
    // correction, so a hub's own "View All" grid (this method's only TV
    // caller, `hub_detail_screen.dart`) matches its own rail's card size
    // instead of rendering larger.
    if (PlatformDetector.isTV()) {
      final divisor = _lerp(12, 6, f);
      final maxItemWidth = _lerp(140, 240, f);
      return (availableWidth / divisor).clamp(0, maxItemWidth) * _tvGridScale;
    }

    if (ScreenBreakpoints.isWideTabletOrLarger(screenWidth)) {
      final divisor = _lerp(10, 5, f);
      final maxItemWidth = _lerp(140, 280, f);
      return (availableWidth / divisor).clamp(0, maxItemWidth);
    } else if (ScreenBreakpoints.isTablet(screenWidth)) {
      final targetItemCount = _lerp(6, 3, f);
      return availableWidth / targetItemCount;
    } else {
      final targetItemCount = _lerp(5, 2, f);
      return availableWidth / targetItemCount;
    }
  }

  /// Calculates the number of columns for a given available width.
  ///
  /// Matches Flutter's SliverGridDelegateWithMaxCrossAxisExtent exactly (see
  /// rendering/sliver_grid.dart), so this navigation column count equals the
  /// number of columns the grid actually renders. A mismatch makes dpad "down"
  /// (`index + columnCount`) land diagonally — see issue #1288. Note the spacing
  /// is added to the denominator only, not the numerator:
  /// `(crossAxisExtent / (maxCrossAxisExtent + crossAxisSpacing)).ceil()`
  ///
  /// [crossAxisExtent] should come from layout constraints (e.g.
  /// `SliverCrossAxisLayoutBuilder` or `LayoutBuilder`), not from `MediaQuery`,
  /// to account for sidebars or other elements that reduce the grid's actual
  /// width. Never use a plain `SliverLayoutBuilder` for this: its constraints
  /// include the scroll offset, so it rebuilds the whole grid every scroll tick.
  static int getColumnCount(
    double crossAxisExtent,
    double maxCrossAxisExtent, {
    double crossAxisSpacing = GridLayoutConstants.crossAxisSpacing,
  }) {
    return (crossAxisExtent / (maxCrossAxisExtent + crossAxisSpacing)).ceil().clamp(1, 100);
  }

  static double getCellWidthForColumnCount(
    double crossAxisExtent,
    int columnCount, {
    double crossAxisSpacing = GridLayoutConstants.crossAxisSpacing,
  }) {
    return (crossAxisExtent - (crossAxisSpacing * (columnCount - 1))) / columnCount;
  }

  /// Computes the actual cell width that a grid with [getMaxCrossAxisExtent] would produce
  /// for the given [availableWidth]. This matches SliverGridDelegateWithMaxCrossAxisExtent's
  /// internal calculation, so horizontal scroll lists can use the same width as grids.
  static double getCellWidth(double availableWidth, BuildContext context, int density) {
    final maxExtent = getMaxCrossAxisExtent(context, density);
    final columns = getColumnCount(availableWidth, maxExtent);
    return getCellWidthForColumnCount(availableWidth, columns);
  }

  static bool isFirstRow(int index, int columnCount) {
    return index < columnCount;
  }

  static bool isFirstColumn(int index, int columnCount) {
    return index % columnCount == 0;
  }
}
