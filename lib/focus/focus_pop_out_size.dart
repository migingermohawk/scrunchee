/// How much a focused poster or row card grows on TV and desktop (Feature 75, Settings → Look & feel
/// → Display → Focus pop-out, while the switch is on). The names are also the plugin's values.
/// Phones always use [small].
enum FocusPopOutSize {
  /// The original 2% (the default).
  small,

  /// 6%: the size a Linux comparison of 2%, 6% and 8% favoured (2026-11-04).
  medium,

  /// 8%.
  large,
}
