/// Material "depth" style — shadow/blur/focus-pop intensity — layered on top
/// of [ThemePreset]'s accent color, independent of which preset is active
/// (BACKLOG-C15). `auto` (the default) keeps whatever depth the active
/// preset already bakes in today (Frost stays elevated+glass, everything
/// else stays flat), so no existing preset's look changes until a user
/// explicitly picks an override here.
enum DepthStyle { auto, flat, elevated, glass }
