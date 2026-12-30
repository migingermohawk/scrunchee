import 'dart:async';

import 'package:flutter/material.dart';
import 'package:scrunchee/widgets/app_icon.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../focus/card_focus_scope.dart';
import '../focus/focusable_wrapper.dart';
import '../i18n/strings.g.dart';

/// Defines the visual style of the back button
enum BackButtonStyle {
  /// Back button with circular semi-transparent background (used in detail screens)
  circular,

  /// Plain back button without background (used in sheets and simple contexts)
  plain,

  /// Back button styled for video player overlay
  video,
}

/// A reusable back button widget that provides consistent styling across the app.
///
/// This widget supports different visual styles through [BackButtonStyle] enum:
/// - [BackButtonStyle.circular]: Semi-transparent circular background for detail screens
/// - [BackButtonStyle.plain]: Simple IconButton for sheets and simple contexts
/// - [BackButtonStyle.video]: Styled for video player overlay
///
/// Example usage:
/// ```dart
/// AppBarBackButton(style: BackButtonStyle.circular)
/// ```
class AppBarBackButton extends StatefulWidget {
  /// Creates a back button with the specified style.
  ///
  /// [style] determines the visual appearance of the back button.
  /// [onPressed] is called when the button is tapped. If null, defaults to Navigator.pop.
  /// [color] overrides the default icon color. If null, uses white for circular/video, theme default for plain.
  /// [semanticLabel] provides accessibility label for screen readers.
  const AppBarBackButton({
    super.key,
    this.style = BackButtonStyle.circular,
    this.onPressed,
    this.color,
    this.semanticLabel,
    this.focusNode,
    this.onNavigateRight,
    this.onNavigateDown,
    this.autofocus = false,
  });

  final BackButtonStyle style;

  /// Callback when the button is pressed. Defaults to Navigator.of(context).pop()
  final VoidCallback? onPressed;

  /// The color of the back arrow icon. If null, uses style-appropriate default.
  final Color? color;

  final String? semanticLabel;

  /// Was pointer/mouse-only (a bare GestureDetector, no Flutter Focus
  /// participation at all) — couldn't be reached via D-pad UP-navigation
  /// from anywhere, only tapped/clicked (#29 follow-up). Optional so every
  /// existing call site keeps working unchanged; callers that want this
  /// reachable via an explicit onNavigateUp elsewhere pass a node.
  final FocusNode? focusNode;

  /// Called when the user presses RIGHT and there's no focusable item to
  /// the right (e.g. detail screens chain this into the "up one
  /// level"/Home buttons that sit beside it).
  final VoidCallback? onNavigateRight;

  /// Called when the user presses DOWN and there's no focusable item below.
  final VoidCallback? onNavigateDown;

  /// Whether this button should request focus as soon as it's built - for
  /// screens where it's the natural first D-pad stop (top-left corner).
  final bool autofocus;

  @override
  State<AppBarBackButton> createState() => _AppBarBackButtonState();
}

class _AppBarBackButtonState extends State<AppBarBackButton> with TickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _backgroundAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(duration: const Duration(milliseconds: 150), vsync: this);
    _backgroundAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _animationController, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  void _onHoverChange(bool isHovered) {
    if (isHovered) {
      _animationController.forward();
    } else {
      _animationController.reverse();
    }
  }

  void _handlePressed() {
    if (widget.onPressed != null) {
      widget.onPressed!();
    } else {
      // maybePop, not pop — pop() bypasses PopScope entirely. See the
      // matching fix/comment in desktop_app_bar.dart.
      unawaited(Navigator.of(context).maybePop());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDarkTheme = theme.brightness == Brightness.dark;

    final Color effectiveColor;
    switch (widget.style) {
      case BackButtonStyle.plain:
        effectiveColor = widget.color ?? (isDarkTheme ? Colors.white : Colors.black);
        break;
      case BackButtonStyle.circular:
      case BackButtonStyle.video:
        effectiveColor = widget.color ?? Colors.white;
        break;
    }

    final Color baseColor;
    final Color hoverColor;
    switch (widget.style) {
      case BackButtonStyle.circular:
        baseColor = Colors.black.withValues(alpha: 0.3);
        hoverColor = Colors.black.withValues(alpha: 0.5);
        break;
      case BackButtonStyle.plain:
        hoverColor = (isDarkTheme ? Colors.white : Colors.black).withValues(alpha: 0.2);
        baseColor = Colors.transparent;
        break;
      case BackButtonStyle.video:
        baseColor = Colors.transparent;
        hoverColor = Colors.black.withValues(alpha: 0.3);
        break;
    }

    final buttonWidget = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _onHoverChange(true),
      onExit: (_) => _onHoverChange(false),
      child: GestureDetector(
        onTap: _handlePressed,
        child: AnimatedBuilder(
          animation: _backgroundAnimation,
          builder: (context, child) {
            // Feature 75 round 4 (TV feedback, 2026-11-05): remote/keyboard focus fills the circle
            // with the accent colour, like the title page buttons, the sidebar and the pills.
            final focused = CardFocusScope.maybeOf(context) ?? false;
            final currentColor = focused
                ? theme.colorScheme.primary
                : Color.lerp(baseColor, hoverColor, _backgroundAnimation.value);

            return Container(
              margin: const EdgeInsets.all(8),
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: currentColor, shape: BoxShape.circle),
              child: AppIcon(
                Symbols.arrow_back_rounded,
                fill: 1,
                color: focused ? theme.colorScheme.onPrimary : effectiveColor,
                size: 20,
              ),
            );
          },
        ),
      ),
    );

    final button = FocusableWrapper(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      borderRadius: 999,
      // The fill above shows focus, so the wrapper draws no ring; Back while on it leaves too.
      delegateFocusBorder: true,
      onSelect: _handlePressed,
      onBack: _handlePressed,
      onNavigateRight: widget.onNavigateRight,
      onNavigateDown: widget.onNavigateDown,
      semanticLabel: widget.semanticLabel,
      // UI-26: the round button on a title page says what it does under the mouse.
      child: widget.style == BackButtonStyle.circular
          ? Tooltip(message: widget.semanticLabel ?? t.common.back, excludeFromSemantics: true, child: buttonWidget)
          : buttonWidget,
    );

    return widget.style == BackButtonStyle.circular ? SafeArea(child: button) : button;
  }
}
