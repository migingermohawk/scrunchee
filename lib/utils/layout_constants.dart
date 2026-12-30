import 'package:flutter/widgets.dart';

/// Layout and sizing constants used throughout the application
/// Screen width breakpoints for responsive design
class ScreenBreakpoints {
  static const double mobile = 600;

  static const double wideTablet = 900;

  static const double desktop = 1200;

  static const double largeDesktop = 1600;

  // Legacy alias for backward compatibility
  static const double tablet = mobile;

  static bool isMobile(double width) => width < mobile;

  static bool isTablet(double width) => width >= mobile && width < desktop;

  static bool isWideTablet(double width) => width >= wideTablet && width < desktop;

  static bool isDesktop(double width) => width >= desktop && width < largeDesktop;

  static bool isLargeDesktop(double width) => width >= largeDesktop;

  static bool isDesktopOrLarger(double width) => width >= desktop;

  static bool isWideTabletOrLarger(double width) => width >= wideTablet;
}

/// Animation and notification durations.
class AppDurations {
  static const Duration animFast = Duration(milliseconds: 200);
  static const Duration animMedium = Duration(milliseconds: 300);
  static const Duration animSlow = Duration(milliseconds: 500);
  static const Duration snackBarDefault = Duration(seconds: 3);
  static const Duration snackBarLong = Duration(seconds: 4);
}

class GridLayoutConstants {
  static const double posterAspectRatio = 2 / 3.3;

  static const double fullCardPosterAspectRatio = 2 / 3;

  static const double episodeThumbnailAspectRatio = 16 / 9;

  static const double episodeGridCellAspectRatio = 1.4;

  static const double crossAxisSpacing = 0;
  static const double mainAxisSpacing = 0;

  static double fullCardGridSpacingForScale(double scale) => (12 * scale).clamp(8, 18).toDouble();

  // BACKLOG-Y25 (2026-09-25, real device report): mobile/desktop grids have
  // always used 0 spacing here (cards read as a tight, deliberate grid at
  // those sizes) — but the same 0 read as "condensed and busy" on TV's much
  // larger screen/card size, compared against Plex's own Android TV app as
  // a reference (generous gaps between posters). TV-only; mobile/desktop
  // keep the existing 0 via [crossAxisSpacing] above.
  static double tvGridSpacingForScale(double scale) => (10 * scale).clamp(8.0, 16.0).toDouble();

  /// Standard grid padding
  static EdgeInsets get gridPadding => const EdgeInsets.only(left: 2, right: 2, bottom: 2);
}

class TvLayoutConstants {
  static const double horizontalInset = 72;
  static const double shelfHorizontalInset = 56;
  static const double shelfVerticalGap = 32;
  static const double heroContentMaxWidth = 760;
  // BACKLOG-Y24 follow-up (2026-09-25, real device report + Plex Android TV
  // app comparison): the hero logo/title reserved box was a separate,
  // sizeable chunk of the same vertical budget the rail+peek competes for
  // (up to 150/112px, on top of metadata + up to 3 description lines) —
  // user's own hypothesis, confirmed by inspection, for part of why the
  // peek/next-rail can end up with nothing left. Shrunk alongside the rail
  // header shrink (28->22) in the same pass; title font size itself
  // (`_titleFontSize`) is unchanged — `FittingTitleText` still has room to
  // render at its intended size in the smaller box.
  static const double heroLogoWidth = 420;
  static const double heroLogoHeight = 120;
  static const double compactHeroLogoWidth = 340;
  static const double compactHeroLogoHeight = 88;

  // BACKLOG-Y24 follow-up (2026-09-25, real device report): the spotlight
  // rail's bottom edge (Cast/Episodes/More Like This rows) sat flush with
  // `bottom: 0` — the literal screen edge — on every consumer
  // (media_detail_screen.dart, request_detail_screen.dart,
  // discover_screen.dart, library_recommended_tab.dart), so content there
  // (cast avatars, episode thumbnails, poster badges) had zero breathing
  // room from the physical bottom bezel. Not caught by Xvfb testing, which
  // has no bezel to visually crop against. A small reserved margin instead.
  static double railBottomSafeMargin(double scale) => (20 * scale).clamp(16.0, 28.0).toDouble();

  // BACKLOG-Y24 follow-up (2026-09-26, real device report): the gap between
  // the hero's description and the first rail (Home's `gapAfterContent`,
  // the Library detail screen's `_tvDetailForegroundRailGap`) and the gap
  // between one rail and the next (`HubRowList`'s own inter-hub `gap`) were
  // two separate, slightly different constants (18 vs 16) — explicit user
  // request to close both down AND make them the same single value, so the
  // description-to-rail gap and every rail-to-rail gap read as one
  // consistent rhythm rather than two similar-but-not-identical ones. One
  // shared source of truth for both call sites.
  //
  // Follow-up (2026-09-26, real device report): still read as too large —
  // explicit request to cut it down by "just under half." 12 -> 7 (a ~42%
  // reduction), clamp range halved to match.
  //
  // Follow-up 2 (same day): still too large — explicit request to halve it
  // again. 7 -> 3.5, clamp range halved to match.
  static double railGap(double scale) => (3.5 * scale).clamp(2.5, 5.0).toDouble();

  static double scaleForHeight(double height) => (height / 1080).clamp(0.85, 1.35).toDouble();

  static double scaleForSize(Size size) => scaleForHeight(size.height);

  static double scaleOf(BuildContext context) => scaleForSize(MediaQuery.sizeOf(context));
}
