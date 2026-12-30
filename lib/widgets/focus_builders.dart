import 'package:flutter/material.dart';
import '../focus/focus_ring.dart';
import '../utils/platform_detector.dart';
import '../focus/card_focus_scope.dart';
import '../focus/focus_glow_overlay.dart';
import '../focus/focus_theme.dart';
import '../focus/hover_builder.dart';
import '../focus/input_mode_tracker.dart';
import 'clickable_cursor.dart';

/// Shared builders for focusable widgets to reduce code duplication.
///
/// These builders provide consistent focus decoration patterns across
/// different focusable widgets (chips, cards, etc.).
class FocusBuilders {
  /// Builds a chip-style focusable widget with background color changes.
  ///
  /// Used by FocusableTabChip and FocusableFilterChip.
  ///
  /// Parameters:
  /// - [context]: Build context for theming
  /// - [focusNode]: The focus node for this widget
  /// - [isFocused]: Whether this widget currently has focus
  /// - [onKeyEvent]: Callback for handling key events
  /// - [onTap]: Callback for tap/click events
  /// - [padding]: Padding inside the chip
  /// - [backgroundColor]: Background color for the chip
  /// - [borderRadius]: Border radius for the chip (defaults to 20)
  /// - [child]: The content to display inside the chip
  static Widget buildFocusableChip({
    required BuildContext context,
    required FocusNode focusNode,
    required KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent,
    required VoidCallback onTap,
    required EdgeInsetsGeometry padding,
    required Color backgroundColor,
    double borderRadius = 20,
    Color? focusRingColor,
    required Widget child,
  }) {
    final duration = FocusTheme.getAnimationDuration(context);

    return Focus(
      focusNode: focusNode,
      onKeyEvent: onKeyEvent,
      child: ClickableCursor(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            padding: padding,
            decoration: BoxDecoration(color: backgroundColor, borderRadius: BorderRadius.circular(borderRadius)),
            // The gapped accent ring for "focus is here", separate from the fill that means "selected".
            foregroundDecoration: FocusRingDecoration(
              color: focusRingColor ?? Colors.transparent,
              borderRadius: BorderRadius.circular(borderRadius),
              visible: focusRingColor == null ? 0 : 1,
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  /// Builds a card-style focusable widget with scale and border decoration.
  ///
  /// Used by FocusableMediaCard and _LockedHubItemWrapper.
  ///
  /// Parameters:
  /// - [context]: Build context for theming
  /// - [focusNode]: The focus node for this widget (optional for locked wrappers)
  /// - [isFocused]: Whether this widget currently has focus
  /// - [onKeyEvent]: Callback for handling key events (optional for locked wrappers)
  /// - [onTap]: Callback for tap/click events
  /// - [onLongPress]: Callback for long press events
  /// - [borderRadius]: Border radius for the focus decoration
  /// - [child]: The content to display inside the card
  static Widget buildFocusableCard({
    required BuildContext context,
    FocusNode? focusNode,
    required bool isFocused,
    KeyEventResult Function(FocusNode, KeyEvent)? onKeyEvent,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
    double borderRadius = FocusTheme.defaultBorderRadius,
    double focusScale = FocusTheme.focusScale,
    bool useFocusGlow = false,
    bool delegateFocusBorder = false,
    Size? glowSize,
    required Widget child,
  }) {
    // Desktop mouse: a hovered card shows the same border and scale as a
    // keyboard-focused one (grids already do, via FocusableWrapper). Only the
    // desktop OS pays for the per-card MouseRegion.
    if (PlatformDetector.isDesktopOS() && !PlatformDetector.isTV()) {
      return HoverBuilder(
        builder: (context, hovering) => _buildFocusableCardChrome(
          context: context,
          focusNode: focusNode,
          isFocused: isFocused,
          hovering: hovering,
          onKeyEvent: onKeyEvent,
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: borderRadius,
          focusScale: focusScale,
          useFocusGlow: useFocusGlow,
          delegateFocusBorder: delegateFocusBorder,
          glowSize: glowSize,
          child: child,
        ),
      );
    }
    return _buildFocusableCardChrome(
      context: context,
      focusNode: focusNode,
      isFocused: isFocused,
      hovering: false,
      onKeyEvent: onKeyEvent,
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: borderRadius,
      focusScale: focusScale,
      useFocusGlow: useFocusGlow,
      delegateFocusBorder: delegateFocusBorder,
      glowSize: glowSize,
      child: child,
    );
  }

  static Widget _buildFocusableCardChrome({
    required BuildContext context,
    FocusNode? focusNode,
    required bool isFocused,
    required bool hovering,
    KeyEventResult Function(FocusNode, KeyEvent)? onKeyEvent,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
    required double borderRadius,
    required double focusScale,
    required bool useFocusGlow,
    required bool delegateFocusBorder,
    Size? glowSize,
    required Widget child,
  }) {
    final isKeyboardMode = InputModeTracker.isKeyboardMode(context);

    // In touch mode, no item ever shows focus effects — skip animated wrappers
    // entirely. This saves ~2 element levels per card on ARM32 Android phones.
    if (!isKeyboardMode && !hovering) {
      final gestureWidget = (onTap != null || onLongPress != null)
          ? ClickableCursor(
              child: GestureDetector(onTap: onTap, onLongPress: onLongPress, child: child),
            )
          : child;
      if (focusNode != null && onKeyEvent != null) {
        return Focus(focusNode: focusNode, onKeyEvent: onKeyEvent, child: gestureWidget);
      }
      return gestureWidget;
    }

    final duration = FocusTheme.getAnimationDuration(context);
    final showFocus = (isFocused && isKeyboardMode) || hovering;
    // A card that draws its own border (a poster) grows and glows there, so only the picture pops
    // out and its title stays put (Feature 75 pop-out sizes); the scale passed is the target, the
    // border animates to it while focused.
    if (delegateFocusBorder) {
      final card = CardFocusScope(
        showFocus: showFocus,
        scale: FocusTheme.cardScale(focusScale),
        glow: useFocusGlow,
        child: child,
      );
      final gestureCard = (onTap != null || onLongPress != null)
          ? ClickableCursor(
              child: GestureDetector(onTap: onTap, onLongPress: onLongPress, child: card),
            )
          : card;
      if (focusNode != null && onKeyEvent != null) {
        return Focus(focusNode: focusNode, onKeyEvent: onKeyEvent, child: gestureCard);
      }
      return gestureCard;
    }

    // Glow renders in an overlay above siblings so it stays symmetric; the in-card decoration only
    // carries the border.
    Widget card = AnimatedContainer(
      duration: duration,
      curve: Curves.easeOutCubic,
      decoration: FocusTheme.focusDecoration(context, isFocused: showFocus, borderRadius: borderRadius),
      child: child,
    );
    if (useFocusGlow) {
      card = FocusGlowOverlay(
        isFocused: showFocus,
        borderRadius: borderRadius,
        color: FocusTheme.getFocusBorderColor(context),
        glowSize: glowSize,
        child: card,
      );
    }

    final focusedWidget = AnimatedScale(
      scale: showFocus ? FocusTheme.cardScale(focusScale) : 1.0,
      duration: duration,
      curve: Curves.easeOutCubic,
      child: card,
    );

    // Wrap in GestureDetector if tap/long press handlers provided
    final gestureWidget = (onTap != null || onLongPress != null)
        ? ClickableCursor(
            child: GestureDetector(onTap: onTap, onLongPress: onLongPress, child: focusedWidget),
          )
        : focusedWidget;

    // Wrap in Focus if focus node and key event handler provided
    if (focusNode != null && onKeyEvent != null) {
      return Focus(focusNode: focusNode, onKeyEvent: onKeyEvent, child: gestureWidget);
    }

    return gestureWidget;
  }

  /// Builds a simple locked wrapper (no Focus widget) with scale and border decoration.
  ///
  /// Used by _LockedHubItemWrapper where focus is managed at a higher level.
  ///
  /// Parameters:
  /// - [context]: Build context for theming
  /// - [isFocused]: Whether this widget should appear focused
  /// - [onTap]: Callback for tap/click events
  /// - [onLongPress]: Callback for long press events
  /// - [borderRadius]: Border radius for the focus decoration
  /// - [child]: The content to display inside the wrapper
  static Widget buildLockedFocusWrapper({
    required BuildContext context,
    required bool isFocused,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
    double borderRadius = FocusTheme.defaultBorderRadius,
    double focusScale = FocusTheme.focusScale,
    bool useFocusGlow = false,
    bool delegateFocusBorder = false,
    Size? glowSize,
    required Widget child,
  }) {
    return buildFocusableCard(
      context: context,
      focusNode: null,
      isFocused: isFocused,
      onKeyEvent: null,
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: borderRadius,
      focusScale: focusScale,
      useFocusGlow: useFocusGlow,
      delegateFocusBorder: delegateFocusBorder,
      glowSize: glowSize,
      child: child,
    );
  }
}

