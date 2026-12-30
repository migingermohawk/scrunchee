import 'package:flutter/material.dart';
import 'package:scrunchee/widgets/app_icon.dart';

import '../focus/card_focus_scope.dart';
import '../focus/focusable_wrapper.dart';

/// A circular semi-transparent icon button matching [AppBarBackButton]'s
/// [BackButtonStyle.circular] visual style, for detail-screen action buttons
/// that sit alongside the back button (e.g. Home, "up one level").
class CircularIconActionButton extends StatefulWidget {
  const CircularIconActionButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.semanticLabel,
    this.color,
    this.focusNode,
    this.onNavigateLeft,
    this.onNavigateRight,
    this.onNavigateDown,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String? semanticLabel;
  final Color? color;

  /// Was pointer/mouse-only (a bare GestureDetector, no Flutter Focus
  /// participation at all) — couldn't be reached via D-pad UP-navigation
  /// from anywhere, only tapped/clicked (#29 follow-up).
  final FocusNode? focusNode;

  /// Called when LEFT/RIGHT is pressed and there's no focusable item in
  /// that direction (e.g. detail screens chain these between the back/
  /// up-one-level/home buttons that sit in a row together).
  final VoidCallback? onNavigateLeft;
  final VoidCallback? onNavigateRight;

  /// Called when the user presses DOWN and there's no focusable item below.
  final VoidCallback? onNavigateDown;

  @override
  State<CircularIconActionButton> createState() => _CircularIconActionButtonState();
}

class _CircularIconActionButtonState extends State<CircularIconActionButton> with TickerProviderStateMixin {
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseColor = Colors.black.withValues(alpha: 0.3);
    final hoverColor = Colors.black.withValues(alpha: 0.5);
    final effectiveColor = widget.color ?? Colors.white;

    final buttonWidget = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _onHoverChange(true),
      onExit: (_) => _onHoverChange(false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedBuilder(
          animation: _backgroundAnimation,
          builder: (context, child) {
            // Windows feedback (2026-11-08): remote/keyboard focus fills the circle with the accent
            // colour, the same as the back arrow beside it ([AppBarBackButton]).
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
                widget.icon,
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
      borderRadius: 999,
      // The fill above shows focus, so the wrapper draws no ring.
      delegateFocusBorder: true,
      onSelect: widget.onPressed,
      onNavigateLeft: widget.onNavigateLeft,
      onNavigateRight: widget.onNavigateRight,
      onNavigateDown: widget.onNavigateDown,
      semanticLabel: widget.semanticLabel,
      // UI-26: the label shows under the mouse too (Up had none).
      child: widget.semanticLabel == null
          ? buttonWidget
          : Tooltip(message: widget.semanticLabel, excludeFromSemantics: true, child: buttonWidget),
    );

    return SafeArea(child: button);
  }
}
