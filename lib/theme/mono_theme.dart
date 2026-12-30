import 'package:flutter/material.dart';
import '../focus/focus_ring.dart';
import 'depth_style.dart';
import 'gapped_track_shape.dart';
import 'mono_tokens.dart';
import 'theme_preset.dart';

/// Per-preset accent color (buttons/selection/focus/progress/app bar/sidebar
/// highlight) and a tinted background/surface pair replacing the neutral
/// default — every non-`mono` preset now tints the backdrop, not just a
/// couple of highlighted elements (C11 fast-follow: the initial accent-only
/// version tested too subtle on a real device). `mono` is the unchanged
/// original look.
({Color? bg, Color? surface, Color accent}) _presetOverrides(ThemePreset preset, bool isDark, Color neutralText) {
  switch (preset) {
    case ThemePreset.mono:
      return (bg: null, surface: null, accent: neutralText);
    case ThemePreset.frost:
      // Cool blue-grey tint (vs. Mono's neutral grey) plus a subtle system-blue
      // accent — its main identity is still the frosted-glass material, but it
      // needed to read as distinct on its own too, especially on TV where the
      // blur surface (bottom sheets) isn't prominent.
      return isDark
          ? (bg: const Color(0xFF0B0F14), surface: const Color(0xFF141A21), accent: const Color(0xFF0A84FF))
          : (bg: const Color(0xFFF4F7FB), surface: const Color(0xFFFFFFFF), accent: const Color(0xFF007AFF));
    case ThemePreset.plum:
      return isDark
          ? (bg: const Color(0xFF150D14), surface: const Color(0xFF20141C), accent: const Color(0xFFAE6B94))
          : (bg: const Color(0xFFF9F2F6), surface: const Color(0xFFFFFFFF), accent: const Color(0xFF7D3C5C));
    case ThemePreset.crimson:
      return isDark
          ? (bg: const Color(0xFF0A0A0A), surface: const Color(0xFF1A1010), accent: const Color(0xFFE50914))
          : (bg: const Color(0xFFFFFFFF), surface: const Color(0xFFFAFAFA), accent: const Color(0xFFE50914));
    case ThemePreset.amber:
      // Warm dark grey/brown (vs. Mono's cool neutral grey), matching Plex's
      // real app backdrop, plus the muted gold accent.
      return isDark
          ? (bg: const Color(0xFF17130E), surface: const Color(0xFF221D16), accent: const Color(0xFF9C7C3D))
          : (bg: const Color(0xFFFAF7F2), surface: const Color(0xFFFFFFFF), accent: const Color(0xFF7A5F2E));
  }
}

