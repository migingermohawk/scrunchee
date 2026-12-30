/// Color/material preset layered on top of the Mono theme's existing shapes,
/// motion, and brightness variants (Light/Dark/OLED). `mono` is the
/// unchanged, original neutral-only look.
enum ThemePreset { mono, plum, frost, crimson, amber }

/// Per-preset `AppIconDefaults` (Material Symbols fill/weight) — BACKLOG-C11.
/// `mono` matches the pre-existing app-wide default (fill=1, weight=700)
/// exactly, so nothing changes for users who haven't picked a preset.
({double fill, double weight}) iconDefaultsForPreset(ThemePreset preset) {
  switch (preset) {
    case ThemePreset.mono:
      return (fill: 1, weight: 700);
    case ThemePreset.plum:
      return (fill: 1, weight: 500);
    case ThemePreset.crimson:
      return (fill: 1, weight: 700);
    case ThemePreset.amber:
      return (fill: 0, weight: 400);
    case ThemePreset.frost:
      return (fill: 0, weight: 300);
  }
}
