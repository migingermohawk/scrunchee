import 'package:flutter/material.dart';

import '../theme/mono_tokens.dart';
import 'focus_glow_overlay.dart';
import 'focus_theme.dart';

/// Exposes the focus state of an enclosing focus wrapper to a descendant
/// [CardFocusBorder] that draws the focus border itself.
///
/// Wrappers ([FocusableWrapper]/[FocusBuilders.buildFocusableCard]) insert this
/// instead of painting a border when `delegateFocusBorder` is set, so cards can
/// put the border on the exact rect the design highlights (the poster image,
/// not the card-plus-captions rect — issue #1278). Only the [CardFocusBorder]
/// element registers a dependency, so a focus flip rebuilds just that border
/// box: a stable `child:` card subtree (e.g. the TV rail's MediaCard) is not
/// rebuilt.
class CardFocusScope extends InheritedWidget {
  const CardFocusScope({super.key, required this.showFocus, this.scale = 1.0, this.glow = false, required super.child});

  /// Whether the enclosing wrapper currently shows focus visuals
  /// (focused while in keyboard/d-pad input mode).
  final bool showFocus;

  /// How much the bordered part grows while focused (the Focus pop-out size; 1 for none). The
  /// border's child grows, not the whole card, so a poster's title stays put (Feature 75).
  final double scale;

  /// Whether the wrapper wants a focus glow; drawn round the bordered part so it grows with it.
  final bool glow;

  /// Null when no delegating wrapper is above (touch mode skips the focus
  /// wrappers entirely) — [CardFocusBorder] then renders its child bare.
  static bool? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<CardFocusScope>()?.showFocus;

  static CardFocusScope? _of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<CardFocusScope>();

  @override
  bool updateShouldNotify(CardFocusScope oldWidget) =>
      showFocus != oldWidget.showFocus || scale != oldWidget.scale || glow != oldWidget.glow;
}

/// Draws the focus border around its child based on the enclosing
/// [CardFocusScope], letting the card decide which rect gets highlighted.
///
/// Defaults to an outside stroke so the border hugs the child exactly like the
/// full-bleed card treatment (the child's own corner radius nests inside it).
/// Decoration only — never affects layout. Renders the child unchanged when no
/// scope is present.
class CardFocusBorder extends StatelessWidget {
  const CardFocusBorder({
    super.key,
    this.borderRadius = FocusTheme.defaultBorderRadius,
    this.borderRadii,
    this.strokeAlign = BorderSide.strokeAlignOutside,
    this.glow = false,
    required this.child,
  });

  final double borderRadius;

  /// Per-corner radii; overrides [borderRadius] when set (M3E grouped cards).
  final BorderRadius? borderRadii;

  final double strokeAlign;

  /// Draw the focus glow around this child too, so it starts right at the ring. For items drawn
  /// smaller than their row slot (round pictures on TV), where a glow sized to the slot left a
  /// dark band between the ring and the glow (TV feedback, 2026-11-07).
  final bool glow;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = CardFocusScope._of(context);
    if (scope == null) return child;
    final showFocus = scope.showFocus;
    final duration = FocusTheme.getAnimationDuration(context);

    Widget bordered = AnimatedContainer(
      duration: duration,
      curve: Curves.easeOutCubic,
      foregroundDecoration: FocusTheme.focusDecoration(
        context,
        isFocused: showFocus,
        borderRadius: borderRadius,
        radii: borderRadii,
        borderStrokeAlign: strokeAlign,
      ),
      child: child,
    );
    if (glow || scope.glow) {
      bordered = FocusGlowOverlay(
        isFocused: showFocus,
        borderRadius: borderRadius,
        color: FocusTheme.getFocusBorderColor(context),
        blurred: Theme.of(context).extension<MonoTokens>()?.frostedGlass ?? false,
        child: bordered,
      );
    }
    if (scope.scale == 1.0) return bordered;
    return AnimatedScale(
      scale: showFocus ? scope.scale : 1.0,
      duration: duration,
      curve: Curves.easeOutCubic,
      child: bordered,
    );
  }
}