/// Per-preset poster/card and sidebar/nav visual identity (Feature 31 "UI
/// Update", BACKLOG-C11 fast-follow) — deliberately not touching the shared
/// `FocusableWrapper`/`FocusTheme` primitives those reuse app-wide (buttons,
/// settings tiles, etc.); every field here only ever reaches `media_card.dart`/
/// `discovery_media_card.dart`/`side_navigation_rail.dart` directly.
({
  double radiusSm,
  bool cardElevated,
  double cardFocusScaleBoost,
  double navItemVerticalPadding,
  FontWeight navItemSelectedWeight,
})
_presetUiTokens(ThemePreset preset) {
  const defaultRadius = 8.0;
  const defaultNavPadding = 12.0;
  const defaultNavWeight = FontWeight.w600;
  return switch (preset) {
    ThemePreset.mono => (
      radiusSm: defaultRadius,
      cardElevated: false,
      cardFocusScaleBoost: 0,
      navItemVerticalPadding: defaultNavPadding,
      navItemSelectedWeight: defaultNavWeight,
    ),
    // Sharper/flatter cards, denser/bolder nav rows, a punchier focus pop —
    // accent border/tint alone (already free via colorScheme.primary)
    // wasn't distinct enough on its own.
    ThemePreset.crimson => (
      radiusSm: 4,
      cardElevated: false,
      cardFocusScaleBoost: 0.015,
      navItemVerticalPadding: 8,
      navItemSelectedWeight: FontWeight.w700,
    ),
    // Rounder, softer cards with a real "lift" shadow on focus, more
    // spacious/airier nav rows with a lighter label — no accent colour
    // (per C7), so shape/shadow/spacing carries the whole identity here.
    ThemePreset.frost => (
      radiusSm: 14,
      cardElevated: true,
      cardFocusScaleBoost: 0,
      navItemVerticalPadding: 16,
      navItemSelectedWeight: FontWeight.w500,
    ),
    // No real-world app to anchor this against — deliberately no card/nav
    // overrides beyond today's default. Its distinguishing "own touch" is
    // already covered by its accent color (a real plum purple vs. Mono's
    // neutral grey) already flowing into every accent-colored focus border
    // and glow (FocusableMediaCard's useFocusGlow is unconditional and
    // already colors itself from colorScheme.primary) — confirmed while
    // implementing that a separate glow flag would have been redundant.
    ThemePreset.plum => (
      radiusSm: defaultRadius,
      cardElevated: false,
      cardFocusScaleBoost: 0,
      navItemVerticalPadding: defaultNavPadding,
      navItemSelectedWeight: defaultNavWeight,
    ),
    // Already fairly plain in the real app; the existing gold focus border
    // is doing the identifying work on its own.
    ThemePreset.amber => (
      radiusSm: defaultRadius,
      cardElevated: false,
      cardFocusScaleBoost: 0,
      navItemVerticalPadding: defaultNavPadding,
      navItemSelectedWeight: defaultNavWeight,
    ),
  };
}

/// BACKLOG-C15: resolves the material-depth fields (card shadow, frosted
/// blur, extra focus-scale pop) from the user's [DepthStyle] choice instead
/// of the preset alone. `auto` (the default) reproduces exactly what
/// [_presetUiTokens]/the frost-only glass check already gave every existing
/// user, so no preset's look changes unless this is explicitly overridden.
/// Deliberately leaves shape/spacing/typography fields (`radiusSm`,
/// `navItemVerticalPadding`, `navItemSelectedWeight`) alone — those are each
/// preset's own visual identity, not part of the depth axis.
({bool cardElevated, bool frostedGlass, double cardFocusScaleBoost}) _resolveDepth(
  DepthStyle depthStyle, {
  required bool presetElevated,
  required bool presetGlass,
  required double presetScaleBoost,
}) {
  switch (depthStyle) {
    case DepthStyle.auto:
      return (cardElevated: presetElevated, frostedGlass: presetGlass, cardFocusScaleBoost: presetScaleBoost);
    case DepthStyle.flat:
      return (cardElevated: false, frostedGlass: false, cardFocusScaleBoost: 0);
    case DepthStyle.elevated:
      return (cardElevated: true, frostedGlass: false, cardFocusScaleBoost: presetScaleBoost);
    case DepthStyle.glass:
      return (cardElevated: true, frostedGlass: true, cardFocusScaleBoost: presetScaleBoost);
  }
}

