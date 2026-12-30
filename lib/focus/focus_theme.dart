import 'package:flutter/material.dart';
import '../services/device_performance.dart';
import '../services/settings_service.dart';
import '../theme/mono_tokens.dart';
import '../utils/platform_detector.dart';
import 'focus_pop_out_size.dart';
import 'focus_ring.dart';

class FocusTheme {
  FocusTheme._();

  static const double focusScale = 1.02;
  static const double fullCardFocusScale = 1.03;
  static const double focusBorderWidth = 2.5;

  /// Space between an item and its focus ring (Feature 75). Was 3 (the page showed through); the
  /// ring now sits flush on every item's edge (TV feedback, 2026-11-07).
  static const double focusRingGap = 0;

  /// How far the focus ring reaches outside the item: its gap plus its width. Layouts that put
  /// text right under a focusable item leave this much room so the ring never covers it.
  static const double ringExtent = focusRingGap + focusBorderWidth;
  static const double defaultBorderRadius = 8.0;
  // Feature 75 (user, 2026-11-03: "the glow is ridiculously harsh"): now a soft halo behind the
  // gapped accent ring rather than a bloom. Was 20/40 blur, 4 spread, 60%/40% strength.
  static const double focusGlowInnerBlurRadius = 12;
  static const double focusGlowOuterBlurRadius = 24;
  static const double focusGlowSpreadRadius = 0;

  /// Whether posters and row cards grow on focus (the Focus pop-out setting).
  static bool get popOutEnabled =>
      SettingsService.instanceOrNull?.read(SettingsService.focusPopOut) ?? SettingsService.focusPopOut.defaultValue;

  /// How much they grow (Small, Medium, Large). Phones always use Small: they only show focus with
  /// a keyboard or mouse, and their rows have no room for more.
  static FocusPopOutSize get popOutSize {
    if (!PlatformDetector.isTV() && !PlatformDetector.isDesktopOS()) return FocusPopOutSize.small;
    return SettingsService.instanceOrNull?.read(SettingsService.focusPopOutSize) ??
        SettingsService.focusPopOutSize.defaultValue!;
  }

  /// What Medium and Large add to a card's own focus scale (Small adds nothing, so a card's own
  /// scale, such as Crimson's stronger pop, still shows on top).
  static double _sizeBoost(FocusPopOutSize size) => switch (size) {
    FocusPopOutSize.small => 0,
    FocusPopOutSize.medium => 0.04,
    FocusPopOutSize.large => 0.06,
  };

  /// A card's focus scale: [scale] grown by the chosen size with pop-out on, none with it off.
  static double cardScale(double scale) => popOutEnabled ? scale + _sizeBoost(popOutSize) : 1.0;

  /// The room a focused item of [extent] (its width or height) needs on each side beyond what
  /// Small needs, so Medium and Large neither run under the next card nor reach a title. Zero on
  /// Small and with pop-out off, so those layouts are unchanged.
  static double popOutRoom(double extent) => popOutEnabled ? extent * _sizeBoost(popOutSize) / 2 : 0;

  static Color getFocusBorderColor(BuildContext context) {
    return Theme.of(context).colorScheme.primary;
  }

  static Duration getAnimationDuration(BuildContext context) {
    // Reduced tier: snap focus transitions (scale/border/glow) instead of
    // animating — each animation frame re-rasterizes the focused card.
    if (DevicePerformance.isReduced) return Duration.zero;
    return Theme.of(context).extension<MonoTokens>()?.fast ?? const Duration(milliseconds: 150);
  }

  /// [radii] overrides [borderRadius] when per-corner radii are needed
  /// (M3E grouped cards: large outer / small inner corners).
  static Decoration focusDecoration(
    BuildContext context, {
    required bool isFocused,
    double borderRadius = defaultBorderRadius,
    BorderRadius? radii,
    double borderStrokeAlign = BorderSide.strokeAlignOutside,
    Color? color,
  }) {
    final focusColor = color ?? getFocusBorderColor(context);

    // Feature 75: focus is the gapped accent ring outside the card (no layout change either way);
    // it fades in and out with the focus animation.
    return FocusRingDecoration(
      color: focusColor,
      borderRadius: radii ?? BorderRadius.circular(borderRadius),
      visible: isFocused ? 1 : 0,
      // An inside stroke (list rows that touch, or sit in a clip) draws the ring just inside the
      // item instead of a gap outside it, which a clip would cut off (search results on TV).
      gap: borderStrokeAlign <= BorderSide.strokeAlignInside ? -(focusBorderWidth + 1) : focusRingGap,
    );
  }

  /// The focus glow as a list of [BoxShadow]s.
  ///
  /// Rendered by [FocusGlowOverlay] in the root overlay so the glow paints
  /// above sibling cards on all four sides (an in-tree background shadow is
  /// occluded by later-painted neighbours, which produced the one-sided halo).
  ///
  /// Alphas bumped from 0.34/0.2 (2026-09-19, real TV testing: the glow read
  /// as indistinguishable from "off" against the card's own already-visible
  /// border) — stronger and wider than the border alone so toggling the
  /// Focus Glow setting is actually visible, not just theoretically present.
  static List<BoxShadow> focusGlowShadows(Color color) {
    return [
      BoxShadow(
        color: color.withValues(alpha: 0.3),
        blurRadius: focusGlowInnerBlurRadius,
        spreadRadius: focusGlowSpreadRadius,
      ),
      BoxShadow(color: color.withValues(alpha: 0.15), blurRadius: focusGlowOuterBlurRadius),
    ];
  }

  /// How far the focus glow visibly reaches beyond the card edge. Used to size
  /// the overlay paint area so the blur is not clipped.
  static double get focusGlowExtent => focusGlowOuterBlurRadius * 2 + focusGlowSpreadRadius;

  /// Build focus decoration with background color instead of border.
  /// Useful for video controls where it should match the native hover style.
  /// [radii] overrides [borderRadius] when per-corner radii are needed.
  static Decoration focusBackgroundDecoration(
    BuildContext context, {
    required bool isFocused,
    double borderRadius = defaultBorderRadius,
    BorderRadius? radii,
  }) {
    // Feature 75: was a white wash behind the item; now the same accent ring as everything else,
    // so icon buttons in top bars and sheets read like the rest of the app.
    return focusDecoration(context, isFocused: isFocused, borderRadius: borderRadius, radii: radii);
  }
}
