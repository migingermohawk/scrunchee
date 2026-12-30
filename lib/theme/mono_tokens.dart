import 'dart:ui';
import 'package:flutter/material.dart';

MonoTokens tokens(BuildContext context) => Theme.of(context).extension<MonoTokens>()!;

@immutable
class MonoTokens extends ThemeExtension<MonoTokens> {
  /// Effectively-stadium radius for pill shapes; the renderer proportionally
  /// clamps oversized RRect radii (same trick as FocusableButton).
  static const double radiusFull = 100;

  final double radiusSm;
  final double radiusMd;

  /// Outer corners of M3E grouped-list cards and connected button groups.
  final double radiusLg;

  /// Inner corners between adjacent items of an M3E group.
  final double radiusXs;

  /// Gap between adjacent items of an M3E group.
  final double groupGap;

  final double space;
  final Duration fast;
  final Duration normal;
  final Duration slow;

  /// M3E shape-morph duration (segment square→pill and friends).
  final Duration expressive;
  final Color bg;
  final Color surface;
  final Color outline;
  final Color text;
  final Color textMuted;
  final InteractiveInkFeatureFactory? splashFactory;

  /// The active ThemePreset's accent color (buttons/selection/focus/progress).
  /// Equal to [text] for the default `mono` preset — i.e. no visible accent.
  final Color accent;

  /// True only for the Apple TV preset. Surfaces that check this should wrap
  /// themselves in a `BackdropFilter` blur instead of a flat [surface] fill.
  final bool frostedGlass;

  // BACKLOG-C11 (Feature 31 "UI Update") — per-preset poster/card and
  // sidebar/nav visual identity. Kept as small, additive fields rather than
  // a single "preset" enum reference here, so callers stay decoupled from
  // ThemePreset itself (same pattern [accent]/[frostedGlass] already use).

  /// Frost only: render a soft drop shadow on media cards at rest, and a
  /// stronger one on focus (a "lift" feel) — its accent-free identity means
  /// shape/shadow carries the whole differentiation on cards.
  final bool cardElevated;

  /// Added on top of [FocusTheme]'s base card focus-scale amount. Crimson
  /// only (a punchier "pop" on focus); 0 for every other preset.
  final double cardFocusScaleBoost;

  /// Sidebar nav row vertical padding — Crimson denser/tighter, Frost more
  /// spacious/airier, everything else matches today's unchanged default.
  final double navItemVerticalPadding;

  /// Sidebar nav row selected-label weight — Crimson bolder, Frost lighter
  /// (matching its light/outlined icon identity), everything else unchanged.
  final FontWeight navItemSelectedWeight;

  const MonoTokens({
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
    required this.radiusXs,
    required this.groupGap,
    required this.space,
    required this.fast,
    required this.normal,
    required this.slow,
    required this.expressive,
    required this.bg,
    required this.surface,
    required this.outline,
    required this.text,
    required this.textMuted,
    required this.splashFactory,
    required this.accent,
    this.frostedGlass = false,
    this.cardElevated = false,
    this.cardFocusScaleBoost = 0,
    this.navItemVerticalPadding = 12,
    this.navItemSelectedWeight = FontWeight.w600,
  });

  @override
  MonoTokens copyWith({
    double? radiusSm,
    double? radiusMd,
    double? radiusLg,
    double? radiusXs,
    double? groupGap,
    double? space,
    Duration? fast,
    Duration? normal,
    Duration? slow,
    Duration? expressive,
    Color? bg,
    Color? surface,
    Color? outline,
    Color? text,
    Color? textMuted,
    InteractiveInkFeatureFactory? splashFactory,
    Color? accent,
    bool? frostedGlass,
    bool? cardElevated,
    double? cardFocusScaleBoost,
    double? navItemVerticalPadding,
    FontWeight? navItemSelectedWeight,
  }) => MonoTokens(
    radiusSm: radiusSm ?? this.radiusSm,
    radiusMd: radiusMd ?? this.radiusMd,
    radiusLg: radiusLg ?? this.radiusLg,
    radiusXs: radiusXs ?? this.radiusXs,
    groupGap: groupGap ?? this.groupGap,
    space: space ?? this.space,
    fast: fast ?? this.fast,
    normal: normal ?? this.normal,
    slow: slow ?? this.slow,
    expressive: expressive ?? this.expressive,
    bg: bg ?? this.bg,
    surface: surface ?? this.surface,
    outline: outline ?? this.outline,
    text: text ?? this.text,
    textMuted: textMuted ?? this.textMuted,
    splashFactory: splashFactory ?? this.splashFactory,
    accent: accent ?? this.accent,
    frostedGlass: frostedGlass ?? this.frostedGlass,
    cardElevated: cardElevated ?? this.cardElevated,
    cardFocusScaleBoost: cardFocusScaleBoost ?? this.cardFocusScaleBoost,
    navItemVerticalPadding: navItemVerticalPadding ?? this.navItemVerticalPadding,
    navItemSelectedWeight: navItemSelectedWeight ?? this.navItemSelectedWeight,
  );

  @override
  ThemeExtension<MonoTokens> lerp(covariant MonoTokens? other, double t) {
    if (other == null) return this;
    Color lerpC(Color a, Color b) => Color.lerp(a, b, t)!;
    Duration lerpD(Duration a, Duration b) =>
        Duration(milliseconds: lerpDouble(a.inMilliseconds.toDouble(), b.inMilliseconds.toDouble(), t)!.round());
    return MonoTokens(
      radiusSm: lerpDouble(radiusSm, other.radiusSm, t)!,
      radiusMd: lerpDouble(radiusMd, other.radiusMd, t)!,
      radiusLg: lerpDouble(radiusLg, other.radiusLg, t)!,
      radiusXs: lerpDouble(radiusXs, other.radiusXs, t)!,
      groupGap: lerpDouble(groupGap, other.groupGap, t)!,
      space: lerpDouble(space, other.space, t)!,
      fast: lerpD(fast, other.fast),
      normal: lerpD(normal, other.normal),
      slow: lerpD(slow, other.slow),
      expressive: lerpD(expressive, other.expressive),
      bg: lerpC(bg, other.bg),
      surface: lerpC(surface, other.surface),
      outline: lerpC(outline, other.outline),
      text: lerpC(text, other.text),
      textMuted: lerpC(textMuted, other.textMuted),
      splashFactory: other.splashFactory,
      accent: lerpC(accent, other.accent),
      frostedGlass: other.frostedGlass,
      cardElevated: other.cardElevated,
      cardFocusScaleBoost: lerpDouble(cardFocusScaleBoost, other.cardFocusScaleBoost, t)!,
      navItemVerticalPadding: lerpDouble(navItemVerticalPadding, other.navItemVerticalPadding, t)!,
      navItemSelectedWeight: other.navItemSelectedWeight,
    );
  }
}