ThemeData monoTheme({
  required bool dark,
  bool oled = false,
  ThemePreset preset = ThemePreset.mono,
  DepthStyle depthStyle = DepthStyle.auto,
}) {
  // neutral greys tuned for crisp contrast
  final ({Color bg, Color surface, Color outline, Color text, Color textMuted}) c;
  if (oled) {
    c = (
      bg: const Color(0xFF000000), // Pure black for OLED
      surface: const Color(0xFF0A0A0A), // Very dark gray
      outline: const Color(0x1FFFFFFF),
      text: const Color(0xFFEDEDED),
      textMuted: const Color(0x99EDEDED),
    );
  } else if (dark) {
    c = (
      bg: const Color(0xFF0E0F12),
      surface: const Color(0xFF15171C),
      outline: const Color(0x1FFFFFFF),
      text: const Color(0xFFEDEDED),
      textMuted: const Color(0x99EDEDED),
    );
  } else {
    c = (
      bg: const Color(0xFFF7F7F8),
      surface: const Color(0xFFFFFFFF),
      outline: const Color(0x19000000),
      text: const Color(0xFF111111),
      textMuted: const Color(0x99111111),
    );
  }

  final isDark = dark || oled;
  final overrides = _presetOverrides(preset, isDark, c.text);
  final bg = overrides.bg ?? c.bg;
  final surface = overrides.surface ?? c.surface;
  final accent = overrides.accent;
  final uiTokens = _presetUiTokens(preset);
  final resolvedDepth = _resolveDepth(
    depthStyle,
    presetElevated: uiTokens.cardElevated,
    presetGlass: preset == ThemePreset.frost,
    presetScaleBoost: uiTokens.cardFocusScaleBoost,
  );
  final frostedGlass = resolvedDepth.frostedGlass;
  final clickableCursor = WidgetStateProperty.resolveWith<MouseCursor>(
    (states) => states.contains(WidgetState.disabled) ? MouseCursor.defer : SystemMouseCursors.click,
  );

  // For the default `mono`/`frost` presets, accent == c.text, so this
  // reduces to the original isDark-based contrast exactly. For a real
  // accent color (plum/red/gold), luminance-based contrast is what's
  // actually correct — those colors' readable-foreground choice doesn't
  // depend on the overall theme brightness.
  final onAccent = accent.computeLuminance() > 0.5 ? Colors.black : Colors.white;

  // Feature 75: Flutter's own buttons show the shared accent ring (with its gap) when the
  // keyboard or remote is on them, instead of Material's focus tint.
  final focusRingShape = WidgetStateProperty.resolveWith<OutlinedBorder>(
    (states) =>
        states.contains(WidgetState.focused) ? FocusRingStadiumBorder(ringColor: accent) : const StadiumBorder(),
  );
  final noFocusOverlay = WidgetStateProperty.resolveWith<Color?>(
    (states) => states.contains(WidgetState.focused) ? Colors.transparent : null,
  );
  final buttonStyle = ButtonStyle(
    mouseCursor: clickableCursor,
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18, vertical: 14)),
    elevation: const WidgetStatePropertyAll(0),
    backgroundColor: WidgetStatePropertyAll(accent),
    foregroundColor: WidgetStatePropertyAll(onAccent),
    shape: focusRingShape,
    overlayColor: noFocusOverlay,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: isDark ? Brightness.dark : Brightness.light,
    colorScheme: ColorScheme(
      brightness: isDark ? Brightness.dark : Brightness.light,
      primary: accent,
      onPrimary: onAccent,
      secondary: accent,
      onSecondary: onAccent,
      surface: surface,
      onSurface: c.text,
      error: const Color(0xFFB00020),
      onError: Colors.white,
      tertiary: accent,
      onTertiary: onAccent,
      primaryContainer: surface,
      onPrimaryContainer: c.text,
      secondaryContainer: surface,
      onSecondaryContainer: c.text,
      surfaceContainerHighest: surface,
      surfaceContainerLow: bg,
      surfaceDim: bg,
      surfaceBright: surface,
      outline: c.outline,
      shadow: Colors.transparent,
      scrim: Colors.black,
      inverseSurface: c.text,
      onInverseSurface: bg,
      inversePrimary: bg,
    ),
    // remove "Material feel"
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    // Explicit mono-derived tile highlights: ListTile's native focus/hover
    // fill is the dpad focus visual inside M3E grouped-list cards.
    focusColor: c.text.withValues(alpha: 0.12),
    hoverColor: c.text.withValues(alpha: 0.05),
    dividerColor: c.outline,
    scaffoldBackgroundColor: bg,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      foregroundColor: c.text,
      titleTextStyle: TextStyle(color: c.text, fontSize: 18, fontWeight: .w700, letterSpacing: -0.2),
    ),
    textTheme: Typography.englishLike2021
        .apply(bodyColor: c.text, displayColor: c.text)
        .copyWith(
          displayLarge: const TextStyle(fontWeight: .w700, letterSpacing: -0.5),
          titleMedium: const TextStyle(fontWeight: .w600),
          bodyMedium: TextStyle(color: c.text),
          bodySmall: TextStyle(color: c.textMuted),
        ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      margin: .zero,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
    ),
    inputDecorationTheme: _inputDecorationTheme(c.text, c.textMuted),
    elevatedButtonTheme: ElevatedButtonThemeData(style: buttonStyle),
    filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(mouseCursor: clickableCursor, shape: focusRingShape, overlayColor: noFocusOverlay),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(mouseCursor: clickableCursor, shape: focusRingShape, overlayColor: noFocusOverlay),
    ),
    // Feature 75 round 4: a focused icon button (e.g. the default app-bar back arrow) is filled
    // with the accent colour, like the title page buttons and the sidebar, not Material's grey
    // focus circle.
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        mouseCursor: clickableCursor,
        overlayColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused) ? Colors.transparent : null,
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused) ? accent : null,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused) ? onAccent : null,
        ),
      ),
    ),
    sliderTheme: SliderThemeData(
      // The mono scheme maps surfaceContainerHighest (the M3 default inactive
      // track) to the same color as surface cards, which makes the inactive
      // track invisible inside grouped-list items.
      inactiveTrackColor: c.text.withValues(alpha: 0.12),
      trackHeight: 16,
      trackGap: 6,
      thumbSize: const WidgetStatePropertyAll(Size(4, 20)),
      thumbShape: const HandleThumbShape(),
      trackShape: const GappedTrackShape(),
      tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 2),
      // ignore: deprecated_member_use — opting into the 2024 slider appearance until the default flips
      year2023: false,
    ),
    dividerTheme: DividerThemeData(space: 0, thickness: 1, color: c.outline),
    listTileTheme: ListTileThemeData(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      iconColor: c.text,
      textColor: c.text,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: bg,
      elevation: 0,
      indicatorColor: Colors.transparent,
      labelTextStyle: WidgetStatePropertyAll(TextStyle(color: c.textMuted, fontSize: 11)),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final active = states.contains(WidgetState.selected);
        return IconThemeData(opacity: active ? 1 : 0.6, size: 22, color: c.text);
      }),
    ),
    // Floating snackbars auto-offset above the Scaffold's bottom NavigationBar,
    // so they don't cover it on mobile. Background color tracks the theme to
    // avoid jarring brightness on HDR playback / dark mode.
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: surface,
      contentTextStyle: TextStyle(color: c.text),
      actionTextColor: c.text,
      elevation: 6,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
      insetPadding: const EdgeInsets.all(16),
    ),
  );

  return base.copyWith(
    extensions: [
      MonoTokens(
        radiusSm: uiTokens.radiusSm,
        radiusMd: 12,
        radiusLg: 20,
        radiusXs: 5,
        groupGap: 2,
        space: 12,
        fast: const Duration(milliseconds: 120),
        normal: const Duration(milliseconds: 200),
        slow: const Duration(milliseconds: 300),
        expressive: const Duration(milliseconds: 350),
        bg: bg,
        surface: surface,
        outline: c.outline,
        text: c.text,
        textMuted: c.textMuted,
        splashFactory: NoSplash.splashFactory,
        accent: accent,
        frostedGlass: frostedGlass,
        cardElevated: resolvedDepth.cardElevated,
        cardFocusScaleBoost: resolvedDepth.cardFocusScaleBoost,
        navItemVerticalPadding: uiTokens.navItemVerticalPadding,
        navItemSelectedWeight: uiTokens.navItemSelectedWeight,
      ),
    ],
  );
}

/// Brighter fill on focus so input focus is visible inside TV overscan.
InputDecorationTheme _inputDecorationTheme(Color text, Color textMuted) {
  final unfocusedFill = text.withValues(alpha: 0.08);
  final focusedFill = text.withValues(alpha: 0.18);
  const border = OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12)), borderSide: BorderSide.none);
  return InputDecorationTheme(
    filled: true,
    fillColor: WidgetStateColor.resolveWith(
      (states) => states.contains(WidgetState.focused) ? focusedFill : unfocusedFill,
    ),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: border,
    enabledBorder: border,
    focusedBorder: border,
    hintStyle: TextStyle(color: textMuted),
  );
}
